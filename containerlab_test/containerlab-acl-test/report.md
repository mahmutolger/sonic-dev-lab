# Containerlab ACL Test - Results

Date: 2026-08-30

| Test   | Description                       | Result  |
| ------ | --------------------------------- | ------- |
| ACL-01 | Baseline connectivity (no ACL)    | PASSED  |
| ACL-02 | Drop by SRC_IP                    | PASSED  |
| ACL-03 | Drop by DST_IP                    | PASSED  |
| ACL-04 | Drop by SRC_IP + DST_IP           | PASSED  |
| ACL-05 | Drop by ICMP (IP_PROTOCOL=1)      | PASSED  |
| ACL-06 | Drop by ETHER_TYPE (IPv4)         | PASSED  |
| ACL-07 | Drop by L4_SRC_PORT               | PASSED  |
| ACL-08 | Drop by L4_DST_PORT               | PASSED  |
| ACL-09 | Drop by L4_SRC_PORT + L4_DST_PORT | PASSED  |
| ACL-10 | Drop by L4_SRC_PORT_RANGE         | PASSED  |
| ACL-11 | Drop by L4_DST_PORT_RANGE         | PASSED  |
| ACL-12 | Drop by TCP_FLAGS                 | PASSED  |
| ACL-13 | Priority ordering (re-prioritize) | FAILED  |
| ACL-14 | Multiple rules                    | SKIPPED |
| ACL-15 | FORWARD action                    | PASSED  |
| ACL-16 | Modify rule (re-apply)            | SKIPPED |
| ACL-17 | Remove rule                       | PASSED  |
| ACL-18 | Reconciliation (daemon restart)   | SKIPPED |
| ACL-19 | Drop by UDP (IP_PROTOCOL=17)      | PASSED  |
| ACL-20 | Drop by DSCP                      | PASSED  |

## Notes

- ACL-13 FAILED: priority re-ordering leaves a stale old-priority tc filter.
  Root cause: deployed `/usr/bin/aclmgrd` predates commit `34b924ce`
  ("remove stale filter on priority change").
- ACL-14 / ACL-16 SKIPPED: grouped with the priority bug (ACL-13); deferred, not run this pass.
- ACL-18 SKIPPED: reconciliation (daemon restart) deferred; switchdev daemons are
  not registered in supervisord.
