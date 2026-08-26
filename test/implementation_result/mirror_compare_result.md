| MirrorOrch feature                    | mirrormgrd | Kernel support                          |
|---------------------------------------|------------|-----------------------------------------|
| SPAN session (local mirror)           | Yes        | Yes   (tc mirred)                       |
| ERSPAN session (remote mirror)        | Yes        | Yes   (tc tunnel_key)                   |
| RX direction                          | Yes        | Yes   (clsact ingress)                  |
| TX direction                          | Yes        | Yes   (clsact egress)                   |
| BOTH direction                        | Yes        | Yes   (clsact ingress + egress)         |
| src_port (physical)                   | Yes        | Yes   (tc dev)                          |
| Multiple source ports                 | Yes        | Yes   (comma list)                      |
| LAG source port (member expansion)    | Partial    | Yes   (bond lower_*)                    |
| dst_port (monitor port)               | Yes        | Yes   (mirred dev)                      |
| dst_port validation (PHY-only)        | No         | N/A   (daemon-side check)               |
| src_ip (ERSPAN)                       | Yes        | Yes   (tunnel_key src_ip)               |
| dst_ip (ERSPAN)                       | Yes        | Yes   (tunnel_key dst_ip)               |
| gre_type                              | Partial    | Partial (id = GRE key, not protocol)    |
| dscp                                  | No         | No    (tunnel_key cannot express)       |
| ttl                                   | No         | No    (tunnel_key cannot express)       |
| queue (traffic class)                 | No         | No    (tc matchall has no TC)           |
| IPv6 ERSPAN                           | Partial    | Yes   (tc tunnel_key supports v6)       |
| policer (single-rate sr_tcm)          | Yes        | Yes   (tc police)                       |
| policer (two-rate tr_tcm)             | Yes        | Yes   (tc police peakrate/mtu)          |
| sample_rate (sampled mirroring)       | No         | Partial (act_sample/psample, not mirror)|
| truncate_size                         | No         | Yes   (tc truncate action)              |
| ERSPAN next-hop resolution (route)    | Partial    | Yes   (ip route get)                    |
| ERSPAN neighbor resolution (dst MAC)  | No         | Yes   (kernel ARP)                      |
| ERSPAN src MAC set                    | No         | Partial (tunnel device only)            |
| ERSPAN VLAN header encapsulation      | No         | Yes   (kernel bridge/VLAN)              |
| FDB resolution (VLAN monitor port)    | No         | Yes   (kernel FDB)                      |
| status writeback (active/inactive)    | Yes        | N/A   (STATE_DB)                        |
| rich STATE_DB fields (monitor_port,   | No         | N/A   (STATE_DB)                        |
|   dst_mac, route_prefix, vlan_id,     |            |                                         |
|   next_hop_ip)                        |            |                                         |
| Idempotent programming                | Yes        | N/A   (daemon)                          |
| Teardown                              | Yes        | Yes   (tc filter del)                   |
| Session refcount (shared sessions)    | No         | N/A   (daemon)                          |
| Warm-reboot reconciliation            | No         | N/A   (daemon)                          |
| Empty src_port -> inactive            | Yes        | N/A   (daemon)                          |
| Empty LAG -> inactive                 | Yes        | N/A   (daemon)                          |
| Unknown-attribute rejection           | No         | N/A   (daemon)                          |
| IP family validation (src/dst match)  | No         | N/A   (daemon)                          |
| Direction validation                  | Yes        | N/A   (daemon)                          |
| Next-hop / ECMP dynamic update        | No         | Yes   (kernel routing)                  |
| Neighbor (ARP) dynamic update         | No         | Yes   (kernel ARP)                      |
| FDB dynamic update                    | No         | Yes   (kernel FDB)                      |
| LAG member dynamic update             | No         | Yes   (kernel bond)                     |
| VLAN member dynamic update            | No         | Yes   (kernel)                          |
| Platform capability checks            | No         | N/A   (SAI)                             |
| HW resource availability              | No         | N/A   (SAI)                             |
| VOQ recirc-port handling              | No         | N/A   (SAI)                             |
| Multi-NPU namespace programming       | No         | N/A   (SAI)                             |
