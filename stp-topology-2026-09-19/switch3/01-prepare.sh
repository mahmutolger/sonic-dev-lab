#!/usr/bin/env bash
set -euo pipefail
cd -- "$(dirname -- "$0")"
# Run on the matching SONiC host, as root, AFTER backup and review.
[[ $EUID == 0 ]] || { echo 'Run with sudo'; exit 1; }
[[ -s backup/INTERFACE.json ]] || { echo 'Run ../00-backup.sh here first'; exit 1; }
# Missing runtime is a hard blocker on the currently deployed image.
systemctl cat stp.service >/dev/null
python3 ../check-baseline.py
# This script deliberately keeps BOTH links down. Coordinate all three nodes.
config interface shutdown Ethernet0
config interface shutdown Ethernet4
config interface ip remove Ethernet0 10.0.0.0/31
config interface ip remove Ethernet4 10.0.0.2/31
# Merge only these tables; this is NOT a complete config_db.json replacement.
sonic-cfggen -j config.delta.json --write-to-db
ip -d link show Bridge
bridge vlan show
# Keep links DOWN until the startup prerequisites and cross-node sequence pass.
