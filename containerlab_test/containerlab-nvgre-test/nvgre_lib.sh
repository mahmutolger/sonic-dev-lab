#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-nvgre-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"
PEER="clab-${LAB}-peer"

SWITCH_UNDERLAY_IP="172.16.98.2"
PEER_UNDERLAY_IP="172.16.98.1"

log(){ echo "[NVGRE] $*"; }
FAILED=0
fail(){ echo "[FAIL] $*" >&2; FAILED=1; return 1; }
sonic(){ docker exec "$SONIC" bash -lc "$*"; }

# ---------------------------------------------------------------------------
# VSID <-> GRE key encoding
#
# THE SINGLE BIGGEST UNKNOWN IN THIS LAB. RFC 7637 splits the 32-bit GRE
# key field into a 24-bit VSID (high bits) + 8-bit FlowID (low bits).
# Linux's `ip link ... type gretap ... key <K>` takes a raw 32-bit value
# with no NVGRE-specific awareness -- so whatever nvgretunnelmgr.cpp does
# internally to turn a configured VSID into that 32-bit key is what has to
# match here, or the peer and switch will simply never agree on a tunnel
# and every test below will look like case_01 (nothing gets through).
#
# This defaults to the RFC 7637 convention (VSID << 8, FlowID = 0). If your
# implementation does something else (raw VSID as the full key, a different
# bit layout, etc.), this is the one function to fix -- everything else in
# this file/suite is downstream of it.
# ---------------------------------------------------------------------------
vsid_to_gre_key(){
    local vsid="$1"
    echo $(( vsid << 8 ))
}

# ---------------------------------------------------------------------------
# Switch-side tunnel/map lifecycle -- stock sonic-utilities CLI per the
# NVGRE tunnel HLD (config nvgre-tunnel / config nvgre-tunnel-map). If
# nvgretunnelmgrd replaced this CLI path too, update these.
# ---------------------------------------------------------------------------

create_tunnel(){
    local name="$1" src_ip="$2"
    local out rc
    out="$(sonic "config nvgre-tunnel add '$name' --src-ip '$src_ip' --dst-ip '$PEER_UNDERLAY_IP'" 2>&1)"; rc=$?
    if (( rc != 0 )); then
        echo "$out" >&2
        fail "config nvgre-tunnel add '$name' failed (rc=$rc)"
    fi
    sleep 1
}

delete_tunnel(){
    local name="$1"
    local out rc
    out="$(sonic "config nvgre-tunnel delete '$name'" 2>&1)"; rc=$?
    if (( rc != 0 )); then
        [[ "$out" == *"does not exist"* ]] && return 0
        echo "$out" >&2
        fail "config nvgre-tunnel delete '$name' failed (rc=$rc)"
    fi
}

create_tunnel_map(){
    local tunnel="$1" map_name="$2" vlan_id="$3" vsid="$4"
    local out rc
    out="$(sonic "config nvgre-tunnel-map add '$tunnel' '$map_name' --vlan-id '$vlan_id' --vsid '$vsid'" 2>&1)"; rc=$?
    if (( rc != 0 )); then
        echo "$out" >&2
        fail "config nvgre-tunnel-map add '$tunnel' '$map_name' failed (rc=$rc)"
    fi
    sleep 1
}

delete_tunnel_map(){
    local tunnel="$1" map_name="$2"
    local out rc
    out="$(sonic "config nvgre-tunnel-map delete '$tunnel' '$map_name'" 2>&1)"; rc=$?
    if (( rc != 0 )); then
        [[ "$out" == *"does not exist"* ]] && return 0
        echo "$out" >&2
        fail "config nvgre-tunnel-map delete '$tunnel' '$map_name' failed (rc=$rc)"
    fi
}

show_nvgre_state(){
    local title="$1"
    echo
    echo "========== $title =========="
    sonic "show nvgre-tunnel || true"
    sonic "show nvgre-tunnel-map || true"
    echo "--- CONFIG_DB NVGRE tables ---"
    sonic "redis-cli -n 4 --raw --scan --pattern 'NVGRE_TUNNEL*' | sort || true"
    echo "--- kernel gretap devices on the switch ---"
    sonic "ip -d link show type gretap 2>/dev/null || true"
}

gretap_device_exists(){
    # Match only the daemon's hash-named devices (ng%08x), not the base-image
    # placeholder `gretap0` that is always present.
    sonic "ip -o link show type gretap 2>/dev/null | grep -qoE 'ng[0-9a-f]{8}'"
}

# ---------------------------------------------------------------------------
# Peer-side NVGRE endpoint. Each peer_create_gretap call gives the peer its
# own gretap netdev + IP, i.e. its own simulated remote host inside a given
# VSID's virtual L2 segment.
# ---------------------------------------------------------------------------

peer_create_gretap(){
    local devname="$1" vsid="$2" peer_ip_cidr="$3"
    local key; key="$(vsid_to_gre_key "$vsid")"
    local ip="${peer_ip_cidr%/*}"          # e.g. 10.0.0.50
    local subnet="${ip%.*}.0/24"           # test harness uses /24 host subnets
    local tbl=$((1000 + vsid))             # unique policy-routing table per VSID
    # Deterministic MAC so a delete/re-create keeps the same address (otherwise
    # h1's ARP cache and the switch fdb hold a stale MAC and the recreated
    # tunnel silently drops unicast replies).
    local mac; mac=$(printf '02:00:00:%02x:%02x:%02x' $((vsid >> 16)) $(((vsid >> 8) & 0xff)) $((vsid & 0xff)))
    docker exec "$PEER" sh -lc "
        ip link del $devname 2>/dev/null || true
        ip link add $devname type gretap local $PEER_UNDERLAY_IP remote $SWITCH_UNDERLAY_IP key $key
        ip link set $devname address $mac
        ip addr add $peer_ip_cidr dev $devname
        ip link set $devname up
        # Source-based routing: two gretap devices can share a /24 subnet (e.g.
        # gretap5000 and gretapUM both on 10.0.0.0/24), which makes the peer's
        # reply path ambiguous. Force replies from this host's IP out its own
        # gretap so they are encapsulated with the correct VSID key.
        ip rule del from $ip/32 lookup $tbl 2>/dev/null || true
        ip rule add from $ip/32 lookup $tbl pref $tbl
        ip route replace $subnet dev $devname table $tbl
    "
    sleep 1
}

peer_delete_gretap(){
    local devname="$1"
    docker exec "$PEER" sh -lc "ip link del $devname 2>/dev/null || true"
}

cleanup_all(){
    peer_delete_gretap gretap5000 || true
    peer_delete_gretap gretap6000 || true
    peer_delete_gretap gretapUM || true
    delete_tunnel_map tunnel1 map1 || true
    delete_tunnel_map tunnel1 map2 || true
    delete_tunnel tunnel1 || true
    # Drop the source-based-routing rules left by peer_create_gretap so a
    # re-run starts from a clean routing policy.
    docker exec "$PEER" sh -c 'for p in $(ip rule show | awk -F: "/^[0-9]+:/ && \$1 !~ /^(0|32766|32767)$/ {print \$1}"); do ip rule del pref $p 2>/dev/null; done' || true
}

# ---------------------------------------------------------------------------
# Connectivity assertions
# ---------------------------------------------------------------------------

assert_ping(){
    local src_container="$1" dst_ip="$2" expected="$3"
    local rc
    docker exec "$src_container" ping -c 3 -W 1 "$dst_ip"
    rc=$?
    if [[ "$expected" == "pass" && $rc -ne 0 ]]; then fail "Expected ping from $src_container to $dst_ip to PASS"; return 1; fi
    if [[ "$expected" == "drop" && $rc -eq 0 ]]; then fail "Expected ping from $src_container to $dst_ip to FAIL (VSID/VLAN isolation)"; return 1; fi
}

assert_peer_ping(){
    local devname="$1" dst_ip="$2" expected="$3"
    local rc
    docker exec "$PEER" sh -lc "ping -I $devname -c 3 -W 1 $dst_ip"
    rc=$?
    if [[ "$expected" == "pass" && $rc -ne 0 ]]; then fail "Expected ping from peer's $devname to $dst_ip to PASS"; return 1; fi
    if [[ "$expected" == "drop" && $rc -eq 0 ]]; then fail "Expected ping from peer's $devname to $dst_ip to FAIL"; return 1; fi
}
