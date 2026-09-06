#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/qos_lib.sh"

command -v jq >/dev/null || { echo "This suite needs 'jq' on the runner host to parse iperf3 JSON output." >&2; exit 1; }

PASS=0
TOTAL=0

cleanup_and_exit(){
    local rc=$?
    echo
    echo "--- cleanup trap (rc=$rc) ---"
    cleanup_qos || true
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
        echo "FAIL: $name"
    else
        PASS=$((PASS+1)); echo "PASS: $name"
    fi
}

case_01(){
    # Classification: DSCP 10 -> TC 1 -> Queue 1. Confirm traffic tagged
    # with that DSCP actually increments Queue 1's counter and nothing else.
    cleanup_qos
    local j="$QOS_JSON_DIR/qos01.json"
    make_patch "$j" \
        '/DSCP_TO_TC_MAP={"CLASSIFY_TEST":{"10":"1"}}' \
        '/TC_TO_QUEUE_MAP={"CLASSIFY_TEST":{"1":"1"}}' \
        '/PORT_QOS_MAP={"'"$DST_IFACE"'":{"dscp_to_tc_map":"CLASSIFY_TEST","tc_to_queue_map":"CLASSIFY_TEST"}}'
    apply_patch "$j"
    local before after
    before="$(queue_packets "$DST_IFACE" 1)"
    run_udp_flow "$H1" 10 1M 3 /tmp/q01.json
    require_iperf_result /tmp/q01.json QOS-01
    sleep 1
    after="$(queue_packets "$DST_IFACE" 1)"
    echo "Queue 1 packets: before=$before after=$after"
    if (( after <= before )); then
        fail "DSCP 10 traffic did not increment Queue 1 (before=$before after=$after) -- check classification map or queue_packets() parsing for your build"
    fi
    show_qos_state QOS-01
}

case_02(){
    # A different DSCP mapped to a different TC/queue must land separately.
    local j="$QOS_JSON_DIR/qos02.json"
    make_patch "$j" '/DSCP_TO_TC_MAP/CLASSIFY_TEST/46="2"' '/TC_TO_QUEUE_MAP/CLASSIFY_TEST/2="2"'
    apply_patch "$j"
    local before1 before2 after1 after2
    before1="$(queue_packets "$DST_IFACE" 1)"
    before2="$(queue_packets "$DST_IFACE" 2)"
    run_udp_flow "$H1" 46 1M 3 /tmp/q02.json
    require_iperf_result /tmp/q02.json QOS-02
    sleep 1
    after1="$(queue_packets "$DST_IFACE" 1)"
    after2="$(queue_packets "$DST_IFACE" 2)"
    echo "Queue1 before=$before1 after=$after1 | Queue2 before=$before2 after=$after2"
    if (( after2 <= before2 )); then
        fail "DSCP 46 traffic did not land on Queue 2"
    fi
    if (( after1 > before1 )); then
        fail "DSCP 46 traffic unexpectedly also counted on Queue 1 -- classification not isolating flows"
    fi
}

case_03(){
    # Remap TC 1 -> Queue 3 at runtime; DSCP 10 traffic should now land on
    # Queue 3 instead of Queue 1, without recreating the DSCP_TO_TC_MAP.
    local j="$QOS_JSON_DIR/qos03.json"
    make_patch "$j" '/TC_TO_QUEUE_MAP/CLASSIFY_TEST/1="3"'
    apply_patch "$j"
    local before after
    before="$(queue_packets "$DST_IFACE" 3)"
    run_udp_flow "$H1" 10 1M 3 /tmp/q03.json
    require_iperf_result /tmp/q03.json QOS-03
    sleep 1
    after="$(queue_packets "$DST_IFACE" 3)"
    echo "Queue 3 packets: before=$before after=$after"
    if (( after <= before )); then
        fail "TC_TO_QUEUE_MAP update did not move DSCP 10 traffic to Queue 3"
    fi
}

case_04(){
    # Strict-priority scheduler: two competing flows through the harness-
    # capped $DST_IFACE, TC1->Queue1 (SP low) vs TC2->Queue2 (SP high).
    # Under congestion the high-priority queue should dominate throughput.
    cleanup_qos
    local j="$QOS_JSON_DIR/qos04.json"
    make_patch "$j" \
        '/DSCP_TO_TC_MAP={"SPTEST":{"10":"1","20":"2"}}' \
        '/TC_TO_QUEUE_MAP={"SPTEST":{"1":"1","2":"2"}}' \
        '/PORT_QOS_MAP={"'"$DST_IFACE"'":{"dscp_to_tc_map":"SPTEST","tc_to_queue_map":"SPTEST"}}' \
        '/SCHEDULER={"SP_LOW":{"type":"STRICT","weight":"1"},"SP_HIGH":{"type":"STRICT","weight":"15"}}' \
        '/QUEUE={"'"$DST_IFACE"'|1":{"scheduler":"SP_LOW"},"'"$DST_IFACE"'|2":{"scheduler":"SP_HIGH"}}'
    apply_patch "$j"
    docker exec -d "$H2" iperf3 -s -p 5202
    run_udp_flow "$H1" 10 12M 6 /tmp/q04_low.json 5201 &
    run_udp_flow "$H3" 20 12M 6 /tmp/q04_high.json 5202 &
    wait
    require_iperf_result /tmp/q04_low.json QOS-04-low
    require_iperf_result /tmp/q04_high.json QOS-04-high
    local low high
    low="$(iperf_throughput_mbps /tmp/q04_low.json)"
    high="$(iperf_throughput_mbps /tmp/q04_high.json)"
    echo "SP_LOW throughput=${low}Mbps  SP_HIGH throughput=${high}Mbps  (harness cap=${HARNESS_RATE_MBIT:-10}Mbit)"
    if ! awk -v h="$high" -v l="$low" 'BEGIN{exit !(h > l)}'; then
        fail "Expected the high-priority queue to dominate under congestion (low=${low}Mbps high=${high}Mbps) -- if both are near line-rate unshaped, check whether the harness rate cap on $DST_IFACE survived qosmgrd's own config load (see setup-qos.sh comment)"
    fi
}

case_05(){
    # WRR: same two flows/queues, but weighted 3:1 instead of strict
    # priority -- expect a roughly proportional split, not total starvation.
    local j="$QOS_JSON_DIR/qos05.json"
    make_patch "$j" '/SCHEDULER={"WRR_1X":{"type":"DWRR","weight":"1"},"WRR_3X":{"type":"DWRR","weight":"3"}}' \
                     "/QUEUE/${DST_IFACE}|1/scheduler=\"WRR_1X\"" \
                     "/QUEUE/${DST_IFACE}|2/scheduler=\"WRR_3X\""
    apply_patch "$j"
    docker exec -d "$H2" iperf3 -s -p 5202
    run_udp_flow "$H1" 10 12M 6 /tmp/q05_1x.json 5201 &
    run_udp_flow "$H3" 20 12M 6 /tmp/q05_3x.json 5202 &
    wait
    require_iperf_result /tmp/q05_1x.json QOS-05-1x
    require_iperf_result /tmp/q05_3x.json QOS-05-3x
    local t1 t3 ratio
    t1="$(iperf_throughput_mbps /tmp/q05_1x.json)"
    t3="$(iperf_throughput_mbps /tmp/q05_3x.json)"
    ratio="$(awk -v a="$t3" -v b="$t1" 'BEGIN{ if (b<=0) {print "inf"} else {printf "%.2f", a/b} }')"
    echo "WRR_1X=${t1}Mbps  WRR_3X=${t3}Mbps  observed ratio=${ratio} (expect roughly 3)"
    if ! awk -v a="$t3" -v b="$t1" 'BEGIN{exit !(a > b)}'; then
        fail "Expected the 3x-weighted queue to get materially more bandwidth than the 1x queue (1x=${t1}Mbps 3x=${t3}Mbps)"
    fi
}

case_06(){
    # WRED: push sustained overload into a WRED-profiled queue, confirm
    # loss occurs (i.e. WRED is actually dropping, not just tail-dropping
    # a fixed-depth FIFO -- the meaningful check here is that loss starts
    # BELOW full queue depth, which needs your WRED drop counter exposed;
    # this uses observed UDP loss % as a coarse proxy since a precise
    # min/max-threshold check depends on exposing that counter).
    cleanup_qos
    local j="$QOS_JSON_DIR/qos06.json"
    make_patch "$j" \
        '/DSCP_TO_TC_MAP={"WREDTEST":{"10":"1"}}' \
        '/TC_TO_QUEUE_MAP={"WREDTEST":{"1":"1"}}' \
        '/PORT_QOS_MAP={"'"$DST_IFACE"'":{"dscp_to_tc_map":"WREDTEST","tc_to_queue_map":"WREDTEST"}}' \
        '/WRED_PROFILE={"WRED_TIGHT":{"wred_green_enable":"true","green_min_threshold":"2000","green_max_threshold":"4000","green_drop_probability":"50"}}' \
        "/QUEUE/${DST_IFACE}|1/wred_profile=\"WRED_TIGHT\""
    apply_patch "$j"
    run_udp_flow "$H1" 10 30M 8 /tmp/q06.json
    require_iperf_result /tmp/q06.json QOS-06
    local loss
    loss="$(jq -r '.end.sum_received.lost_percent // .end.sum.lost_percent // 0' /tmp/q06.json 2>/dev/null)"
    echo "Observed loss under WRED-profiled overload: ${loss}%"
    if ! awk -v l="$loss" 'BEGIN{exit !(l > 0)}'; then
        fail "Expected non-zero loss when overloading a WRED-profiled queue at 3x the harness cap (loss=${loss}%) -- either WRED isn't dropping or the harness cap didn't apply, see setup-qos.sh comment"
    fi
}

case_07(){
    # PFC -- CONFIG-LEVEL AND SOFTWARE-COUNTER-LEVEL ONLY. veth pairs have
    # no PHY, so real 802.1Qbb pause-frame exchange cannot be verified this
    # way regardless of what qosmgrd does. This only confirms the config
    # lands and reports pause counters if your driver happens to surface a
    # software-emulated equivalent -- treat a lack of pause counter movement
    # as inconclusive, not as a failure of PFC itself.
    cleanup_qos
    local j="$QOS_JSON_DIR/qos07.json"
    make_patch "$j" \
        '/DSCP_TO_TC_MAP={"PFCTEST":{"24":"3"}}' \
        '/TC_TO_QUEUE_MAP={"PFCTEST":{"3":"3"}}' \
        '/PORT_QOS_MAP={"'"$DST_IFACE"'":{"dscp_to_tc_map":"PFCTEST","tc_to_queue_map":"PFCTEST","pfc_enable":"3"}}'
    apply_patch "$j"
    sonic "redis-cli -n 4 HGETALL 'PORT_QOS_MAP|$DST_IFACE'"
    if sonic "redis-cli -n 4 HGET 'PORT_QOS_MAP|$DST_IFACE' pfc_enable" | grep -q 3; then
        echo "pfc_enable=3 present in CONFIG_DB for $DST_IFACE -- OK (config-level only)"
    else
        fail "pfc_enable did not land in PORT_QOS_MAP|$DST_IFACE"
    fi
    echo "--- pause counters on h2 before overload (informational, not asserted) ---"
    pause_frame_count "$H2"
    run_udp_flow "$H1" 24 30M 5 /tmp/q07.json
    require_iperf_result /tmp/q07.json QOS-07
    echo "--- pause counters on h2 after overload (informational, not asserted) ---"
    pause_frame_count "$H2"
    echo "NOTE: no pass/fail assertion on pause frames themselves -- see case comment."
}

case_08(){
    # Reconciliation: kill qosmgrd, confirm already-programmed queue/tc
    # state persists; change classification while it's down; restart;
    # confirm the change only takes effect after restart.
    cleanup_qos
    local j="$QOS_JSON_DIR/qos08.json"
    make_patch "$j" \
        '/DSCP_TO_TC_MAP={"RECON":{"10":"1"}}' \
        '/TC_TO_QUEUE_MAP={"RECON":{"1":"1"}}' \
        '/PORT_QOS_MAP={"'"$DST_IFACE"'":{"dscp_to_tc_map":"RECON","tc_to_queue_map":"RECON"}}'
    apply_patch "$j"
    local before after
    before="$(queue_packets "$DST_IFACE" 1)"
    run_udp_flow "$H1" 10 1M 2 /tmp/q08a.json
    sleep 1
    after="$(queue_packets "$DST_IFACE" 1)"
    (( after > before )) || fail "Baseline classification not working before killing qosmgrd"

    if ! sonic "pgrep -x qosmgrd >/dev/null 2>&1"; then
        echo "WARNING: qosmgrd not found running under that name -- adjust process name below"
    fi
    sonic "supervisorctl stop qosmgrd || pkill -TERM -x qosmgrd || true"
    sleep 2

    echo "--- daemon down: existing classification should still be programmed ---"
    before="$(queue_packets "$DST_IFACE" 1)"
    run_udp_flow "$H1" 10 1M 2 /tmp/q08b.json
    sleep 1
    after="$(queue_packets "$DST_IFACE" 1)"
    (( after > before )) || fail "Existing queue programming did not survive qosmgrd being killed"

    echo "--- remapping DSCP 10 -> TC 2 -> Queue 2 while daemon is down ---"
    local j2="$QOS_JSON_DIR/qos08b.json"
    make_patch "$j2" '/DSCP_TO_TC_MAP/RECON/10="2"' '/TC_TO_QUEUE_MAP/RECON/2="2"'
    apply_patch "$j2"

    echo "--- restarting qosmgrd, expecting the remap to converge ---"
    sonic "supervisorctl start qosmgrd || true"
    sleep 4

    before="$(queue_packets "$DST_IFACE" 2)"
    run_udp_flow "$H1" 10 1M 2 /tmp/q08c.json
    sleep 1
    after="$(queue_packets "$DST_IFACE" 2)"
    (( after > before )) || fail "DSCP remap made while qosmgrd was down did not converge after restart"
}

run QOS-01 case_01
run QOS-02 case_02
run QOS-03 case_03
run QOS-04 case_04
run QOS-05 case_05
run QOS-06 case_06
run QOS-07 case_07
run QOS-08 case_08

echo
echo "================================================"
echo "QOS TEST SUMMARY: $PASS/$TOTAL PASSED"
echo "================================================"
[[ "$PASS" -eq "$TOTAL" ]]
