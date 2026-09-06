# Containerlab NVGRE Test — Results

Date: 2026-09-06

| Case     | Feature                 | Result |
| -------- | ----------------------- | ------ |
| NVGRE-01 | Baseline (no tunnel)    | PASSED |
| NVGRE-02 | Basic decap             | PASSED |
| NVGRE-03 | Unmapped VSID isolation | PASSED |
| NVGRE-04 | Map removal/re-add      | PASSED |
| NVGRE-05 | Dual-VSID isolation     | PASSED |
| NVGRE-06 | Tunnel teardown         | PASSED |
| NVGRE-07 | Reconciliation          | PASSED |
| NVGRE-08 | MTU (informational)     | PASSED |

## Notes

- 8/8 cases pass (exit 0). The suite started this pass at 3/8; the core
  tunnel-forwarding failure and several test-harness issues were fixed.
- Daemon fix — `nvgretunnelmgrd` created its gretap with `remote 0.0.0.0`
  (decap-only), so the return encap had no destination. Added an optional
  `dst_ip` to `NVGRE_TUNNEL` (YANG + CLI `--dst-ip`) and use it as the gretap
  `remote`. The GRE key encoding (VSID<<8) was already correct.
- Test-harness fixes (peer-side VSID isolation): `arp_ignore=1` to stop
  cross-gretap ARP leaking; per-gretap source-based routing to disambiguate
  same-subnet reply paths; deterministic per-VSID MAC so delete/re-create does
  not leave stale ARP/fdb; `gretap_device_exists` matches only the daemon's
  `ng%08x` devices (the base image ships a permanent `gretap0`); case_07 remap
  re-homes the peer gretap to the VLAN-200 subnet before asserting.
