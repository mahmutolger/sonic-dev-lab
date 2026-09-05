#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-acl-test}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"

log(){ echo "[SETUP] $*"; }
dexec(){ docker exec "$1" bash -lc "${*:2}"; }

log "Checking containers"
for c in "$SONIC" "$H1" "$H2" "$H3"; do
    docker inspect "$c" >/dev/null
 done

log "Installing host tools"
for h in "$H1" "$H2" "$H3"; do
    docker exec "$h" sh -c 'apk add --no-cache iproute2 iputils tcpdump busybox-extras >/dev/null'
done

log "Configuring host addresses"
docker exec "$H1" ip addr flush dev eth1
docker exec "$H2" ip addr flush dev eth1
docker exec "$H3" ip addr flush dev eth1
docker exec "$H1" ip addr add 10.0.0.1/24 dev eth1
docker exec "$H2" ip addr add 10.0.0.2/24 dev eth1
docker exec "$H3" ip addr add 10.0.0.3/24 dev eth1
for h in "$H1" "$H2" "$H3"; do docker exec "$h" ip link set eth1 up; done

log "Configuring SONiC ports/VLAN"
docker exec "$SONIC" bash -lc '
    config interface startup Ethernet0 || true
    config interface startup Ethernet4 || true
    config interface startup Ethernet8 || true
    config vlan add 100 || true
    config vlan member add -u 100 Ethernet0 || true
    config vlan member add -u 100 Ethernet4 || true
    config vlan member add -u 100 Ethernet8 || true
'

# WORKAROUND: switchdev portsyncd leaves STATE_DB PORT_TABLE empty, so
# portmgrd/vlanmgrd never bring the veth ports up or enslave them to the
# Bridge. Wire the flat L2 (ports up + Bridge master + VLAN 100 untagged)
# directly until that is fixed.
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

# WORKAROUND: the switchdev daemons (aclmgrd/policermgrd/mirrormgrd/
# nvgretunnelmgrd/qosmgrd) are not registered in supervisord, so they do not
# start on boot. Start them manually here. Proper fix: register them in
# supervisord.conf and rebuild the image.
log "Starting switchdev daemons (workaround: not in supervisord)"
for d in aclmgrd policermgrd mirrormgrd nvgretunnelmgrd qosmgrd; do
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

log "Baseline ping h1 -> h3"
docker exec "$H1" ping -c 3 -W 1 10.0.0.3

log "Setup complete"
