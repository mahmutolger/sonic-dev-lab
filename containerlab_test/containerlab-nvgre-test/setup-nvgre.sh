#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-nvgre-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"
PEER="clab-${LAB}-peer"

# Port mapping assumption -- VERIFY with `show interfaces status`:
#   eth1 -> Ethernet0  (h1, VLAN 100)
#   eth2 -> Ethernet4  (h2, VLAN 100)
#   eth3 -> Ethernet8  (h3, VLAN 200)
#   eth4 -> Ethernet12 (peer, L3 underlay)

log(){ echo "[SETUP-NVGRE] $*"; }

log "Checking containers"
for c in "$SONIC" "$H1" "$H2" "$H3" "$PEER"; do
    docker inspect "$c" >/dev/null
done

log "Installing host tools"
for h in "$H1" "$H2" "$H3" "$PEER"; do
    docker exec "$h" sh -c 'apk add --no-cache iproute2 iputils tcpdump busybox-extras >/dev/null'
done

log "Configuring VLAN 100 hosts (h1, h2)"
docker exec "$H1" ip addr flush dev eth1
docker exec "$H2" ip addr flush dev eth1
docker exec "$H1" ip addr add 10.0.0.1/24 dev eth1
docker exec "$H2" ip addr add 10.0.0.2/24 dev eth1
docker exec "$H1" ip link set eth1 up
docker exec "$H2" ip link set eth1 up

log "Configuring VLAN 200 host (h3) -- separate subnet, separate segment"
docker exec "$H3" ip addr flush dev eth1
docker exec "$H3" ip addr add 10.1.0.3/24 dev eth1
docker exec "$H3" ip link set eth1 up

log "Configuring peer's L3 underlay address"
docker exec "$PEER" ip addr flush dev eth1
docker exec "$PEER" ip addr add 172.16.98.1/30 dev eth1
docker exec "$PEER" ip link set eth1 up

# VSID isolation: the peer simulates one remote host per VSID as separate
# gretap devices sharing a single IP namespace. arp_ignore=1 makes the peer
# answer ARP only on the interface that owns the target IP, so an unmapped
# VSID's address (e.g. 10.0.0.60 on gretapUM) is not answered via the mapped
# VSID's gretap (e.g. gretap5000) — which would otherwise leak traffic.
docker exec "$PEER" sh -c 'sysctl -w net.ipv4.conf.all.arp_ignore=1 >/dev/null; sysctl -w net.ipv4.conf.default.arp_ignore=1 >/dev/null'

log "Fixing stale DEVICE_METADATA switch_type (switch -> npu) for YANG validation"
docker exec "$SONIC" bash -lc 'redis-cli -n 4 HSET "DEVICE_METADATA|localhost" switch_type npu >/dev/null'

log "Configuring SONiC ports/VLANs"
docker exec "$SONIC" bash -lc "
    config interface startup Ethernet0 || true
    config interface startup Ethernet4 || true
    config interface startup Ethernet8 || true
    config interface startup Ethernet12 || true
    config vlan add 100 || true
    config vlan add 200 || true
    config vlan member add -u 100 Ethernet0 || true
    config vlan member add -u 100 Ethernet4 || true
    config vlan member add -u 200 Ethernet8 || true
"

# WORKAROUND: switchdev portsyncd leaves STATE_DB PORT_TABLE empty, so
# portmgrd/vlanmgrd never bring the veth ports up or enslave them to the Bridge.
# Wire the flat L2 directly. Ethernet12 is the L3 underlay (NOT bridged).
log "Manually wiring L2 (workaround for switchdev port/vlan mgmt)"
docker exec "$SONIC" bash -lc '
    ip link set Ethernet0 up
    ip link set Ethernet4 up
    ip link set Ethernet8 up
    ip link set Ethernet12 up
    ip link set Ethernet0 master Bridge
    ip link set Ethernet4 master Bridge
    ip link set Ethernet8 master Bridge
    bridge vlan add dev Ethernet0 vid 100 pvid untagged
    bridge vlan add dev Ethernet4 vid 100 pvid untagged
    bridge vlan add dev Ethernet8 vid 200 pvid untagged
'

# WORKAROUND: the switchdev daemons are not registered in supervisord, so they
# do not start on boot. Start them manually here.
log "Starting switchdev daemons (workaround: not in supervisord)"
for d in nvgretunnelmgrd; do
    if docker exec "$SONIC" bash -c "pgrep -x $d >/dev/null 2>&1"; then
        log "  $d already running"
    else
        docker exec -d "$SONIC" "/usr/bin/$d"
        log "  started $d"
    fi
done
sleep 1

log "Configuring switch-side NVGRE underlay endpoint on Ethernet12"
docker exec "$SONIC" bash -lc 'config interface ip add Ethernet12 172.16.98.2/30 || true'
# intfmgrd is also affected by the STATE_DB gap, so set the /30 directly too.
docker exec "$SONIC" bash -lc 'ip addr add 172.16.98.2/30 dev Ethernet12 2>/dev/null || true'

log "Waiting for L2/L3 state"
sleep 3

log "Baseline ping h1 -> h2 (VLAN 100 local bridge, sanity check before adding tunnel complexity)"
docker exec "$H1" ping -c 3 -W 1 10.0.0.2

log "Baseline ping switch(Ethernet12) -> peer (underlay reachability)"
docker exec "$SONIC" bash -lc 'ping -c 3 -W 1 172.16.98.1'

log "Setup complete"
