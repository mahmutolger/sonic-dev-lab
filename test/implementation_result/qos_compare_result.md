| QosOrch feature                                  | Kernel support                            | qosmgrd |
|--------------------------------------------------|-------------------------------------------|---------|
| DSCP_TO_TC_MAP (dscp -> tc)                      | Yes   (tc filter skbedit priority)        | Yes     |
| MPLS_TC_TO_TC_MAP (mpls_exp -> tc)               | No    (no clean tc offload)               | No      |
| DOT1P_TO_TC_MAP (dot1p -> tc)                    | Yes   (tc filter skbedit priority)        | Yes     |
| TC_TO_QUEUE_MAP (tc -> queue)                    | Yes   (tc qdisc mqprio map)               | Yes     |
| SCHEDULER (DWRR/WRR/STRICT, cir/cbs/pir/pbs)     | Yes   (sch_drr / sch_prio / sch_tbf)      | Yes     |
| WRED_PROFILE - single-color (red) + ECN          | Yes   (sch_red min/max/prob, ecn)         | Yes     |
| WRED_PROFILE - color-aware (green/yellow)        | No    (gred is per-flow VQ, not per-color)| No      |
| PORT_QOS_MAP - map binding                       | Yes   (apply maps per interface)          | Yes     |
| PORT_QOS_MAP - pfc_enable                        | Partial (dcb / ethtool, driver-specific)  | No      |
| PORT_QOS_MAP - pfcwd_sw_enable                   | No    (no kernel equivalent)              | No      |
| QUEUE (scheduler + wred_profile refs)            | Yes   (per-queue qdisc + red)             | Yes     |
| TC_TO_PRIORITY_GROUP_MAP (tc -> pg)              | No    (ASIC-internal buffering)           | No      |
| PFC_PRIORITY_TO_PRIORITY_GROUP_MAP (prio -> pg)  | No    (ASIC-internal)                     | No      |
| PFC_PRIORITY_TO_QUEUE_MAP (prio -> queue)        | Partial (dcb pfc / ethtool)               | No      |
| DSCP_TO_FC_MAP (dscp -> fc)                      | No    (SAI forwarding-class)              | No      |
| EXP_TO_FC_MAP (mpls_exp -> fc)                   | No    (SAI forwarding-class)              | No      |
| TC_TO_DOT1P_MAP (tc -> dot1p, egress PCP)        | Partial (tc vlan modify prio)             | No      |
| TC_TO_DSCP_MAP (tc -> dscp, egress rewrite)      | Yes   (tc pedit munge dsfield)            | Yes     |
