#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-policer-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"

# Port mapping assumption -- VERIFY with `show interfaces status`:
#   eth1 -> Ethernet0 (h1), eth2 -> Ethernet4 (h2), eth3 -> Ethernet8 (h3)

log(){ echo "[SETUP-POLICER] $*"; }

log "Checking containers"
for c in "$SONIC" "$H1" "$H2" "$H3"; do
    docker inspect "$c" >/dev/null
done

log "Installing host tools"
for h in "$H1" "$H2" "$H3"; do
    docker exec "$h" sh -c 'apk add --no-cache iproute2 iputils tcpdump busybox-extras iperf3 >/dev/null'
done

log "Configuring host addresses"
docker exec "$H1" ip addr flush dev eth1
docker exec "$H2" ip addr flush dev eth1
docker exec "$H3" ip addr flush dev eth1
docker exec "$H1" ip addr add 10.0.0.1/24 dev eth1
docker exec "$H2" ip addr add 10.0.0.2/24 dev eth1
docker exec "$H3" ip addr add 10.0.0.3/24 dev eth1
for h in "$H1" "$H2" "$H3"; do docker exec "$h" ip link set eth1 up; done

log "Fixing stale DEVICE_METADATA switch_type (switch -> npu) for YANG validation"
docker exec "$SONIC" bash -lc 'redis-cli -n 4 HSET "DEVICE_METADATA|localhost" switch_type npu >/dev/null'

log "Configuring SONiC ports/VLAN"
docker exec "$SONIC" bash -lc "
    config interface startup Ethernet0 || true
    config interface startup Ethernet4 || true
    config interface startup Ethernet8 || true
    config vlan add 100 || true
    config vlan member add -u 100 Ethernet0 || true
    config vlan member add -u 100 Ethernet4 || true
    config vlan member add -u 100 Ethernet8 || true
"

# WORKAROUND: switchdev portsyncd leaves STATE_DB PORT_TABLE empty, so
# portmgrd/vlanmgrd never bring the veth ports up or enslave them to the Bridge.
# Wire the flat L2 directly.
log "Manually wiring L2 (workaround for switchdev port/vlan mgmt)"
docker exec "$SONIC" bash -lc '
    ip link set Ethernet0 up
    ip link set Ethernet4 up
    ip link set Ethernet8 up
    ip link set Ethernet0 master Bridge
    ip link set Ethernet4 master Bridge
    ip link set Ethernet8 master Bridge
    bridge vlan add dev Ethernet0 vid 100 pvid untagged
    bridge vlan add dev Ethernet4 vid 100 pvid untagged
    bridge vlan add dev Ethernet8 vid 100 pvid untagged
'

# WORKAROUND: the switchdev daemons are not registered in supervisord, so they
# do not start on boot. Start them manually here. Proper fix: register them in
# supervisord.conf and rebuild the image.
log "Starting switchdev daemons (workaround: not in supervisord)"
for d in policermgrd aclmgrd qosmgrd; do
    if docker exec "$SONIC" bash -c "pgrep -x $d >/dev/null 2>&1"; then
        log "  $d already running"
    else
        docker exec -d "$SONIC" "/usr/bin/$d"
        log "  started $d"
    fi
done
sleep 1

log "Waiting for L2 state"
sleep 3

log "Baseline ping h1 -> h2"
docker exec "$H1" ping -c 3 -W 1 10.0.0.2

log "Baseline ping h3 -> h2"
docker exec "$H3" ping -c 3 -W 1 10.0.0.2

log "Starting iperf3 server on h2 (background, port 5201)"
docker exec -d "$H2" iperf3 -s

log "Setup complete"
