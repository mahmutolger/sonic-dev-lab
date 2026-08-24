| NvgreTunnelOrch feature                    | nvgretunnelmgrd | Kernel support                            |
|-------------------------------------------|-----------------|-------------------------------------------|
| Tunnel type NVGRE (GRE/TEB 0x6558)        | Yes             | Yes   (gretap / ip6gretap)                |
| Encap src_ip (local VTEP)                 | Yes             | Yes   (gretap `local`)                    |
| IPv4 / IPv6 src_ip                        | Yes             | Yes   (gretap / ip6gretap)                |
| Underlay interface (RIF)                  | No              | Yes   (kernel route lookup)               |
| Encap mapper: VLAN -> VSID                | No              | Yes   (tc flower + tunnel_key set)        |
| Encap mapper: Bridge -> VSID              | No              | Partial (tc flower on bridge port)        |
| Decap mapper: VSID -> VLAN                | Yes             | Yes   (gretap key + bridge access VLAN)   |
| Decap mapper: VSID -> Bridge              | No              | Partial (bridge master)                   |
| Tunnel termination P2MP (decap-any)       | Yes             | Yes   (gretap `remote any`)               |
| Terminate on dst == src_ip                | Yes             | Yes   (gretap `local`)                    |
| Virtual Router (VR)                       | No              | Partial (VRF / netns)                     |
| VSID -> VLAN map entry (per-VSID config)  | Yes             | Yes   (one gretap per VSID)               |
| VSID 24-bit range validation              | Yes             | N/A   (daemon)                            |
| VLAN existence validation                 | Yes             | N/A   (daemon)                            |
| Duplicate tunnel / map detection          | Yes             | N/A   (daemon)                            |
| Tunnel delete                             | Yes             | Yes   (ip link del)                       |
| Map entry delete                          | Yes             | Yes   (ip link del)                       |
| Tunnel delete cascade to maps             | No              | N/A   (HLD: user removes maps first)      |
| VSID encoding (high 24 bits, RFC 7637)    | Yes             | Yes   (GRE key = vsid << 8)               |
| FlowID (low 8 bits)                       | No              | Partial (static key = exact 32-bit match) |
| Device-name collision safety              | Yes             | N/A   (FNV-1a hash)                       |
| Shell-injection surface                   | Yes (allowlist) | N/A   (stopgap; netlink rewrite deferred) |
| Idempotent re-program                     | Yes             | N/A   (delete-before-add)                 |
| Partial-failure rollback                  | Yes             | N/A   (daemon)                            |
| Bridge-not-up defer                       | Yes             | N/A   (daemon)                            |
| Restart reconciliation                    | Yes             | N/A   (CONFIG_DB Consumer replay)         |
