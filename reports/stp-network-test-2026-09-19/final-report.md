# SONiC-VS STP Test Report

Timestamp: 2026-09-19 UTC

## Environment

- GNS3 project: `my_switchdev_091926`
- SONiC version: `feature_switchdev.0-dirty-20260919.193818`
- Kernel: `6.12.41+deb13-sonic-amd64`
- STP implementation: SONiC `stpd` + `stpmgrd` in `docker-stp:latest`
- Mode configured: PVST, VLAN 100
- Host nodes: none in the discovered GNS3 topology
- Permanent topology changes: none
- Cleanup: completed; Ethernet0 and Ethernet4 are down on every switch

## Discovered topology

```text
                       SW1 (_2-1)
                 Ethernet0   Ethernet4
                    /           \
                   /             \
       Ethernet0 /                 \ Ethernet4
          SW3 (_2-3) ----------- SW2 (_2-2)
                 Ethernet4   Ethernet0
```

The saved GNS3 project contains three QEMU SONiC nodes and exactly three
switch-to-switch links. It contains no independent host node.

| Switch | Console | VLAN 100 SVI | PVST priority |
|---|---:|---:|---:|
| SONiCmy-switchdev-190926_2-1 | 5006 | 192.0.2.11/24 | 4096 |
| SONiCmy-switchdev-190926_2-2 | 5000 | 192.0.2.12/24 | 8192 |
| SONiCmy-switchdev-190926_2-3 | 5002 | 192.0.2.13/24 | 12288 |

## Test results

### TEST: STP operational state

**Purpose:** Prove that STP is running and exchanging control traffic.

**Precondition:** VLAN 100 and PVST configuration exist on all three switches.

**Action:** Verified processes and sockets; queried `stpctl`, STATE_DB, and
APP_DB; enabled only the loop-free SW1–SW2 and SW1–SW3 links; captured STP and
PVST destination MACs for eight seconds on active endpoints.

**Observation:** `stpd` and `stpmgrd` processes and IPC sockets exist.
`stpctl all` timed out on SW1 and returned empty output on SW2/SW3. No STP
keys appeared in STATE_DB or APP_DB. Every BPDU capture recorded zero packets.

**Expected behavior:** Active STP ports transmit or receive BPDUs and expose a
root/role/state through a supported runtime interface.

**Actual behavior:** No operational protocol evidence was observed.

**Measurements:** 0 BPDUs on each sampled active endpoint during 8 seconds.

**Result: FAIL — ENVIRONMENT PROBLEM**

**Diagnostics:** See `live-evidence.json` and the full pre-test evidence.

### TEST: Root bridge election

**Purpose:** Verify that all switches agree on one root bridge.

**Precondition:** Operational STP state and BPDUs.

**Action:** Attempted `stpctl all` and database telemetry collection.

**Observation:** No bridge ID, root ID, root port, role, or path cost was
available.

**Expected behavior:** All switches report one common root.

**Actual behavior:** Root election could not be observed.

**Result: NOT EXECUTED — required STP operational precondition failed**

### TEST: Loop prevention

**Purpose:** Prove that the physical triangle becomes a loop-free forwarding tree.

**Precondition:** Operational BPDUs and observable port roles/states.

**Action:** Kept the redundant SW2 Ethernet0–SW3 Ethernet4 link down. The link
was not enabled because the operational precondition failed.

**Observation:** The loop-free two-link baseline passed traffic, but this does
not prove STP blocking.

**Expected behavior:** When the third link is enabled, one redundant endpoint
enters blocking/discarding and VLAN 100 has no forwarding cycle.

**Actual behavior:** Triangle test was withheld to prevent an uncontrolled loop.

**Result: NOT EXECUTED — safety gate**

### TEST: End-to-end traffic

**Purpose:** Verify legitimate VLAN 100 traffic across the loop-free topology.

**Precondition:** SW1–SW2 and SW1–SW3 links up; redundant link down.

**Action:** Sent five ICMP packets from each switch SVI to every VLAN 100 SVI.

**Observation:** All inter-switch destinations returned 5/5 packets.

**Expected behavior:** Connected SVIs remain reachable.

**Actual behavior:** 0% loss for all six inter-switch source/destination tests.

**Measurements:** Inter-switch average RTTs ranged from 0.911 ms to 5.221 ms;
the 5.221 ms sample included a 19.2 ms first-packet maximum.

**Result: PASS (switch-SVI traffic)**

No independent host exists, so host-to-host Layer-2 traffic is **SKIPPED**.

### TEST: Link failure convergence

**Purpose:** Measure STP reconvergence and traffic interruption.

**Precondition:** A verified stable STP triangle with one blocked/discarding path.

**Action:** None.

**Result: SKIPPED — unsafe without operational STP**

No convergence time or traffic recovery time is reported.

### TEST: Link recovery

**Purpose:** Verify restoration after the failed link returns.

**Precondition:** Successful link-failure test.

**Action:** None.

**Result: SKIPPED — link-failure test was not run**

### TEST: Root bridge failure

**Purpose:** Verify election and traffic recovery after loss of the root.

**Precondition:** Verified root election, loop prevention, and baseline traffic.

**Action:** None.

**Result: SKIPPED — unsafe and unsupported by the failed prerequisites**

## Other environment findings

All three switches still report the unrelated SWSS
`supervisor-proc-exit-listener` failure and failed
`system-health.service`/`watchdog-control.service`. These failures remain
separate from the direct STP failure.

The first invocation used stale node names from the previous GNS3 node set and
failed discovery. The corrected invocation used the node names currently stored
in the GNS3 project. This was an invocation issue and was corrected before the
network tests.

## Cleanup

The test temporarily enabled only a loop-free tree. At
`2026-09-19T19:17:45Z`, Ethernet0 and Ethernet4 were shut down on all three
switches, restoring their pre-test administrative state. The temporary
`/var/log/stp_dmp.log` file was removed from every STP container.

## Result summary

| Classification | Tests |
|---|---|
| PASS | Switch-SVI end-to-end traffic |
| FAIL | STP operational state |
| NOT EXECUTED | Root election, loop prevention |
| SKIPPED | Host traffic, link failure, link recovery, root failure |
| ENVIRONMENT PROBLEM | Processes exist, but no BPDUs or observable STP state |
| TEST-AGENT ISSUE | Initial stale node-name invocation; corrected and rerun |

Measured STP convergence: **not measured**.

Traffic recovery during failure: **not measured**.

Packet loss on the safe loop-free baseline: **0%**.
