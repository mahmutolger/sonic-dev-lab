#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-mirror-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"
MON="clab-${LAB}-mon"
COLLECTOR="clab-${LAB}-collector"

MIRROR_ACL_TABLE="MIRROR_TEST"
MIRROR_JSON_DIR="${MIRROR_JSON_DIR:-/tmp/sonic-mirror-json}"
mkdir -p "$MIRROR_JSON_DIR"

# ERSPAN L3 endpoints, matching setup-mirror.sh
ERSPAN_SRC_IP="172.16.99.2"
ERSPAN_DST_IP="172.16.99.1"

log(){ echo "[MIRROR] $*"; }
FAILED=0
fail(){ echo "[FAIL] $*" >&2; FAILED=1; return 1; }
sonic(){ docker exec "$SONIC" bash -lc "$*"; }
h1(){ docker exec "$H1" sh -lc "$*"; }
h2(){ docker exec "$H2" sh -lc "$*"; }
h3(){ docker exec "$H3" sh -lc "$*"; }

# ---------------------------------------------------------------------------
# Mirror session lifecycle
#
# ASSUMPTION: mirrormgrd only replaces the *backend* CONFIG_DB consumer, and
# `config mirror_session ...` is still the stock sonic-utilities CLI writing
# to the standard MIRROR_SESSION table. If mirrormgrd instead expects a
# custom schema (the way your aclmgrd load path uses a non-standard
# "ACL_RULE_TABLE:table:rule" colon-delimited key format instead of stock
# "ACL_RULE|table|rule"), these calls need the same treatment -- swap in
# whatever your session-creation path actually is.
# ---------------------------------------------------------------------------

create_span_session(){
    local name="$1" dst_port="$2" src_port="$3" direction="$4"
    sonic "config mirror_session span add '$name' '$dst_port' '$src_port' '$direction'"
    sleep 1
}

create_erspan_session(){
    local name="$1" dscp="$2" ttl="$3" src_port="$4" direction="${5:-rx}"
    # mirrormgrd requires src_port (it does blanket matchall mirror from the
    # src port); upstream SONiC binds ERSPAN via ACL and leaves src_port empty,
    # which mirrormgrd marks inactive. Pass gre_type=0x88be + queue=0 +
    # src_port + direction explicitly.
    sonic "config mirror_session erspan add '$name' '$ERSPAN_SRC_IP' '$ERSPAN_DST_IP' '$dscp' '$ttl' 0x88be 0 '$src_port' '$direction'"
    sleep 1
}

delete_mirror_session(){
    local name="$1"
    sonic "config mirror_session remove '$name' >/dev/null 2>&1 || true"
}

show_mirror_sessions(){
    sonic "show mirror_session || true"
    echo "--- CONFIG_DB MIRROR_SESSION ---"
    sonic "redis-cli -n 4 --raw --scan --pattern 'MIRROR_SESSION*' | sort || true"
    echo "--- STATE_DB MIRROR_SESSION (session status/resolution) ---"
    sonic "redis-cli -n 6 --raw --scan --pattern '*MIRROR*' | sort || true"
}

# ---------------------------------------------------------------------------
# MIRROR-type ACL binding -- reuses the same array/OP:SET JSON format and
# `config acl update full` load path already established in acl_lib.sh, for
# consistency with whatever schema your aclmgrd actually consumes. If that
# schema assumption was wrong there, it's wrong here too -- same caveat.
# ---------------------------------------------------------------------------

make_mirror_rule_json(){
    local path="$1" rule="$2" priority="$3" session="$4" port="$5"; shift 5
    # Emit the real CONFIG_DB schema (pipe-delimited keys, uppercase fields),
    # loaded via `config load -y`, not the legacy colon-delimited
    # `config acl update full` array format (that path breaks on pyangbind/Py3.11).
    {
        printf '{\n'
        printf '  "ACL_TABLE": {\n'
        printf '    "%s": {\n' "$MIRROR_ACL_TABLE"
        printf '      "type": "MIRROR",\n'
        printf '      "ports": "%s",\n' "$port"
        printf '      "stage": "ingress"\n'
        printf '    }\n'
        printf '  },\n'
        printf '  "ACL_RULE": {\n'
        printf '    "%s|%s": {\n' "$MIRROR_ACL_TABLE" "$rule"
        printf '      "PRIORITY": "%s",\n' "$priority"
        printf '      "MIRROR_ACTION": "%s"' "$session"
        while (( $# )); do
            local kv="$1"; shift
            local key="${kv%%=*}" val="${kv#*=}"
            printf ',\n      "%s": "%s"' "$key" "$val"
        done
        printf '\n'
        printf '    }\n'
        printf '  }\n'
        printf '}\n'
    } > "$path"
}

write_mirror_json(){
    local file="$1"
    sonic "mkdir -p '$MIRROR_JSON_DIR' >/dev/null 2>&1 || true"
    docker cp "$file" "$SONIC:$file"
}

load_mirror_acl(){
    local file="$1"
    # `config load -y` writes CONFIG_DB directly (via sonic-cfggen), bypassing
    # the legacy acl-loader path whose pyangbind dep breaks on Python 3.11.
    sonic "config load '$file' -y"
    sleep 2
}

cleanup_mirror_acl(){
    sonic "config acl remove table '$MIRROR_ACL_TABLE' >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 DEL 'ACL_TABLE|$MIRROR_ACL_TABLE' >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'ACL_RULE|$MIRROR_ACL_TABLE|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sleep 1
}

# ---------------------------------------------------------------------------
# Marker-based capture. We don't rely on tcpdump's protocol decode being
# ERSPAN/GRE-aware (build-dependent) -- a unique text marker in a UDP
# payload survives GRE/ERSPAN encapsulation untouched, so a plain ASCII grep
# over the raw capture is a robust enough signal for pass/fail. Full outer-
# header field checks (TTL/DSCP) are a separate, best-effort helper below.
# ---------------------------------------------------------------------------

start_capture(){
    local container="$1" iface="$2" logfile="$3"
    docker exec "$container" sh -lc "pkill tcpdump 2>/dev/null; rm -f '$logfile'; nohup tcpdump -i '$iface' -A -l -n > '$logfile' 2>/dev/null &"
    sleep 1
}

stop_capture(){
    local container="$1"
    docker exec "$container" sh -lc "pkill tcpdump 2>/dev/null || true"
    sleep 1
}

send_marker(){
    local src_container="$1" dst_ip="$2" port="$3" marker="$4"
    docker exec "$src_container" sh -lc "echo '$marker' | nc -u -w1 '$dst_ip' '$port'" || true
}

assert_marker_captured(){
    local container="$1" logfile="$2" marker="$3"
    if docker exec "$container" sh -lc "grep -q -- '$marker' '$logfile'"; then
        echo "marker '$marker' found in capture on $container ($logfile) -- OK"
    else
        fail "marker '$marker' NOT found in capture on $container ($logfile)"
    fi
}

assert_marker_not_captured(){
    local container="$1" logfile="$2" marker="$3"
    if docker exec "$container" sh -lc "grep -q -- '$marker' '$logfile'"; then
        fail "marker '$marker' unexpectedly found in capture on $container ($logfile)"
    else
        echo "marker '$marker' correctly absent from capture on $container ($logfile) -- OK"
    fi
}

# Best-effort outer-header inspection for ERSPAN (TTL/DSCP of the GRE/IP
# envelope). Fragile across tcpdump builds -- treat a parse miss as "verify
# manually", not as a hard failure of the mirror feature itself.
capture_outer_ip_fields(){
    local container="$1" iface="$2" dst_ip="$3" seconds="$4" outfile="$5"
    docker exec "$container" sh -lc \
        "timeout '$seconds' tcpdump -i '$iface' -n -v 'ip dst $dst_ip and proto gre' > '$outfile' 2>&1 || true"
}

cleanup_all(){
    stop_capture "$MON" || true
    stop_capture "$COLLECTOR" || true
    delete_mirror_session "span_test" || true
    delete_mirror_session "erspan_test" || true
    cleanup_mirror_acl || true
}
