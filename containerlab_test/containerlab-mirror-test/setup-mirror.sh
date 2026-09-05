#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-mirror-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"
MON="clab-${LAB}-mon"
COLLECTOR="clab-${LAB}-collector"

# Port mapping assumption -- VERIFY with `show interfaces status` after
# deploy, same caveat as the ACL lab:
#   eth1 -> Ethernet0  (h1)
#   eth2 -> Ethernet4  (h2)
#   eth3 -> Ethernet8  (h3)
#   eth4 -> Ethernet12 (mon, SPAN destination port)
#   eth5 -> Ethernet16 (collector, L3 ERSPAN endpoint)

log(){ echo "[SETUP-MIRROR] $*"; }

log "Checking containers"
for c in "$SONIC" "$H1" "$H2" "$H3" "$MON" "$COLLECTOR"; do
    docker inspect "$c" >/dev/null
done

log "Installing host tools"
for h in "$H1" "$H2" "$H3" "$MON" "$COLLECTOR"; do
    docker exec "$h" sh -c 'apk add --no-cache iproute2 iputils tcpdump busybox-extras >/dev/null'
done

log "Configuring traffic-host addresses (h1/h2/h3)"
docker exec "$H1" ip addr flush dev eth1
docker exec "$H2" ip addr flush dev eth1
docker exec "$H3" ip addr flush dev eth1
docker exec "$H1" ip addr add 10.0.0.1/24 dev eth1
docker exec "$H2" ip addr add 10.0.0.2/24 dev eth1
docker exec "$H3" ip addr add 10.0.0.3/24 dev eth1
for h in "$H1" "$H2" "$H3"; do docker exec "$h" ip link set eth1 up; done

log "mon stays L3-unconfigured -- it only needs to see raw frames, promiscuously"
docker exec "$MON" ip link set eth1 promisc on
docker exec "$MON" ip link set eth1 up

log "Configuring ERSPAN collector L3 endpoint"
docker exec "$COLLECTOR" ip addr flush dev eth1
docker exec "$COLLECTOR" ip addr add 172.16.99.1/30 dev eth1
docker exec "$COLLECTOR" ip link set eth1 up

log "Configuring SONiC ports/VLAN (h1/h2/h3 only -- mon/collector are NOT bridge members)"
docker exec "$SONIC" bash -lc '
    config interface startup Ethernet0 || true
    config interface startup Ethernet4 || true
    config interface startup Ethernet8 || true
    config interface startup Ethernet12 || true
    config interface startup Ethernet16 || true
    config vlan add 100 || true
    config vlan member add -u 100 Ethernet0 || true
    config vlan member add -u 100 Ethernet4 || true
    config vlan member add -u 100 Ethernet8 || true
'

# WORKAROUND: switchdev portsyncd leaves STATE_DB PORT_TABLE empty, so
# portmgrd/vlanmgrd never bring the veth ports up or enslave them to the
# Bridge. Wire the flat L2 directly. Ethernet12/16 (mon/collector) are brought
# up but NOT bridged (mon = SPAN dst, collector = ERSPAN L3 endpoint).
log "Manually wiring L2 (workaround for switchdev port/vlan mgmt)"
docker exec "$SONIC" bash -lc '
    ip link set Ethernet0 up
    ip link set Ethernet4 up
    ip link set Ethernet8 up
    ip link set Ethernet12 up
    ip link set Ethernet16 up
    ip link set Ethernet0 master Bridge
    ip link set Ethernet4 master Bridge
    ip link set Ethernet8 master Bridge
    bridge vlan add dev Ethernet0 vid 100 pvid untagged
    bridge vlan add dev Ethernet4 vid 100 pvid untagged
    bridge vlan add dev Ethernet8 vid 100 pvid untagged
'

# WORKAROUND: the switchdev daemons (mirrormgrd/aclmgrd) are not registered in
# supervisord, so they do not start on boot. Start them manually here. Proper
# fix: register them in supervisord.conf and rebuild the image.
log "Starting switchdev daemons (workaround: not in supervisord)"
for d in mirrormgrd aclmgrd; do
    if docker exec "$SONIC" bash -c "pgrep -x $d >/dev/null 2>&1"; then
        log "  $d already running"
    else
        docker exec -d "$SONIC" "/usr/bin/$d"
        log "  started $d"
    fi
done
sleep 1

log "Configuring switch-side ERSPAN L3 endpoint on Ethernet16"
docker exec "$SONIC" bash -lc 'config interface ip add Ethernet16 172.16.99.2/30 || true'
# intfmgrd is also affected by the STATE_DB gap, so set the /30 directly too.
docker exec "$SONIC" bash -lc 'ip addr add 172.16.99.2/30 dev Ethernet16 2>/dev/null || true'

log "Waiting for L2/L3 state"
sleep 3

log "Baseline ping h1 -> h2"
docker exec "$H1" ping -c 3 -W 1 10.0.0.2

log "Baseline ping h1 -> h3"
docker exec "$H1" ping -c 3 -W 1 10.0.0.3

log "Baseline ping switch(Ethernet16) -> collector (ERSPAN path reachability)"
docker exec "$SONIC" bash -lc 'ping -c 3 -W 1 172.16.99.1'

log "Setup complete"
