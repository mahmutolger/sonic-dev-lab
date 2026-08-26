| AclOrch feature                        | aclmgr  | Kernel support                          |
|----------------------------------------|---------|-----------------------------------------|
| SRC_IP                                 | Yes     | Yes   (src_ip)                          |
| DST_IP                                 | Yes     | Yes   (dst_ip)                          |
| SRC_IP_MASK                            | Yes     | Yes   (prefix)                          |
| DST_IP_MASK                            | Yes     | Yes   (prefix)                          |
| SRC_IPV6                               | Yes     | Yes   (src_ip v6)                       |
| DST_IPV6                               | Yes     | Yes   (dst_ip v6)                       |
| L4_SRC_PORT                            | Yes     | Yes   (src_port)                        |
| L4_DST_PORT                            | Yes     | Yes   (dst_port)                        |
| L4_SRC_PORT_RANGE                      | Yes     | Yes   (src_port range)                  |
| L4_DST_PORT_RANGE                      | Yes     | Yes   (dst_port range)                  |
| IP_PROTOCOL                            | Yes     | Yes   (ip_proto)                        |
| NEXT_HEADER (IPv6)                     | Yes     | Yes   (ip_proto)                        |
| TCP_FLAGS                              | Yes     | Yes   (tcp_flags)                       |
| DSCP                                   | Yes     | Yes   (ip_tos)                          |
| ETHER_TYPE                             | Yes     | Yes   (protocol)                        |
| VLAN_ID                                | Yes     | Yes   (vlan_id)                         |
| IP_TYPE                                | Yes     | Yes   (protocol ethertype)              |
| ICMP_TYPE                              | Yes     | Yes   (icmp_type)                       |
| ICMP_CODE                              | Yes     | Yes   (icmp_code)                       |
| ICMPV6_TYPE                            | Yes     | Yes   (icmp_type)                       |
| ICMPV6_CODE                            | Yes     | Yes   (icmp_code)                       |
| TC (traffic class match)               | No      | No    (no tc equivalent)                |
| TUNNEL_VNI                             | No      | Yes   (enc_key_id)                      |
| INNER_* (tunnel inner match)           | No      | Partial (enc_* keys)                    |
| BTH_OPCODE / AETH_SYNDROME (RDMA)      | No      | No                                      |
| META_DATA                              | No      | No                                      |
| PACKET_ACTION FORWARD                  | Yes     | Yes   (ok)                              |
| PACKET_ACTION DROP                     | Yes     | Yes   (drop)                            |
| PACKET_ACTION REDIRECT                 | Yes     | Yes   (mirred redirect)                 |
| PACKET_ACTION COPY                     | No      | Partial (no direct copy-to-cpu)         |
| PACKET_ACTION DO_NOT_NAT               | No      | No                                      |
| PACKET_ACTION DISABLE_TRIM             | No      | No                                      |
| REDIRECT_ACTION                        | Yes     | Yes   (mirred redirect)                 |
| MIRROR_INGRESS_ACTION                  | Yes     | Yes   (mirred mirror)                   |
| MIRROR_EGRESS_ACTION                   | Yes     | Yes   (mirred mirror)                   |
| MIRROR_ACTION                          | Yes     | Yes   (mirred mirror)                   |
| POLICER_ACTION                         | Yes     | Yes   (police)                          |
| DSCP_ACTION (set)                      | Yes     | Yes   (pedit)                           |
| COUNTER                                | No      | Partial (tc -s, no writeback)           |
| META_DATA_ACTION                       | No      | No                                      |
| INNER_SRC_MAC_REWRITE_ACTION           | No      | Partial (pedit)                         |
| L3 table type                          | Yes     | Yes                                      |
| L3V6 table type                        | Yes     | Yes                                      |
| L3V4V6 table type                      | Yes     | Yes                                      |
| MIRROR table type                      | Yes     | Yes   (mirred mirror)                    |
| MIRRORV6 table type                    | Yes     | Yes                                      |
| MIRROR_DSCP table type                 | Yes     | Partial (DSCP trigger not distinct)      |
| CTRLPLANE table type                   | Yes     | Partial (trap semantics approximate)     |
| DROP table type                        | Yes     | Yes   (catch-all drop)                   |
| EGR_SET_DSCP table type                | Yes     | Yes   (egress pedit)                     |
| PFCWD table type                       | No      | No                                       |
| MCLAG table type                       | No      | No                                       |
| MUX table type                         | No      | No                                       |
| MARK_META / MARK_META_V6               | No      | No                                       |
| DTEL (flow/drop watchlist)             | No      | No                                       |
| Stage (ingress / egress)               | Yes     | Yes   (clsact ingress/egress)            |
| ACL_TABLE_TYPE templates               | Partial | N/A   (informational, not enforced)      |
| Priority ordering                      | Yes     | Yes   (tc prio)                          |
| Port binding (ports list)              | Yes     | Yes                                      |
| LAG port binding (PortChannel)         | Partial | Yes   (bond lower_*)                     |
| State writeback (status)               | Yes     | N/A   (STATE_DB)                         |
| Counters writeback (packets/bytes)     | No      | Partial (tc -s, read-only)               |
| Warm reboot                            | Yes     | N/A   (daemon)                           |
