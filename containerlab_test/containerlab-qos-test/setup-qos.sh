#!/usr/bin/env bash
set -Eeuo pipefail

LAB="${LAB:-sonic-qos-lab}"
SONIC="clab-${LAB}-sonic"
H1="clab-${LAB}-h1"
H2="clab-${LAB}-h2"
H3="clab-${LAB}-h3"

# Port mapping assumption, same caveat as every other lab -- VERIFY with
# `show interfaces status`:
#   eth1 -> Ethernet0 (h1), eth2 -> Ethernet4 (h2), eth3 -> Ethernet8 (h3)
DST_PORT_IFACE="Ethernet4"

# Test-harness rate cap in Mbit/s applied to the switch's h2-facing port.
# WHY THIS EXISTS: containerlab veth links have no physical rate limit --
# they run at memory-copy speed. Two "line rate" senders fanning into one
# egress queue will never actually contend for bandwidth without something
# capping that egress port, so scheduler weighting and WRED would have
# nothing to bite on. This cap is what manufactures real congestion.
#
# IMPORTANT CAVEAT: this installs a root HTB qdisc on $DST_PORT_IFACE
# *before* qosmgrd's own config is loaded. If qosmgrd unconditionally
# installs its own root qdisc on that interface (rather than nesting classes
# under an existing one, or coexisting via a different mechanism), it will
# replace this cap and the congestion-dependent tests (QOS-04/05/06) will
# stop seeing real contention even though classification still works. If
# that happens, the fix is either: (a) have qosmgrd accept an externally-set
# port shaping rate instead of owning the root qdisc outright, or (b) apply
# this cap as a leaf/child under whatever qosmgrd creates instead of at
# the root. Re-check `tc qdisc show dev $DST_PORT_IFACE` after loading QoS
# config to see which one actually happened.
HARNESS_RATE_MBIT="${HARNESS_RATE_MBIT:-10}"

log(){ echo "[SETUP-QOS] $*"; }

log "Checking containers"
for c in "$SONIC" "$H1" "$H2" "$H3"; do
    docker inspect "$c" >/dev/null
done

log "Installing host tools (iperf3 for throughput, ethtool for pause counters)"
for h in "$H1" "$H2" "$H3"; do
    docker exec "$h" sh -c 'apk add --no-cache iproute2 iputils tcpdump busybox-extras iperf3 ethtool >/dev/null'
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
# do not start on boot. Start them manually here.
log "Starting switchdev daemons (workaround: not in supervisord)"
for d in qosmgrd; do
    if docker exec "$SONIC" bash -c "pgrep -x $d >/dev/null 2>&1"; then
        log "  $d already running"
    else
        docker exec -d "$SONIC" "/usr/bin/$d"
        log "  started $d"
    fi
done
sleep 1

log "Applying test-harness rate cap on $DST_PORT_IFACE (${HARNESS_RATE_MBIT}mbit) -- see comment above"
docker exec "$SONIC" bash -lc "
    tc qdisc del dev $DST_PORT_IFACE root 2>/dev/null || true
    tc qdisc add dev $DST_PORT_IFACE root handle 1: htb default 10
    tc class add dev $DST_PORT_IFACE parent 1: classid 1:10 htb rate ${HARNESS_RATE_MBIT}mbit ceil ${HARNESS_RATE_MBIT}mbit
"

log "Waiting for L2 state"
sleep 3

log "Baseline ping h1 -> h2"
docker exec "$H1" ping -c 3 -W 1 10.0.0.2

log "Baseline ping h3 -> h2"
docker exec "$H3" ping -c 3 -W 1 10.0.0.2

log "Starting iperf3 server on h2 (background, port 5201)"
docker exec -d "$H2" iperf3 -s

log "Setup complete"
