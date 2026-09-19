#!/usr/bin/env bash
set -u
# Read-only capture. Run from the matching switch folder, sudo bash ../04-evidence.sh.
umask 077
mkdir -p evidence
out="evidence/$(date -u +%Y%m%dT%H%M%SZ).txt"
{
 date -u
 ip -d link show Bridge
 ip -br addr
 bridge -d link show
 bridge vlan show
 bridge fdb show br Bridge
 docker exec stp supervisorctl status
 timeout 10 docker exec stp stpctl global
 timeout 10 docker exec stp stpctl vlan 100
 timeout 10 docker exec stp stpctl all
 sonic-db-cli CONFIG_DB HGETALL 'STP|GLOBAL'
 sonic-db-cli CONFIG_DB HGETALL 'STP_VLAN|Vlan100'
 sonic-db-cli APPL_DB KEYS 'STP*'
 systemctl --failed --no-pager
} >"$out" 2>&1
cat "$out"
echo 'Evidence collection does not declare a PASS.'
