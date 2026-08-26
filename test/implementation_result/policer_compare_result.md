| PolicerOrch feature                     | policermgr  | Kernel support                            |
|----------------------------------------|-------------|-------------------------------------------|
| meter_type (packets / bytes)           | Yes         | Yes   (rate vs pkts_rate)                 |
| mode sr_tcm (single-rate)              | Yes         | Yes   (single-rate police)                |
| mode tr_tcm (two-rate)                 | Yes         | Yes   (peakrate / mtu)                    |
| mode storm_control                     | Yes         | Yes   (tc police on dst_mac)              |
| color (aware / blind)                  | Yes (parsed)| N/A   (informational, no tc equivalent)   |
| cir                                    | Yes         | Yes   (rate / pkts_rate)                  |
| cbs                                    | Yes         | Yes   (burst / pkts_burst)                |
| pir                                    | Yes         | Yes   (peakrate)                          |
| pbs                                    | Yes         | Yes   (mtu)                               |
| green_packet_action                    | Yes         | Yes   (conform-exceed conform)            |
| red_packet_action                      | Yes         | Yes   (conform-exceed exceed)             |
| yellow_packet_action                   | Yes (parsed)| Partial (tc police is 2-color only)       |
| packet actions (drop/forward/copy/     | Yes         | Yes   (mapped to drop / pipe)             |
|   copy_cancel/trap/log/deny/transit)   |             |                                           |
| policerExists                          | Yes         | N/A   (daemon)                            |
| getPolicerOid (SAI)                    | No          | N/A   (no SAI)                            |
| increaseRefCount / decreaseRefCount    | Yes         | N/A   (daemon)                            |
| defer delete while referenced          | Yes         | N/A   (daemon)                            |
| PORT_STORM_CONTROL table               | Yes         | Yes   (flower dst_mac + police)           |
| storm broadcast                        | Yes         | Yes   (dst_mac ff:ff:ff:ff:ff:ff)         |
| storm unknown-unicast                  | Yes         | Yes   (dst_mac unicast mask)              |
| storm unknown-multicast                | Yes         | Yes   (dst_mac multicast mask)            |
| kbps -> rate conversion                | Yes         | Yes   (kbps * 1000 -> bits/sec)           |
| mandatory field validation             | Yes         | N/A   (daemon)                            |
| enum value validation                  | Yes         | N/A   (daemon)                            |
| unknown-field rejection                | Yes         | N/A   (daemon)                            |
| state writeback (status / meter_type)  | Yes         | N/A   (STATE_DB)                          |
