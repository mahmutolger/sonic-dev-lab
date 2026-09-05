#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-policer-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"

POLICER_JSON_DIR="${POLICER_JSON_DIR:-/tmp/sonic-policer-json}"
mkdir -p "$POLICER_JSON_DIR"

ACL_TABLE="POLICER_TEST"
DST_IFACE="Ethernet4"    # h2

log(){ echo "[POLICER] $*"; }
FAILED=0
fail(){ echo "[FAIL] $*" >&2; FAILED=1; return 1; }
sonic(){ docker exec "$SONIC" bash -lc "$*"; }

mbit_to_bytes_per_sec(){ awk -v m="$1" 'BEGIN{printf "%d", (m*1000000)/8}'; }

# ---------------------------------------------------------------------------
# Standalone POLICER table (meter definitions) -- loaded via apply-patch,
# same as the QoS lab, since there's no dedicated `config` CLI subcommand
# for POLICER in stock sonic-utilities.
# ---------------------------------------------------------------------------

apply_patch(){
    local file="$1"
    sonic "mkdir -p '$POLICER_JSON_DIR' >/dev/null 2>&1 || true"
    docker cp "$file" "$SONIC:$file"
    # `config load -y` writes CONFIG_DB directly (sonic-cfggen --write-to-db),
    # bypassing the `config apply-patch` YANG validation that rejects the
    # switchdev policer's cbs<cir and the stale DEVICE_METADATA switch_type.
    sonic "config load '$file' -y"
    sleep 2
}

make_patch(){
    local path="$1"; shift
    # Emit a CONFIG_DB object JSON from RFC-6902-style fragments
    # "/TABLE/key[=JSON] | /TABLE/key/field=VALUE".
    python3 - "$path" "$@" <<'PYEOF'
import sys, json
out = {}
for frag in sys.argv[2:]:
    p, _, v = frag.partition("=")
    parts = [x for x in p.split("/") if x]
    table, key = parts[0], parts[1]
    if len(parts) == 2:
        out.setdefault(table, {})[key] = json.loads(v)
    else:
        try:
            val = json.loads(v)
        except ValueError:
            val = v
        out.setdefault(table, {}).setdefault(key, {})[parts[2]] = val
json.dump(out, open(sys.argv[1], "w"), indent=2)
PYEOF
}

# sr_tcm two-rate-ish policer definition (single-rate, cir/cbs only, no pir).
# green_action/red_action are the common pairing; yellow only applies in
# tr_tcm mode (see make_tr_tcm_policer_json below).
make_sr_tcm_policer_json(){
    local path="$1" name="$2" cir_mbit="$3" cbs_bytes="$4" red_action="$5"
    local cir_bps; cir_bps="$(mbit_to_bytes_per_sec "$cir_mbit")"
    make_patch "$path" \
        "/POLICER/${name}={\"meter_type\":\"bytes\",\"mode\":\"sr_tcm\",\"color\":\"blind\",\"cir\":\"${cir_bps}\",\"cbs\":\"${cbs_bytes}\",\"green_packet_action\":\"forward\",\"red_packet_action\":\"${red_action}\"}"
}

# tr_tcm two-rate three-color: cir marks the green/yellow boundary, pir is
# the hard ceiling. With yellow_action=forward, throughput should converge
# near PIR, not CIR -- CIR only affects marking/coloring, not admission,
# below the PIR ceiling.
make_tr_tcm_policer_json(){
    local path="$1" name="$2" cir_mbit="$3" pir_mbit="$4" cbs_bytes="$5" pbs_bytes="$6"
    local cir_bps pir_bps
    cir_bps="$(mbit_to_bytes_per_sec "$cir_mbit")"
    pir_bps="$(mbit_to_bytes_per_sec "$pir_mbit")"
    make_patch "$path" \
        "/POLICER/${name}={\"meter_type\":\"bytes\",\"mode\":\"tr_tcm\",\"color\":\"blind\",\"cir\":\"${cir_bps}\",\"cbs\":\"${cbs_bytes}\",\"pir\":\"${pir_bps}\",\"pbs\":\"${pbs_bytes}\",\"green_packet_action\":\"forward\",\"yellow_packet_action\":\"forward\",\"red_packet_action\":\"drop\"}"
}

update_policer_cir(){
    local name="$1" cir_mbit="$2"
    local path="$POLICER_JSON_DIR/policer_update.json"
    local cir_bps; cir_bps="$(mbit_to_bytes_per_sec "$cir_mbit")"
    make_patch "$path" "/POLICER/${name}/cir=\"${cir_bps}\""
    apply_patch "$path"
}

# ---------------------------------------------------------------------------
# ACL binding for the POLICER action -- reuses the same colon-delimited
# ACL_TABLE/ACL_RULE_TABLE array+OP:SET format and `config acl update full`
# load path as acl_lib.sh/mirror_lib.sh, for consistency. Same open
# schema-verification flag as those labs: confirm this is what your
# aclmgrd actually consumes before trusting these results.
# ---------------------------------------------------------------------------

make_policer_rule_json(){
    local path="$1" rule="$2" priority="$3" policer="$4" port="$5"; shift 5
    # Real CONFIG_DB schema (pipe-delimited keys, uppercase fields), loaded via
    # `config load -y`. The policer is referenced by the ACL rule's
    # POLICER_ACTION field (not "POLICER").
    {
        printf '{\n'
        printf '  "ACL_TABLE": {\n'
        printf '    "%s": {\n' "$ACL_TABLE"
        printf '      "type": "L3",\n'
        printf '      "ports": "%s",\n' "$port"
        printf '      "stage": "ingress"\n'
        printf '    }\n'
        printf '  },\n'
        printf '  "ACL_RULE": {\n'
        printf '    "%s|%s": {\n' "$ACL_TABLE" "$rule"
        printf '      "PRIORITY": "%s",\n' "$priority"
        printf '      "PACKET_ACTION": "FORWARD",\n'
        printf '      "POLICER_ACTION": "%s"' "$policer"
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

write_acl_json(){ local f="$1"; sonic "mkdir -p '$POLICER_JSON_DIR' >/dev/null 2>&1 || true"; docker cp "$f" "$SONIC:$f"; }
load_acl_full(){ local f="$1"; sonic "config load '$f' -y"; sleep 2; }

cleanup_policer_acl(){
    sonic "config acl remove table '$ACL_TABLE' >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 DEL 'ACL_TABLE|$ACL_TABLE' >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'ACL_RULE|$ACL_TABLE|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sleep 1
}

remove_policer(){
    local name="$1"
    sonic "redis-cli -n 4 DEL 'POLICER|$name' >/dev/null 2>&1 || true"
}

# ---------------------------------------------------------------------------
# SCHEDULER-level shaper (pir/pbs on a SCHEDULER entry, bound at port or
# queue level via PORT_QOS_MAP/QUEUE). No ACL involvement at all.
# ---------------------------------------------------------------------------

make_scheduler_json(){
    local path="$1" name="$2" pir_mbit="$3" pbs_bytes="$4"
    local pir_bps; pir_bps="$(mbit_to_bytes_per_sec "$pir_mbit")"
    make_patch "$path" \
        "/SCHEDULER/${name}={\"type\":\"STRICT\",\"meter_type\":\"bytes\",\"pir\":\"${pir_bps}\",\"pbs\":\"${pbs_bytes}\"}"
}

bind_port_scheduler(){
    local iface="$1" scheduler="$2"
    local path="$POLICER_JSON_DIR/bind_port_sched.json"
    make_patch "$path" "/PORT_QOS_MAP/${iface}/scheduler=\"${scheduler}\""
    apply_patch "$path"
}

bind_queue_scheduler(){
    local iface="$1" queue="$2" scheduler="$3"
    local path="$POLICER_JSON_DIR/bind_queue_sched.json"
    make_patch "$path" "/QUEUE/${iface}|${queue}/scheduler=\"${scheduler}\""
    apply_patch "$path"
}

update_scheduler_pir(){
    local name="$1" pir_mbit="$2"
    local path="$POLICER_JSON_DIR/sched_update.json"
    local pir_bps; pir_bps="$(mbit_to_bytes_per_sec "$pir_mbit")"
    make_patch "$path" "/SCHEDULER/${name}/pir=\"${pir_bps}\""
    apply_patch "$path"
}

cleanup_scheduler(){
    sonic "redis-cli -n 4 --scan --pattern 'SCHEDULER|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'PORT_QOS_MAP|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'QUEUE|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
}

# ---------------------------------------------------------------------------
# Traffic + measurement
# ---------------------------------------------------------------------------

run_udp_flow(){
    local src="$1" rate_mbit="$2" duration="$3" outfile="$4"
    # --get-server-output includes the receiver's summary so we can measure the
    # policed/shaper-limited rate, not the sender's offered rate.
    docker exec "$src" iperf3 -c 10.0.0.2 -u -b "${rate_mbit}M" -t "$duration" -J --get-server-output > "$outfile" 2>&1 || true
}

iperf_throughput_mbps(){
    local jsonfile="$1"
    local bps
    # Measure the RECEIVER's rate (what actually got through the policer), not
    # the sender's offered rate.
    bps="$(jq -r '.end.sum_received.bits_per_second // .end.sum.bits_per_second // 0' "$jsonfile" 2>/dev/null)"
    [[ "$bps" =~ ^[0-9.]+$ ]] || bps=0
    awk -v b="$bps" 'BEGIN{printf "%.2f\n", b/1e6}'
}

# Asserts measured throughput is within +/-tolerance_pct of expected_mbit.
# Kernel tc police/htb enforcement on a software switch is not going to hit
# real-ASIC accuracy (SONiC's own test suite tolerates ~10% on hardware --
# see sonic-buildimage#12421); default here is looser and should be tuned
# to what your implementation actually achieves once you've run this once.
assert_throughput_near(){
    local measured="$1" expected="$2" tolerance_pct="${3:-30}"
    local low high
    low="$(awk -v e="$expected" -v t="$tolerance_pct" 'BEGIN{printf "%.2f", e*(1-t/100)}')"
    high="$(awk -v e="$expected" -v t="$tolerance_pct" 'BEGIN{printf "%.2f", e*(1+t/100)}')"
    echo "measured=${measured}Mbps expected=${expected}Mbps +/-${tolerance_pct}% -> [${low}, ${high}]"
    if ! awk -v m="$measured" -v lo="$low" -v hi="$high" 'BEGIN{exit !(m>=lo && m<=hi)}'; then
        fail "Measured throughput ${measured}Mbps outside expected band [${low}, ${high}]Mbps"
    fi
}

show_policer_state(){
    local title="$1"
    echo
    echo "========== $title =========="
    sonic "redis-cli -n 4 --raw --scan --pattern 'POLICER*' | sort || true"
    sonic "redis-cli -n 4 --raw --scan --pattern 'SCHEDULER*' | sort || true"
    echo "--- tc on $DST_IFACE ---"
    sonic "tc -s qdisc show dev $DST_IFACE || true"
    sonic "tc -s filter show dev $DST_IFACE ingress || true"
}

cleanup_all(){
    cleanup_policer_acl || true
    remove_policer sr_test || true
    remove_policer tr_test || true
    remove_policer cir_update_test || true
    cleanup_scheduler || true
}
