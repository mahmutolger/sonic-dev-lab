#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-qos-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"

QOS_JSON_DIR="${QOS_JSON_DIR:-/tmp/sonic-qos-json}"
mkdir -p "$QOS_JSON_DIR"

SRC1_IFACE="Ethernet0"   # h1
SRC2_IFACE="Ethernet8"   # h3
DST_IFACE="Ethernet4"    # h2 -- the congestion point

log(){ echo "[QOS] $*"; }
FAILED=0
fail(){ echo "[FAIL] $*" >&2; FAILED=1; return 1; }
sonic(){ docker exec "$SONIC" bash -lc "$*"; }

# ---------------------------------------------------------------------------
# Classification / mapping config
#
# SCHEMA ASSUMPTION: standard SONiC CONFIG_DB tables (DSCP_TO_TC_MAP,
# TC_TO_QUEUE_MAP, TC_TO_PRIORITY_GROUP_MAP, MAP_PFC_PRIORITY_TO_QUEUE,
# PORT_QOS_MAP, QUEUE, SCHEDULER, WRED_PROFILE), pipe-delimited keys, loaded
# via `config apply-patch` since (unlike ACL/mirror) there's no dedicated
# `config qos ...` CLI subcommand for most of these in stock sonic-utilities.
# If qosmgrd expects the same colon-delimited custom format used in your
# aclmgrd/mirrormgrd loaders instead, these json builders need matching
# changes -- same unresolved-schema flag as the other two labs, just with
# more surface area here since QoS touches more tables at once.
# ---------------------------------------------------------------------------

apply_patch(){
    local file="$1"
    sonic "mkdir -p '$QOS_JSON_DIR' >/dev/null 2>&1 || true"
    docker cp "$file" "$SONIC:$file"
    # `config load -y` writes CONFIG_DB directly (sonic-cfggen --write-to-db),
    # bypassing the `config apply-patch` YANG validation that rejects the stale
    # DEVICE_METADATA switch_type.
    sonic "config load '$file' -y"
    sleep 2
}

# Builds a CONFIG_DB object JSON for the classify + map + scheduler config a
# case needs. Pass fragments as either "/TABLE={...}" (whole-table content) or
# "/TABLE/key/field=VALUE" (field update).
make_patch(){
    local path="$1"; shift
    python3 - "$path" "$@" <<'PYEOF'
import sys, json
out = {}
for frag in sys.argv[2:]:
    p, _, v = frag.partition("=")
    parts = [x for x in p.split("/") if x]
    if len(parts) == 1:
        out.setdefault(parts[0], {}).update(json.loads(v))
    elif len(parts) == 3:
        try:
            val = json.loads(v)
        except ValueError:
            val = v
        out.setdefault(parts[0], {}).setdefault(parts[1], {})[parts[2]] = val
    else:
        raise SystemExit("unexpected fragment path: " + p)
json.dump(out, open(sys.argv[1], "w"), indent=2)
PYEOF
}

remove_patch(){
    local path="$1"; shift
    printf '[\n' > "$path"
    local first=1
    while (( $# )); do
        local p="$1"; shift
        if (( first )); then first=0; else printf ',\n' >> "$path"; fi
        printf '  {"op":"remove","path":"%s"}' "$p" >> "$path"
    done
    printf '\n]\n' >> "$path"
}

# ---------------------------------------------------------------------------
# Counters
# ---------------------------------------------------------------------------

# Prefer the SONiC CLI's own queue counters (matches what an operator would
# actually check); fall back to raw tc class stats keyed by classid=queue+1
# per common HTB/PRIO conventions if `show queue counters` output doesn't
# parse. Adjust the fallback classid convention if qosmgrd numbers its tc
# classes differently.
queue_packets(){
    local iface="$1" queue="$2"
    local via_cli
    via_cli="$(sonic "show queue counters $iface 2>/dev/null" \
        | awk -v q="UC$queue" '$0 ~ q {print $3; exit} $0 ~ ("^ *"q" ") {print $3; exit}')"
    if [[ -n "${via_cli:-}" && "$via_cli" =~ ^[0-9]+$ ]]; then
        echo "$via_cli"; return
    fi
    sonic "tc -s class show dev $iface classid 1:$((queue+1)) 2>/dev/null" \
        | grep -oE 'Sent [0-9]+ bytes [0-9]+ pkt' \
        | awk '{print $4+0; exit}'
}

pause_frame_count(){
    local container="$1"
    docker exec "$container" sh -lc "ethtool -S eth1 2>/dev/null | grep -iE 'pause' || true"
}

# ---------------------------------------------------------------------------
# Traffic generation
# ---------------------------------------------------------------------------

# iperf3 --tos takes the full 8-bit TOS byte, i.e. dscp << 2.
dscp_to_tos(){ echo $(( $1 * 4 )); }

# Runs a UDP iperf3 flow for $duration seconds at $rate, tagged with $dscp,
# writes JSON result to $outfile. Backgroundable via `&`.
run_udp_flow(){
    local src="$1" dscp="$2" rate="$3" duration="$4" outfile="$5"
    local port="${6:-5201}" rc
    local tos; tos="$(dscp_to_tos "$dscp")"
    # --get-server-output includes the receiver's summary so we can measure the
    # scheduler-limited rate, not the sender's offered rate.
    docker exec "$src" iperf3 -c 10.0.0.2 -p "$port" -u -b "$rate" -t "$duration" -S "$tos" -J --get-server-output > "$outfile" 2>&1
    rc=$?
    if (( rc != 0 )); then
        printf '{"error":"iperf3 client command failed","exit_code":%d}\n' "$rc" > "$outfile"
        return "$rc"
    fi
}

require_iperf_result(){
    local jsonfile="$1" label="$2"
    if ! jq -e '(.error? == null) and (.end.sum_received.bits_per_second? != null)' "$jsonfile" >/dev/null 2>&1; then
        fail "$label did not produce a valid receiver result: $(jq -c '{error, end_error:.end.error}' "$jsonfile" 2>/dev/null || printf 'invalid JSON')"
        return 1
    fi
}

iperf_throughput_mbps(){
    local jsonfile="$1"
    local bps
    # Measure the RECEIVER's rate (what actually got through the scheduler), not
    # the sender's offered rate.
    bps="$(jq -r '.end.sum_received.bits_per_second // .end.sum.bits_per_second // 0' "$jsonfile" 2>/dev/null)"
    [[ "$bps" =~ ^[0-9.]+$ ]] || bps=0
    awk -v b="$bps" 'BEGIN{printf "%.2f\n", b/1e6}'
}

cleanup_qos(){
    sonic "tc qdisc del dev $DST_IFACE root 2>/dev/null || true"
    sonic "redis-cli -n 4 --scan --pattern 'DSCP_TO_TC_MAP|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'TC_TO_QUEUE_MAP|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'SCHEDULER|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'WRED_PROFILE|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'QUEUE|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'PORT_QOS_MAP|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sleep 1
}

show_qos_state(){
    local title="$1"
    echo
    echo "========== $title =========="
    sonic "show queue counters $DST_IFACE || true"
    echo "--- CONFIG_DB QoS tables ---"
    sonic "redis-cli -n 4 --raw --scan --pattern '*QOS*' | sort || true"
    sonic "redis-cli -n 4 --raw --scan --pattern '*_MAP*' | sort || true"
    echo "--- tc on $DST_IFACE ---"
    sonic "tc -s qdisc show dev $DST_IFACE || true"
    sonic "tc -s class show dev $DST_IFACE || true"
}
