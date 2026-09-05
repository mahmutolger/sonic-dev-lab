#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-acl-test}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"
ACL_TABLE="ACL_TEST"
ACL_JSON_DIR="${ACL_JSON_DIR:-/tmp/sonic-acl-json}"
mkdir -p "$ACL_JSON_DIR"

log(){ echo "[ACL] $*"; }
# NOTE: returns 1 instead of exiting the process directly, so callers running
# under `set -e` unwind normally through run() and get a labeled "FAIL: $name"
# plus the PASS/TOTAL summary, instead of the process dying mid-case with only
# a bare [FAIL] line and no cleanup trap having a chance to run cleanly first.
FAILED=0
fail(){ echo "[FAIL] $*" >&2; FAILED=1; return 1; }
sonic(){ docker exec "$SONIC" bash -lc "$*"; }
h1(){ docker exec "$H1" sh -lc "$*"; }
h2(){ docker exec "$H2" sh -lc "$*"; }
h3(){ docker exec "$H3" sh -lc "$*"; }

require_cmd(){ command -v "$1" >/dev/null || fail "Missing host command: $1"; }

cleanup_acl(){
    sonic "config acl remove table '$ACL_TABLE' >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 DEL 'ACL_TABLE|$ACL_TABLE' >/dev/null 2>&1 || true"
    sonic "redis-cli -n 4 --scan --pattern 'ACL_RULE|$ACL_TABLE|*' | xargs -r -n1 redis-cli -n 4 DEL >/dev/null 2>&1 || true"
    sleep 1
}

write_acl_json(){
    local file="$1"
    docker cp "$file" "$SONIC:$file"
}

load_full(){
    local file="$1"
    # Re-copy the file so the container always has the latest host-side JSON
    # (cases 13/16/18 modify the file on the host after the initial copy).
    docker cp "$file" "$SONIC:$file"
    sonic "config load '$file' -y"
    sleep 2
}

show_state(){
    local title="$1"
    echo
    echo "========== $title =========="
    sonic "show acl table || true"
    sonic "show acl rule || true"
    echo "--- CONFIG_DB ACL ---"
    sonic "redis-cli -n 4 --raw --scan --pattern 'ACL_*' | sort || true"
    sonic "redis-cli -n 4 HGETALL 'ACL_TABLE|$ACL_TABLE' || true"
    sonic "redis-cli -n 4 --scan --pattern 'ACL_RULE|$ACL_TABLE|*' | while read k; do echo \"KEY=\$k\"; redis-cli -n 4 HGETALL \"\$k\"; done || true"
    echo "--- STATE_DB ACL ---"
    sonic "redis-cli -n 6 --raw --scan --pattern '*ACL*' | sort || true"
    echo "--- TC ---"
    sonic "tc -s filter show dev Ethernet0 ingress 2>/dev/null || true"
    sonic "tc -s filter show dev Ethernet4 ingress 2>/dev/null || true"
    sonic "tc -s filter show dev Ethernet8 ingress 2>/dev/null || true"
    echo "--- LINKS ---"
    sonic "bridge link show || true"
    echo "--- INTERFACE COUNTERS ---"
    sonic "show interfaces counters || true"
}

snapshot(){
    local file="$1"
    sonic "show acl rule; redis-cli -n 4 --scan --pattern 'ACL_*'; redis-cli -n 6 --scan --pattern '*ACL*'; tc -s filter show dev Ethernet0 ingress 2>/dev/null || true; ip -s link show Ethernet0 Ethernet4 Ethernet8" > "$file"
}

assert_ping(){
    local src="$1" dst="$2" expected="$3"
    local out rc
    out=$(docker exec "$src" ping -c 3 -W 1 "$dst" 2>&1)
    rc=$?
    echo "$out"
    if [[ "$expected" == "pass" && $rc -ne 0 ]]; then fail "Expected ping $src -> $dst to PASS"; fi
    if [[ "$expected" == "drop" && $rc -eq 0 ]]; then fail "Expected ping $src -> $dst to FAIL"; fi
}

assert_tcp(){
    local src="$1" dst="$2" port="$3" expected="$4"
    local rc out
    out="$(mktemp)"
    timeout 3 docker exec "$src" sh -lc "nc -zvw2 $dst $port" >"$out" 2>&1
    rc=$?
    cat "$out" || true
    rm -f "$out"
    if [[ "$expected" == "pass" && $rc -ne 0 ]]; then fail "Expected TCP $src -> $dst:$port to PASS"; fi
    if [[ "$expected" == "drop" && $rc -eq 0 ]]; then fail "Expected TCP $src -> $dst:$port to FAIL"; fi
}

start_tcp_server(){
    local port="$1"
    docker exec -d "$H2" sh -lc "while true; do nc -l -p $port >/dev/null 2>&1; done"
    sleep 1
}

stop_tcp_servers(){
    docker exec "$H2" sh -lc 'pkill nc 2>/dev/null || true' || true
}

verify_all(){
    local label="$1"
    show_state "$label"
}

verify_counter_activity(){
    # Coarse sanity net only -- a text diff is not a reliable pass/fail signal
    # (ordering/whitespace can change without any real counter movement, and
    # a real movement can be masked by unrelated noise). Use
    # tc_action_packets()/assert_tc_drop_increase() below for actual
    # assertions; keep this only as a "did *something* change" eyeball check.
    local before="$1" after="$2"
    grep -E 'packets|bytes|ACL|RULE' "$before" > /tmp/acl.before.filtered || true
    grep -E 'packets|bytes|ACL|RULE' "$after" > /tmp/acl.after.filtered || true
    if cmp -s /tmp/acl.before.filtered /tmp/acl.after.filtered; then
        echo "WARNING: captured ACL/kernel state did not visibly change. Inspect counters manually."
    else
        echo "Counter/state snapshot changed."
    fi
}

# Sums the packet count out of every "Sent X bytes Y pkt" action-statistics
# line under `tc -s filter show dev <iface> ingress`. Assumes flower-style tc
# filters (matches aclmgrd's likely classifier); if aclmgrd programs u32
# filters instead, the stats block has the same "Sent N bytes M pkt" line so
# this still works, but re-check the filter `dev`/direction if this always
# reads 0 -- ingress vs egress or a wrong netdev name is the usual cause.
tc_action_packets(){
    local iface="$1"
    sonic "tc -s filter show dev $iface ingress 2>/dev/null" \
        | grep -oE 'Sent [0-9]+ bytes [0-9]+ pkt' \
        | awk '{sum+=$4} END{print sum+0}'
}

# Numeric before/after assertion for ACL-triggered drop counters. Call
# tc_action_packets() yourself to capture "before", generate the traffic
# expected to hit the rule, then call this with the same iface + before value.
assert_tc_drop_increase(){
    local iface="$1" before="$2" after
    after="$(tc_action_packets "$iface")"
    echo "tc action packet counter on $iface: before=$before after=$after"
    if (( after <= before )); then
        fail "Expected tc packet counter on $iface to increase (before=$before after=$after)"
    fi
}

# NOTE: the original make_rule_json emitted OpenConfig JSON for `config acl
# update full` (acl-loader). That path is broken on this image: acl-loader's
# pyangbind dependency throws `TypeError: reraise()` on Python 3.11, so rules
# never reached CONFIG_DB. Switched to the CONFIG_DB schema (pipe-delimited
# keys, uppercase fields) loaded via `config load -y`, which aclmgrd consumes
# directly.
make_rule_json(){
    local path="$1" rule="$2" priority="$3" action="$4"; shift 4
    CURRENT_RULE="$rule"

    {
        printf '{\n'
        printf '  "ACL_TABLE": {\n'
        printf '    "%s": {\n' "$ACL_TABLE"
        printf '      "type": "L3",\n'
        printf '      "ports": "Ethernet0,Ethernet4,Ethernet8",\n'
        printf '      "stage": "ingress"\n'
        printf '    }\n'
        printf '  },\n'
        printf '  "ACL_RULE": {\n'
        printf '    "%s|%s": {\n' "$ACL_TABLE" "$rule"
        printf '      "PRIORITY": "%s",\n' "$priority"
        printf '      "PACKET_ACTION": "%s"' "$action"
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

# ================== Assertion helpers ==================
# These turn the previously print-only state checks into real pass/fail
# assertions: STATE_DB writeback, tc kernel state, and the SONiC CLI
# ('show acl table/rule') view of the applied configuration.

assert_tc_filter(){
    local iface="$1" present="${2:-yes}" out
    out=$(sonic "tc filter show dev $iface ingress 2>/dev/null")
    if [[ "$present" == "yes" && -z "$out" ]]; then
        fail "Expected tc filter on $iface ingress but none found"
    elif [[ "$present" == "no" && -n "$out" ]]; then
        fail "Expected no tc filter on $iface ingress but found one"
    fi
}

assert_show_acl_table(){
    local table="$1" out
    out=$(sonic "show acl table 2>/dev/null")
    if ! echo "$out" | grep "$table" | grep -q "Active"; then
        fail "show acl table did not list '$table' as Active"
    fi
}

assert_show_acl_rule(){
    local rule="$1" out
    out=$(sonic "show acl rule 2>/dev/null")
    if ! echo "$out" | grep "$rule" | grep -q "Active"; then
        fail "show acl rule did not list '$rule' as Active"
    fi
}

assert_show_acl_rule_absent(){
    local rule="$1" out
    out=$(sonic "show acl rule 2>/dev/null")
    if echo "$out" | grep -q "$rule"; then
        fail "show acl rule still lists '$rule' after removal"
    fi
}

# Positive: table+rule visible as Active via the SONiC CLI ('show acl' reads
# STATE_DB), and tc filters present on all bound ports.
assert_acl_programmed(){
    local rule="$1"
    assert_show_acl_table "$ACL_TABLE"
    assert_show_acl_rule "$rule"
    for p in Ethernet0 Ethernet4 Ethernet8; do assert_tc_filter "$p" yes; done
}

# Negative: rule gone from 'show acl rule', no tc filters left on bound ports.
assert_acl_removed(){
    local rule="$1"
    assert_show_acl_rule_absent "$rule"
    for p in Ethernet0 Ethernet4 Ethernet8; do assert_tc_filter "$p" no; done
}

run_complete_case(){
    local id="$1" title="$2" json="$3"
    echo
    echo "################################################################"
    echo "# $id - $title"
    echo "################################################################"
    cleanup_acl
    write_acl_json "$json"
    load_full "$json"
    verify_all "$id after configuration"
    assert_acl_programmed "$CURRENT_RULE"
}
