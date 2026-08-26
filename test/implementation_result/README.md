# Implementation Result

Feature-mapping tables for the switchdev SAI→kernel conversion. Each file takes
one SAI orch agent (`XxxOrch`) and maps every feature it exposes onto its
switchdev kernel manager (`XxxMgr`), recording whether the Linux kernel can
express the feature and whether the manager implements it.

| File                            | SAI Orch        | Switchdev Mgr   |
| ------------------------------- | --------------- | --------------- |
| `acl_compare_result.md`         | AclOrch         | aclmgrd         |
| `mirror_compare_result.md`      | MirrorOrch      | mirrormgrd      |
| `policer_compare_result.md`     | PolicerOrch     | policermgrd     |
| `nvgretunnel_compare_result.md` | NvgreTunnelOrch | nvgretunnelmgrd |
| `qos_compare_result.md`         | QosOrch         | qosmgrd         |

## Columns

Each row is one feature:

| Column         | Values                                                                           |
| -------------- | -------------------------------------------------------------------------------- |
| Feature        | The SAI/Orch feature (table, field, action)                                      |
| Kernel support | `Yes` / `No` / `Partial` — is there a Linux `tc` (or `dcb`/`ethtool`) equivalent |
| Mgr            | `Yes` / `No` / `Partial` — does the switchdev daemon implement it                |

> `qos_compare_result.md` orders its columns `Feature | Kernel support | Mgr`;
> the other four use `Feature | Mgr | Kernel support`.
