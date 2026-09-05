# SONiC QoS Integration Test Lab

Communication-layer tests for `qosmgrd`, modeled on the ACL and mirror labs.
Since qosmgrd is still on your implementation roadmap rather than finished,
treat this as a scaffold to validate against as each phase lands, not a
suite that's guaranteed to pass on day one.

## Why this topology needs a rate cap (read this before anything else)

Scheduler weighting and WRED only mean anything under real congestion.
containerlab veth links have no physical bandwidth ceiling -- two "full
speed" senders fanning into one queue will never actually contend, so
`setup-qos.sh` installs a test-harness HTB rate cap (`10mbit` by default) on
the switch's h2-facing port (`Ethernet4`) *before* any QoS config loads.

**This is the single biggest environment risk in this lab.** If qosmgrd
installs its own root qdisc on that interface unconditionally, it will
replace this cap, and the congestion-dependent tests (QOS-04/05/06) will
stop seeing contention even though classification (QOS-01/02/03) still
passes fine. After loading QoS config, check:

```bash
docker exec clab-sonic-qos-lab-sonic tc qdisc show dev Ethernet4
```

If the harness's `htb 1:` is gone, either have qosmgrd nest its per-queue
classes under an externally-owned root qdisc, or move the cap to wherever
qosmgrd actually leaves room for it.

## Topology

Same shape as the ACL lab: switch + h1/h2/h3, VLAN 100 bridging all three.
h1 and h3 both send toward h2, competing for the capped `Ethernet4` egress.

## Run

```bash
containerlab deploy -t topology-qos.yml
./setup-qos.sh
./run_qos_tests.sh   # needs `jq` on the runner host, for iperf3 JSON output
```

## Coverage

01. DSCP->TC->Queue classification -- tagged traffic lands on the expected queue
02. A different DSCP value classifies to a different queue, without cross-contamination
03. Runtime TC_TO_QUEUE_MAP remap moves traffic to a new queue without touching DSCP_TO_TC_MAP
04. Strict-priority scheduler -- high-priority queue dominates bandwidth under the harness's capped congestion
05. WRR/DWRR scheduler -- weighted (3:1) bandwidth split under congestion
06. WRED -- sustained overload on a WRED-profiled queue produces real loss
07. PFC -- **config-level and best-effort software-counter-level only** (see caveat below)
08. Reconciliation -- kernel queue/tc state survives `qosmgrd` being killed; a
    remap made while it's down converges only after restart

## Known caveats to verify against your actual qosmgrd

- **PFC cannot be genuinely verified in this topology.** veth pairs have no
  PHY, so real 802.1Qbb pause-frame exchange between containers isn't
  possible regardless of what qosmgrd implements. QOS-07 only checks that
  `pfc_enable` lands in CONFIG_DB and reports (without asserting on) any
  pause counters `ethtool` happens to expose. If you need real PFC
  verification, that has to happen on actual hardware or a testbed with real
  NICs, not containerlab veth.
- `queue_packets()` first tries parsing `show queue counters`, then falls
  back to `tc -s class show ... classid 1:<queue+1>` assuming queue N maps
  to tc classid `1:N+1` -- a common HTB/PRIO convention, not a guarantee.
  Adjust to match however qosmgrd actually numbers its tc classes.
- Config is loaded via `config apply-patch` (JSON Patch against CONFIG_DB)
  rather than a dedicated CLI subcommand, since stock sonic-utilities
  doesn't have one for most QoS tables. Same schema-format caveat as the
  ACL/mirror labs applies if your loader differs.
- MPLS/rewrite maps (last item on your roadmap) aren't covered here yet --
  worth its own pass once that phase starts.
