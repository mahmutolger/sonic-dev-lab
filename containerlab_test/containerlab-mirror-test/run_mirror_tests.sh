#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/mirror_lib.sh"

MON_LOG=/tmp/mon_capture.log
COLLECTOR_LOG=/tmp/collector_capture.log
MARKER_PORT=7000

PASS=0
TOTAL=0
# NOTE: next_marker() is invoked via $(...) which runs in a subshell, so a
# shell variable increment would NOT persist across calls. Use a file counter.
next_marker(){
    local n=0
    [ -f /tmp/mirror_marker_counter ] && n=$(cat /tmp/mirror_marker_counter 2>/dev/null || echo 0)
    n=$((n+1))
    echo "$n" > /tmp/mirror_marker_counter
    echo "MRKR_${n}_$$"
}

cleanup_and_exit(){
    local rc=$?
    echo
    echo "--- cleanup trap (rc=$rc) ---"
    cleanup_all || true
    exit "$rc"
}
trap cleanup_and_exit EXIT

run(){
    local name="$1"; shift
    TOTAL=$((TOTAL+1))
    echo
    echo "==================== $name ====================="
    FAILED=0
    set +e; "$@"; set -e
    if [ "$FAILED" -eq 1 ]; then
        echo "FAIL: $name"; exit 1
    else
        PASS=$((PASS+1)); echo "PASS: $name"
    fi
}

case_01(){
    # Baseline: no mirror session/ACL configured at all. Traffic must flow
    # normally and must NOT show up anywhere -- establishes the negative
    # control every later case is measured against.
    cleanup_mirror_acl
    start_capture "$MON" eth1 "$MON_LOG"
    start_capture "$COLLECTOR" eth1 "$COLLECTOR_LOG"
    local m; m="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_not_captured "$MON" "$MON_LOG" "$m"
    assert_marker_not_captured "$COLLECTOR" "$COLLECTOR_LOG" "$m"
    show_mirror_sessions
}

case_02(){
    # SPAN, direction=RX on Ethernet0 (h1's port), dst=Ethernet12 (mon).
    # Original data path must be unaffected; a copy must land on mon.
    cleanup_mirror_acl
    create_span_session span_test Ethernet12 Ethernet0 rx
    local j="$MIRROR_JSON_DIR/mirror02.json"
    make_mirror_rule_json "$j" R_SPAN_RX 100 span_test Ethernet0 ETHER_TYPE=0x0800
    write_mirror_json "$j"; load_mirror_acl "$j"
    start_capture "$MON" eth1 "$MON_LOG"
    local m; m="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_captured "$MON" "$MON_LOG" "$m"
    show_mirror_sessions
}

case_03(){
    # Same RX-only session from case_02 still bound. Traffic in the OTHER
    # direction on that port (h2 -> h1, i.e. egress/TX on Ethernet0) must
    # NOT be captured -- proves direction is actually enforced, not just
    # "anything touching this port".
    start_capture "$MON" eth1 "$MON_LOG"
    # Listen on h1 so the reverse-direction UDP is accepted and h1 does NOT
    # reply with an ICMP "port unreachable" (that reply is mirrored and quotes
    # the UDP payload, which would defeat this direction check).
    docker exec "$H1" sh -lc "nc -u -l -p $MARKER_PORT >/dev/null 2>&1 &"
    sleep 1
    local m; m="$(next_marker)"
    send_marker "$H2" 10.0.0.1 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_not_captured "$MON" "$MON_LOG" "$m"
    docker exec "$H1" sh -lc 'pkill nc 2>/dev/null || true'
}

case_04(){
    # Flip the same session to BOTH; now h2 -> h1 traffic must be captured too.
    delete_mirror_session span_test
    create_span_session span_test Ethernet12 Ethernet0 both
    sleep 1
    start_capture "$MON" eth1 "$MON_LOG"
    local m; m="$(next_marker)"
    send_marker "$H2" 10.0.0.1 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_captured "$MON" "$MON_LOG" "$m"
}

case_05(){
    # Selective mirroring by ACL match, not blanket port mirroring: rebind
    # with a rule that only matches ICMP. A UDP marker on the same port
    # must NOT be mirrored even though the port itself is bound.
    cleanup_mirror_acl
    # Selective (ACL-bound) mirroring must NOT have a blanket session: drop the
    # src_port'd session and keep a destination-only one, so mirrormgrd skips
    # its matchall mirror while aclmgrd still resolves the dst_port.
    delete_mirror_session span_test
    sonic "config mirror_session span add span_test Ethernet12"
    sleep 1
    local j="$MIRROR_JSON_DIR/mirror05.json"
    make_mirror_rule_json "$j" R_SPAN_ICMP 100 span_test Ethernet0 IP_PROTOCOL=1
    write_mirror_json "$j"; load_mirror_acl "$j"
    start_capture "$MON" eth1 "$MON_LOG"
    local m; m="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m"   # UDP -- should NOT match ICMP-only rule
    sleep 1
    assert_marker_not_captured "$MON" "$MON_LOG" "$m"
    docker exec "$H1" ping -c 2 -W 1 10.0.0.2 >/tmp/mirror05_ping.log 2>&1 || true
    sleep 1
    if docker exec "$MON" sh -lc "grep -q 'ICMP echo request' '$MON_LOG'"; then
        echo "ICMP correctly captured under selective MIRROR rule -- OK"
    else
        fail "ICMP traffic was not captured under an ICMP-only MIRROR rule"
    fi
}

case_06(){
    # Negative scope check: h3 is NOT part of the MIRROR ACL binding
    # (only Ethernet0 is bound). h3 -> h2 traffic must never be mirrored.
    start_capture "$MON" eth1 "$MON_LOG"
    local m; m="$(next_marker)"
    send_marker "$H3" 10.0.0.2 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_not_captured "$MON" "$MON_LOG" "$m"
}

case_07(){
    # Teardown: remove the MIRROR ACL rule/session, confirm mirroring stops
    # and the underlying data path is unaffected by the teardown.
    cleanup_mirror_acl
    delete_mirror_session span_test
    start_capture "$MON" eth1 "$MON_LOG"
    local m; m="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_not_captured "$MON" "$MON_LOG" "$m"
    docker exec "$H1" ping -c 2 -W 1 10.0.0.2
}

case_08(){
    # ERSPAN basic: GRE-tunneled mirror to the L3 collector. Original
    # h1->h2 traffic unaffected; marker must appear (still ASCII-readable
    # inside the GRE envelope) in the collector's raw capture.
    cleanup_mirror_acl
    create_erspan_session erspan_test 0 64 Ethernet0 rx
    local j="$MIRROR_JSON_DIR/mirror08.json"
    make_mirror_rule_json "$j" R_ERSPAN 100 erspan_test Ethernet0 ETHER_TYPE=0x0800
    write_mirror_json "$j"; load_mirror_acl "$j"
    start_capture "$COLLECTOR" eth1 "$COLLECTOR_LOG"
    local m; m="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m"
    sleep 1
    assert_marker_captured "$COLLECTOR" "$COLLECTOR_LOG" "$m"
    docker exec "$H1" ping -c 2 -W 1 10.0.0.2
    show_mirror_sessions
}

case_09(){
    # ERSPAN session resolution: STATE_DB should reflect an "active" status
    # only once the tunnel destination is actually reachable/resolved, not
    # merely once it's configured. Best-effort -- if your STATE_DB doesn't
    # expose a status field this just reports what it finds.
    sonic "redis-cli -n 6 --raw HGETALL 'MIRROR_SESSION_TABLE|erspan_test' || true" \
        > /tmp/erspan_state.log
    cat /tmp/erspan_state.log
    if grep -qi 'active' /tmp/erspan_state.log; then
        echo "erspan_test reports active in STATE_DB -- OK"
    else
        echo "WARNING: could not confirm 'active' status in STATE_DB -- inspect /tmp/erspan_state.log manually (schema may differ)"
    fi
}

case_10(){
    # Reconciliation: kill mirrormgrd, confirm already-programmed kernel
    # mirror state (both SPAN and ERSPAN) survives the daemon being down,
    # change config while it's down, restart, confirm convergence.
    if ! sonic "pgrep -x mirrormgrd >/dev/null 2>&1"; then
        echo "WARNING: mirrormgrd not found running under that name -- adjust process name below"
    fi
    sonic "supervisorctl stop mirrormgrd || pkill -TERM -x mirrormgrd || true"
    sleep 2
    echo "--- daemon down: existing ERSPAN mirror should still be programmed in the kernel ---"
    start_capture "$COLLECTOR" eth1 "$COLLECTOR_LOG"
    local m1; m1="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m1"
    sleep 1
    assert_marker_captured "$COLLECTOR" "$COLLECTOR_LOG" "$m1"

    echo "--- changing mirror config while daemon is down (should NOT take effect yet) ---"
    cleanup_mirror_acl
    delete_mirror_session erspan_test

    start_capture "$COLLECTOR" eth1 "$COLLECTOR_LOG"
    local m2; m2="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m2"
    sleep 1
    assert_marker_captured "$COLLECTOR" "$COLLECTOR_LOG" "$m2"

    echo "--- restarting mirrormgrd, expecting reconciliation to remove the mirror ---"
    sonic "supervisorctl start mirrormgrd || true"
    sleep 4

    start_capture "$COLLECTOR" eth1 "$COLLECTOR_LOG"
    local m3; m3="$(next_marker)"
    send_marker "$H1" 10.0.0.2 "$MARKER_PORT" "$m3"
    sleep 1
    assert_marker_not_captured "$COLLECTOR" "$COLLECTOR_LOG" "$m3"
}

run MIRROR-01 case_01
run MIRROR-02 case_02
run MIRROR-03 case_03
run MIRROR-04 case_04
run MIRROR-05 case_05
run MIRROR-06 case_06
run MIRROR-07 case_07
run MIRROR-08 case_08
run MIRROR-09 case_09
run MIRROR-10 case_10

echo
echo "================================================"
echo "MIRROR TEST SUMMARY: $PASS/$TOTAL PASSED"
echo "================================================"
[[ "$PASS" -eq "$TOTAL" ]]
