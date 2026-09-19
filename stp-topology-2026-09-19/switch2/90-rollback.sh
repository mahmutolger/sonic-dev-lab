#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
[[ $EUID == 0 ]] || { echo 'Run with sudo'; exit 1; }
[[ -s backup/INTERFACE.json ]] || { echo 'Missing backup'; exit 1; }
# Coordinate ALL THREE nodes: shut links before stopping any STP daemon.
config interface shutdown Ethernet0
config interface shutdown Ethernet4
# Execute remaining steps only AFTER both links are down on ALL nodes.
[[ ${ALL_NODES_ISOLATED:-no} == yes ]] || { echo 'Isolate all nodes, then rerun with ALL_NODES_ISOLATED=yes'; exit 1; }
if systemctl cat stp.service >/dev/null 2>&1; then systemctl stop stp.service; fi
for key in 'STP|GLOBAL' 'STP_VLAN|Vlan100' 'STP_PORT|Ethernet0' 'STP_PORT|Ethernet4'; do
 sonic-db-cli CONFIG_DB DEL "$key"
done
config interface ip remove Vlan100 192.0.2.12/24
config vlan member del 100 Ethernet0
config vlan member del 100 Ethernet4
config vlan del 100
config interface ip add Ethernet0 10.0.0.0/31
config interface ip add Ethernet4 10.0.0.2/31
# Keep down until kernel confirms no Bridge master on either link.
for port in Ethernet0 Ethernet4; do
 [[ ! -e /sys/class/net/$port/master ]] || { echo "$port is still bridged: stop"; exit 1; }
done
config interface startup Ethernet0
config interface startup Ethernet4
# Restores the recorded routed lab baseline, including its duplicate IP issue.
# No config save was performed. Do not run against a changed baseline.
