# Current blockers and required deployment work

Read-only checks on SW1 on 2026-09-19:
- `/usr/bin/stpmgrd` exists inside swss; `/usr/bin/stpd` does not.
- No docker-stp image appears in `docker images`.
- `systemctl list-unit-files 'stp*'` lists zero units.
- `config spanning_tree --help` returns “No such command”.
The other two nodes must be checked independently before applying this plan.

1. Supply a compatible STP-enabled image. Build configuration uses `INCLUDE_STP = y`
   (rules/docker-stp.mk). Integrate the matching STP package, docker-stp container,
   service and utilities. This folder does not run a full build or replace SWSS.
2. Resolve switchdev readiness in the owning source repo: stpmgrd calls
   `isPortInitDone()` and waits indefinitely for `PORT_TABLE:PortInitDone` in
   APPL_DB (src/sonic-swss/cfgmgr/stpmgr.cpp). Use actual CONFIG_DB/STATE_DB/kernel
   readiness for a strict APP_DB-free product. This folder does NOT forge this key.
3. Audit port speed lookup: StpSync::getPortSpeed reads APP_PORT_TABLE. Explicit
   path_cost=20000 in this plan avoids relying on auto cost, but does not repair
   the underlying APP_DB dependency.
4. STP telemetry uses ProducerStateTable in stpsync/stp_sync.h. The bypass build
   can suppress these updates. Use stpctl plus kernel evidence for lab observation;
   redirect telemetry to an appropriate supported database for the product.
5. Verify kernel enforcement in the deployed binary, not merely current source.
   stp_util.c removes VLAN membership when blocking and adds it when forwarding.
   Never close the triangle until this is demonstrated with a loop-free setup.
6. Check the baseline matches: no preexisting STP, Vlan100, memberships or SVI;
   Ethernet0=10.0.0.0/31, Ethernet4=10.0.0.2/31, both originally admin up. If it
   differs, revise the scripts and rollback from the backup before proceeding.

Do not use native Linux STP as a substitute and report that as stpd success.
Do not inject APP_DB readiness or disable health checks merely to get a PASS.
