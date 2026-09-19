# STP execution attempt — 2026-09-19

Attempted `sudo -n systemctl start stp.service` on all three GNS3 switches.
All three returned: `Failed to start stp.service: Unit stp.service not found.`
All three have stpmgrd in swss, no stpd in swss, and no existing stp container.
No matching built stpd, STP deb, or docker-stp archive was found in the checked local artifact paths.

Result: BLOCKED before topology configuration. No STP convergence, traffic or failover test ran.
No interface or VLAN configuration was changed. Missing runtime deployment and switchdev
APP_DB compatibility must be resolved before continuing. See PREREQUISITES.md.
