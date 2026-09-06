#!/usr/bin/env bash
set -Eeuo pipefail
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/nvgre_lib.sh"

PASS=0
TOTAL=0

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
        echo "FAIL: $name"
    else
        PASS=$((PASS+1)); echo "PASS: $name"
    fi
}

case_01(){
    # Baseline: no NVGRE_TUNNEL configured at all. Peer's own gretap comes
    # up locally (that's just Linux), but with nothing on the switch side
    # to decap and bridge it, h1 must not be reachable from the peer.
    cleanup_all
    peer_create_gretap gretap5000 5000 10.0.0.50/24
    assert_peer_ping gretap5000 10.0.0.1 drop
}

case_02(){
    # Basic decap: tunnel + VSID 5000 -> VLAN 100 map. Peer's 10.0.0.50
    # (on its gretap device) should now be transparently L2-reachable from
    # h1, as if it were a local VLAN 100 member. This is the core behavior
    # under test -- everything else is edge cases around it.
    create_tunnel tunnel1 "$SWITCH_UNDERLAY_IP"
    create_tunnel_map tunnel1 map1 100 5000
    peer_delete_gretap gretap5000
    peer_create_gretap gretap5000 5000 10.0.0.50/24
    assert_ping "$H1" 10.0.0.50 pass
    assert_peer_ping gretap5000 10.0.0.1 pass
    gretap_device_exists || fail "Expected a kernel gretap device to exist on the switch after tunnel+map creation"
    show_nvgre_state NVGRE-02
}

case_03(){
    # Unmapped VSID isolation: peer brings up a second gretap device with
    # a VSID that has NO tunnel-map entry. Must NOT bridge into VLAN 100
    # even though the underlying tunnel exists.
    peer_create_gretap gretapUM 9999 10.0.0.60/24
    assert_ping "$H1" 10.0.0.60 drop
    assert_peer_ping gretapUM 10.0.0.1 drop
}

case_04(){
    # Map removal/re-add: removing the VSID 5000 -> VLAN 100 map must stop
    # forwarding immediately; re-adding it must resume it, without
    # recreating the underlying tunnel.
    delete_tunnel_map tunnel1 map1
    assert_ping "$H1" 10.0.0.50 drop
    create_tunnel_map tunnel1 map1 100 5000
    sleep 1
    assert_ping "$H1" 10.0.0.50 pass
}

case_05(){
    # Dual-VSID isolation: a second mapped VSID (6000 -> VLAN 200) must
    # reach VLAN 200 (h3) but NOT leak into VLAN 100 (h1), and vice versa
    # -- two live, correctly-mapped VSIDs staying properly separated is a
    # stronger check than case_03's single-unmapped-VSID negative.
    create_tunnel_map tunnel1 map2 200 6000
    peer_create_gretap gretap6000 6000 10.1.0.60/24
    assert_ping "$H3" 10.1.0.60 pass
    assert_peer_ping gretap6000 10.1.0.3 pass
    # cross-checks: VSID 6000's peer must not reach VLAN 100, and VSID
    # 5000's peer must not reach VLAN 200.
    assert_ping "$H1" 10.1.0.60 drop
    assert_ping "$H3" 10.0.0.50 drop
}

case_06(){
    # Full tunnel teardown: removing NVGRE_TUNNEL itself (not just a map)
    # must stop ALL VSIDs on it and tear down the kernel gretap device(s)
    # -- not just stop forwarding while a stale netdev lingers.
    # Delete every map first: NVGRE_TUNNEL_MAP leafrefs NVGRE_TUNNEL, so the
    # tunnel delete is rejected while any map still references it.
    delete_tunnel_map tunnel1 map1
    delete_tunnel_map tunnel1 map2
    delete_tunnel tunnel1
    sleep 1
    assert_ping "$H1" 10.0.0.50 drop
    if gretap_device_exists; then
        fail "Expected the kernel gretap device to be removed after tunnel deletion, but it's still present"
    fi
}

case_07(){
    # Reconciliation: kill nvgretunnelmgrd, confirm already-programmed
    # decap (kernel gretap state) survives; change the VSID->VLAN mapping
    # while the daemon is down; restart; confirm convergence.
    create_tunnel tunnel1 "$SWITCH_UNDERLAY_IP"
    create_tunnel_map tunnel1 map1 100 5000
    peer_delete_gretap gretap5000
    peer_create_gretap gretap5000 5000 10.0.0.50/24
    assert_ping "$H1" 10.0.0.50 pass

    if ! sonic "pgrep -x nvgretunnelmgrd >/dev/null 2>&1"; then
        echo "WARNING: nvgretunnelmgrd not found running under that name -- adjust process name below"
    fi
    sonic "pkill -TERM -x nvgretunnelmgrd 2>/dev/null || true"
    sleep 2

    echo "--- daemon down: existing decap should still work (kernel gretap state persists) ---"
    assert_ping "$H1" 10.0.0.50 pass

    echo "--- remapping VSID 5000 from VLAN 100 to VLAN 200 while daemon is down ---"
    delete_tunnel_map tunnel1 map1
    create_tunnel_map tunnel1 map1 200 5000

    echo "--- restarting nvgretunnelmgrd, expecting the remap to converge ---"
    # switchdev: nvgretunnelmgrd is not registered in supervisord, so start it
    # directly (detached) rather than via supervisorctl.
    docker exec -d "$SONIC" /usr/bin/nvgretunnelmgrd
    sleep 4

    # The VSID 5000 host now lives on VLAN 200, so re-home its peer gretap to
    # VLAN 200's subnet and verify reachability from h3 (VLAN 200) but not h1
    # (VLAN 100).
    peer_delete_gretap gretap5000
    peer_create_gretap gretap5000 5000 10.1.0.50/24

    assert_ping "$H1" 10.1.0.50 drop
    assert_ping "$H3" 10.1.0.50 pass
}

case_08(){
    # MTU / fragmentation -- informational, not a hard pass/fail signal,
    # since expected behavior (fragment vs. PMTU-drop vs. just working)
    # depends on your underlay MTU config, which this harness doesn't
    # control. NVGRE adds ~42+ bytes of overhead (outer IP+GRE+VSID); a
    # near-1500-byte inner payload is a reasonable stress point to look at.
    cleanup_all
    create_tunnel tunnel1 "$SWITCH_UNDERLAY_IP"
    create_tunnel_map tunnel1 map1 100 5000
    peer_create_gretap gretap5000 5000 10.0.0.50/24
    echo "--- near-MTU ping across the tunnel (informational only) ---"
    local rc
    docker exec "$H1" ping -c 3 -W 1 -s 1450 10.0.0.50
    rc=$?
    echo "exit code: $rc (0=passed at that size, nonzero=fragmented/dropped -- inspect manually, not asserted)"
}

run NVGRE-01 case_01
run NVGRE-02 case_02
run NVGRE-03 case_03
run NVGRE-04 case_04
run NVGRE-05 case_05
run NVGRE-06 case_06
run NVGRE-07 case_07
run NVGRE-08 case_08

echo
echo "================================================"
echo "NVGRE TEST SUMMARY: $PASS/$TOTAL PASSED"
echo "================================================"
[[ "$PASS" -eq "$TOTAL" ]]
