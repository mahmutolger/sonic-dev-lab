# Containerlab QoS Test — Results

Date: 2026-09-06

| Case   | Feature                   | Result  |
| ------ | ------------------------- | ------- |
| QOS-01 | DSCP10 → Queue1           | PASSED  |
| QOS-02 | DSCP46 → Queue2 isolation | PASSED  |
| QOS-03 | Runtime remap → Queue3    | PASSED  |
| QOS-04 | STRICT priority           | PASSED  |
| QOS-05 | DWRR 1:3                  | PASSED  |
| QOS-06 | WRED overload             | PASSED  |
| QOS-07 | PFC config                | PASSED  |
| QOS-08 | Restart reconciliation    | SKIPPED |

## Notes

- 7/7 executed cases pass; QOS-08 (restart reconciliation) is SKIPPED per prior request.
- Three kernel-level bugs in `qosmgr.cpp` were fixed before this pass (see below);
  the earlier run scored 4/7.
- Fix 1 — DSCP classification: `flower ip_tos` silently produced a match-all filter on
  kernel 7.0.0-30 (the stale pref-110 filter had matched 19,424 pkts = all traffic), so
  QOS-02 could not isolate DSCP 46. Replaced with `u32 match ip tos 0x<hex> 0xfc`.
- Fix 2 — idempotency: `tc filter replace` (no handle) → `EEXIST` and
  `tc qdisc replace … htb` on a live root → "Change operation not supported";
  switched to delete-then-add.
- Fix 3 — STRICT scheduler used `rate 1gbit` on its queue classes, which defeats htb
  priority borrowing (no congestion shaping → QOS-04 saw 12/12 Mbps). Changed to
  `rate 1mbit` so `prio` governs (now SP_LOW 3.94 vs SP_HIGH 11.99 Mbps).
