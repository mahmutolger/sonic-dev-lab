#!/usr/bin/env bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo'; exit 1; }
# Run FROM the node-specific folder on the SONiC host. Never overwrite a backup.
umask 077
mkdir backup
for table in INTERFACE PORT VLAN VLAN_MEMBER VLAN_INTERFACE STP STP_VLAN STP_PORT STP_VLAN_PORT; do
 sonic-cfggen -d --var-json "$table" > "backup/$table.json"
done
ip -j -d link show > backup/links.json
ip -j addr show > backup/addresses.json
bridge -j vlan show > backup/kernel-vlans.json
systemctl is-active stp.service > backup/stp-service.txt || true
docker ps -a --format '{{.Names}} {{.Status}}' > backup/containers.txt
# Deliberately excludes user/password tables and full database dumps.
