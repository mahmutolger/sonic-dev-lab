# Three-switch PVST test configuration — review package

Status: PREPARED, NOT APPLIED, STP TEST NOT RUN. The deployed image lacks the STP
runtime; see PREREQUISITES.md. No live network settings were changed for this package.

Existing GNS3 project: my_switchdev_091926.

```text
                SW1 (root, 4096)
             E0 /              \ E4
            E0 /                \ E4
 SW2 (8192) E4 ---------------- E0 SW3 (12288)
                  redundant link
```

| Folder | GNS3 node suffix | Console | VLAN100 SVI | STP priority |
|---|---|---|---|---|
| switch1 | -1 | 127.0.0.1:5000 | 192.0.2.11/24 | 4096 |
| switch2 | -2 | 127.0.0.1:5002 | 192.0.2.12/24 | 8192 |
| switch3 | -3 | 127.0.0.1:5004 | 192.0.2.13/24 | 12288 |

All inter-switch links carry VLAN100 tagged. Remove the cloned routed /31 addresses
from Ethernet0 and Ethernet4; the new SVI addresses are unique. Leave unrelated
interfaces, management, and Loopback0 unchanged. Portfast, BPDU guard and root guard
are off on the inter-switch links. Classic PVST timers: hello 2s, max-age 20s,
forward-delay 15s; cost 20000 and port priority 128 on all six endpoints.

## Execution order after review and prerequisites

Copy this entire folder to each node using an available console/file-transfer path.
No password is embedded in any file. These scripts run ON the SONiC hosts, not on
the development workstation. Verify GNS3 identity; all three currently use hostname sonic.

1. Read PREREQUISITES.md and resolve runtime/source compatibility. Check the stated
   baseline before running scripts. Do not apply JSON as a replacement full config.
2. On each node, `cd switchN; sudo bash ../00-backup.sh` and inspect the scoped backups.
3. On all three nodes run `sudo bash ./01-prepare.sh`. Both links remain DOWN.
   The JSON is merged through sonic-cfggen because the deployed STP CLI is absent.
   A mid-script failure leaves links down: diagnose or roll back, do not blindly rerun.
4. On each node run `sudo env SWITCHDEV_STP_PREREQUISITES_VERIFIED=yes bash ../02-start-stp.sh`
   only after prerequisites are independently verified. This flag is an operator
   assertion, not a compatibility fix. Verify stpctl receives VLAN100 configuration.
5. Follow 03-open-tree.md, collect 04-evidence.sh, then the conditional triangle and
   failover procedure in 05-triangle-and-failover.md.
6. Rollback: first shut both links on ALL three nodes. Then on each run
   `sudo env ALL_NODES_ISOLATED=yes bash ./90-rollback.sh`. The supplied rollback
   targets only the documented clean initial baseline. Existing STP/VLAN100 config
   requires a revised restoration procedure from backups before applying anything.

No `config save` is issued. The package is a temporary lab configuration. Keep
backups and evidence in each node's subfolder; copy them back here after execution.
No STP PASS is claimed by generating these files or by successful daemon startup.
