# SONiC Policer Integration Test Lab

Communication-layer tests for policer enforcement, in the two places SONiC's
schema exposes it: an ACL rule's `POLICER` action, and a `SCHEDULER` entry's
`pir`/`pbs` fields bound at port or queue level. Modeled on the ACL/mirror/QoS
labs, same conventions.

## Why no rate-cap hack is needed here (unlike the QoS scheduler-weighting lab)

Scheduler *weighting* (strict-priority/WRR) only matters when queues compete
for a capped link, so that lab had to manufacture congestion. A policer is
different: CIR/PIR is a per-flow token-bucket ceiling that's supposed to
apply on its own, regardless of whether anything else is competing for the
link. So a single flow offered well above the configured rate should get
capped by the policer itself -- no harness-level `tc` cap required. This
makes the test setup meaningfully simpler and the results easier to trust.

## Topology

Plain 3-host layout, no dedicated monitor/collector hosts needed: h1/h2/h3
bridged in VLAN 100. h1 is the policed sender, h2 is the receiver running
`iperf3 -s`, h3 is the negative/scope control (never bound to any
policer/shaper).

## Run

```bash
containerlab deploy -t topology-policer.yml
./setup-policer.sh
./run_policer_tests.sh   # needs `jq` on the runner host
```

## Coverage

**ACL-bound POLICER action (cases 01-06)**
01. sr_tcm, CIR=5Mbit vs. 20Mbit offered -- throughput converges near CIR
02. Negative scope control -- h3's unbound flow runs essentially unshaped
03. `red_packet_action=drop` produces real loss, not just a throughput cap
04. tr_tcm, CIR=5/PIR=15Mbit, yellow forwarded -- throughput converges near
    PIR (the hard ceiling), not CIR (which only affects coloring)
05. Runtime CIR update (5->10Mbit) takes effect without recreating the rule
06. Reconciliation -- kernel-programmed policer survives `aclmgrd` dying;
    removing the binding while it's down only converges after restart

**SCHEDULER-level shaper (cases 07-10)**
07. Port-level shaper (`pir` on `PORT_QOS_MAP.scheduler`) caps the whole port
08. Queue-level shaper only affects the shaped queue -- default/unclassified
    traffic on another queue stays unshaped
09. Runtime PIR update (8->16Mbit) takes effect live
10. Reconciliation for `qosmgrd` -- same persist/change-while-down/converge
    pattern as case 06, for the shaper path instead of the ACL-policer path

## Known assumptions to verify against your actual implementation

- `meter_type: bytes` with `cir`/`pir` in bytes/sec is used throughout
  (converted from the Mbit/s figures in each test via `mbit_to_bytes_per_sec`).
  If your policer only supports `packets` metering, these need reworking to
  packet-rate math instead of bitrate math.
- The tolerance band in `assert_throughput_near` defaults to **+/-30%**.
  SONiC's own hardware test suite tolerates roughly 10% on real ASICs (see
  `sonic-buildimage#12421` for a case where even that wasn't consistently
  met) -- a software/kernel-tc-based policer on SONiC-VS should be expected
  to be looser, not tighter, than hardware. Tune this once you've run the
  suite once and know your actual variance; don't just trust the default.
- Case 08 assumes traffic with no `DSCP_TO_TC_MAP` binding lands on Queue 0
  by default. If your classification defaults differently, adjust which
  queue is left unshaped.
- Same open schema-format question as the other three labs: the ACL rule
  JSON uses the colon-delimited `ACL_RULE_TABLE:table:rule` format already
  established in `acl_lib.sh`, loaded via `config acl update full`. The
  standalone `POLICER`/`SCHEDULER` tables are loaded via `config
  apply-patch` (pipe-delimited, standard JSON Patch), since there's no
  dedicated CLI subcommand for either in stock sonic-utilities. If your
  aclmgrd/qosmgrd expect something else, both loaders need matching changes.
