#!/usr/bin/env bash
set -euo pipefail
[[ $EUID == 0 ]] || { echo 'Run with sudo'; exit 1; }
# Stop instead of pretending the missing daemon/readiness problem is solved.
systemctl cat stp.service >/dev/null
[[ ${SWITCHDEV_STP_PREREQUISITES_VERIFIED:-no} == yes ]] || {
 echo 'Read PREREQUISITES.md. Missing daemon/readiness/telemetry must be resolved first.'; exit 1;
}
systemctl start stp.service
for i in $(seq 1 30); do
 if docker exec stp pgrep -x stpd >/dev/null && docker exec stp pgrep -x stpmgrd >/dev/null && docker exec stp test -S /var/run/stpipc.sock; then
  docker exec stp supervisorctl status
  echo 'Processes present; verify configuration reception using stpctl (not just pgrep).'
  exit 0
 fi
 sleep 2
done
echo 'STP startup failed; keep inter-switch ports DOWN'; exit 1
