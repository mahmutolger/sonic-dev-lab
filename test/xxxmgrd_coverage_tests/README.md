# XxxMgr Coverage Tests

CLI-driven coverage/regression tests for the switchdev kernel-manager daemons
(`*mgrd`). Each script drives the daemon's consumer path — `CONFIG_DB` →
daemon → kernel — then asserts the daemon stays alive and the expected state
appears (`STATE_DB` status, `tc` filters/qdiscs). No real traffic is generated.

Run **inside** a `sonic-vs` container.

## Run

```bash
docker cp test-<daemon>mgrd_claude.sh sonic-vs:/tmp/
docker exec sonic-vs bash /tmp/test-<daemon>mgrd_claude.sh
```

## Tests

| File                             | Daemon under test                              |
| -------------------------------- | ---------------------------------------------- |
| `test-aclmgrd_claude.sh`         | aclmgrd                                        |
| `test-mirrormgrd_claude.sh`      | mirrormgrd                                     |
| `test-policermgrd_claude.sh`     | policermgrd                                    |
| `test-nvgretunnelmgrd_claude.sh` | nvgretunnelmgrd                                |
| `test-qosmgrd_claude.sh`         | qosmgrd                                        |
| `test-qosmgrd_claude_backup.sh`  | qosmgrd (expanded coverage/regression variant) |

## Prerequisites

- `sonic-vs` running with `SWITCHDEV_FLAG=1`.
- The daemon under test is running (`pgrep -x <daemon>`).
- The interfaces the test programs exist (tests may create/expect dummy
  `Ethernet0`/`Ethernet4`).
