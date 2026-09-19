# STP Switchdev Root-Cause Analysis and Implementation Plan

Date: 2026-09-19

## Executive finding

The STP failure occurs before the Linux bridge or switchdev driver receives an STP state transition. `stpmgrd` reads the configuration, but `StpMgr::sendMsgStpd()` leaves the IPC envelope's `proto_mode` field at its zero value, `L2_NONE`. `stpd` dispatches bridge, VLAN, port, and VLAN-member messages only when that envelope field is `L2_PVSTP` or `L2_MSTP`, so it silently ignores the configuration. This directly explains the empty `stpctl` output and the absence of BPDUs.

There is also an independent, confirmed ABI defect: the C++ sender and C receiver use different packing for the same IPC payload structures. After `proto_mode` is fixed, fields such as maximum instance count, root-guard timeout, base MAC address, VLAN ID, and port attributes can still be decoded at the wrong byte offsets.

The current data-plane enforcement and state-reporting paths also require Switchdev-specific correction. STP currently blocks a PVST VLAN by deleting its configured bridge VLAN membership, and reports topology changes and FDB flush requests through APP_DB. Linux 6.12 already provides per-port, per-VLAN STP state through `BRIDGE_VLANDB_ENTRY_STATE`; that kernel interface should be used directly, with direct kernel FDB operations and operational state published to STATE_DB.

No APP_DB, orchagent, syncd, or SAI component is needed for the proposed design.

## Evidence reviewed

The latest complete run is `reports/stp-network-test-2026-09-19` in `sonic-dev-lab`:

- `test-results.json` records an overall failure at `2026-09-19T19:17:45Z`.
- All three nodes ran image `feature_switchdev.0-dirty-20260919.193818` with kernel `6.12.41+deb13-sonic-amd64`.
- `stpd` and `stpmgrd` were running on all three nodes.
- CONFIG_DB contained `STP|GLOBAL`, `STP_VLAN|Vlan100`, and port configuration for Ethernet0 and Ethernet4.
- Four active link endpoints were captured for eight seconds each. Every capture received zero PVST or IEEE STP BPDUs.
- `stpctl all` returned successfully but produced no state on two nodes; the first node also showed a timeout during the wider run.
- STATE_DB contained no STP operational entries. Empty APP_DB is expected in this architecture and is not itself the STP activation failure.
- Switch SVI traffic over the safe, non-redundant topology passed with 0% loss. This confirms the Linux bridge, VLAN 100 membership, links, and basic forwarding were usable.
- The redundant triangle was intentionally not closed because no blocking port could be verified. Root election, loop prevention, and convergence therefore were not executed.
- Cleanup restored Ethernet0 and Ethernet4 down on every node.

The failed system-health and watchdog services and the supervisor process-exit-listener warning are real environment findings, but the evidence does not connect them to STP: both STP processes remained running. They should be tracked separately.

## Actual architecture and control/data flow

The implementation currently follows this path:

```text
STP test/configuration
  -> CONFIG_DB STP, STP_VLAN, STP_PORT and VLAN_MEMBER records
  -> stpmgrd Config DB consumers
  -> Unix datagram IPC (/var/run/stpd.sock)
  -> stpd PVST/MST state machines
  -> PF_PACKET sockets send/receive BPDUs
  -> shell "bridge vlan add/del" commands for forwarding control
  -> Linux VLAN-filtering bridge
  -> switchdev driver/offloaded forwarding
```

Interface discovery and asynchronous link state enter `stpd` separately:

```text
kernel RTM_GETLINK dump and RTM_NEWLINK events
  -> stpd netlink interface database
  -> STP port operational state and state-machine events
```

The current operational-output path is unsuitable for Switchdev mode:

```text
stpd state/topology-change callbacks
  -> stpsync ProducerStateTable objects connected to APP_DB
  -> writes suppressed by the global SWITCHDEV_FLAG APP_DB guard
```

The target architecture should be:

```text
CONFIG_DB
  -> stpmgrd
  -> versioned, validated IPC with acknowledgements
  -> stpd
  -> rtnetlink per-VLAN bridge state and FDB operations
  -> Linux bridge
  -> switchdev driver

kernel link events
  -> stpd netlink state
  -> recomputation/reconciliation

stpd operational state
  -> STATE_DB (diagnostic and status data only)
```

STATE_DB is observability and readiness state; it is not in the forwarding decision path.

## Problem 1: STP configuration is silently discarded

**Problem:** The configured PVST process never becomes operational.

**Test evidence:** All required CONFIG_DB records exist, both daemons run, `stpctl all` has no protocol state, and no BPDUs appear on any sampled active endpoint.

**Observed behavior:** The Linux bridge continues ordinary forwarding on the safe tree. No root bridge, roles, or blocking state is established.

**Expected behavior:** `STP|GLOBAL` should enable PVST, VLAN 100 should instantiate a spanning tree, active member ports should transmit BPDUs, and the nodes should elect the configured lowest-priority bridge as root.

**Root cause — confirmed:** `StpMgr::sendMsgStpd()` allocates the IPC envelope with `calloc()`, sets only `msg_type` and `msg_len`, and never assigns `tx_msg->proto_mode`. Its value remains `L2_NONE`. In `stpmgr_process_ipc_msg()`, every relevant case is guarded by `msg->proto_mode == L2_PVSTP` or `L2_MSTP`. The messages arrive but their handlers are not called. The `STP_STPCTL_MSG` case still acknowledges requests, but produces a dump only when the protocol has been enabled; this explains a successful, empty `stpctl` response.

**Relevant source files/functions:**

- `src/sonic-swss/cfgmgr/stpmgr.cpp`: `doStpGlobalTask()`, `sendMsgStpd()`
- `src/sonic-swss/cfgmgr/stpmgr.h`: `STP_IPC_MSG`
- `src/sonic-stp/stp/stp_mgr.c`: `stpmgr_process_ipc_msg()`
- `src/sonic-stp/stpctl/stpctl.c`: request and response handling

**Actual control/data flow:** CONFIG_DB -> `doStpGlobalTask()` sets the manager-local `l2ProtoEnabled` -> IPC envelope remains `L2_NONE` -> `stpd` skips `stpmgr_process_bridge_config_msg()` -> protocol remains disabled -> no VLAN instance or BPDU transmit timer.

**Component that should be changed:** `stpmgrd` IPC sender and `stpd` IPC receiver validation.

**Proposed solution:** Make protocol mode an explicit argument or property of every protocol-specific IPC message, populate it before `sendto()`, and reject invalid mode/type combinations with a negative acknowledgement and an error log. Add a positive acknowledgement only after the receiver applies each configuration message. Do not erase the corresponding `m_toSync` item until delivery/application succeeds; retry after `stpd` restart or socket errors.

## Problem 2: IPC payload layouts differ between sender and receiver

**Problem:** `stpmgrd` and `stpd` do not agree on the wire representation of configuration messages.

**Test evidence:** The current deployed sources define the same named structures differently. This defect is masked by Problem 1 because `stpd` does not currently dispatch the messages.

**Observed behavior:** No decoded field corruption can be isolated from this run because protocol dispatch never starts.

**Expected behavior:** Both processes must decode every payload with identical offsets, sizes, integer widths, and byte order.

**Root cause — confirmed in source; runtime effect after Problem 1 is a strong prediction:** `src/sonic-swss/cfgmgr/stpmgr.h` uses naturally laid-out structures with `ALIGNED(4)`, while `src/sonic-stp/include/stp_ipc.h` marks several receiver structures `packed`. For example, the sender's `STP_INIT_READY_MSG.max_stp_instances` begins at offset 2 and the object is four bytes; the receiver reads the packed field at offset 1 from a three-byte object. The bridge payload similarly places `rootguard_timeout` at offset 4 in the sender and offset 2 in the receiver. Variable-length VLAN and port structures have the same class of mismatch.

**Relevant source files/functions:**

- `src/sonic-swss/cfgmgr/stpmgr.h`: all IPC declarations
- `src/sonic-stp/include/stp_ipc.h`: receiver-side declarations
- `StpMgr::sendMsgStpd()` and `stpmgr_process_ipc_msg()`

**Actual control/data flow:** A C++ in-memory object is copied byte-for-byte to a Unix datagram and cast directly to a differently laid-out C structure.

**Component that should be changed:** The shared contract between `sonic-swss` and `sonic-stp`.

**Proposed solution:** Define one exported wire-format header owned by `sonic-stp` and consume it from both builds. Use fixed-width types, an explicit protocol version, payload length, sequence number, message type, protocol mode, and explicit reserved bytes. Add compile-time `static_assert` checks for sizes and offsets in both C and C++. Prefer explicit encode/decode helpers over casting arbitrary datagram memory. The receiver must validate datagram length, enum ranges, NUL termination, VLAN range, port count, and version before accessing a payload.

## Problem 3: Startup and restart have no reliable readiness handshake

**Problem:** Switchdev mode skips the old APP_DB `PortInitDone` wait, sends `STP_INIT_READY` once, and assumes `stpd` has received and applied it.

**Test evidence:** `stpmgrd` was restarted on at least one node during investigation, while configuration remained in CONFIG_DB. The run offers no applied-generation or IPC acknowledgement evidence. The first node's `stpctl` timeout differs from the empty successful replies on the other two nodes.

**Observed behavior:** Process health can look good while protocol state is absent, and a lost initialization/configuration datagram is not repaired.

**Expected behavior:** Either daemon may start or restart first. Once kernel ports and CONFIG_DB state are available, both must converge to the same applied generation without APP_DB readiness keys.

**Root cause — confirmed design gap; contribution to this particular run is unconfirmed:** Unix datagram delivery has no application acknowledgement, `sendMsgStpd()` success means only that the local send completed, and manager queue entries are erased immediately. `isPortInitDone()` returns true unconditionally in Switchdev builds. `stpd` discovers interfaces only after the one-shot init message, then receives asynchronous netlink changes.

**Relevant source files/functions:**

- `src/sonic-swss/cfgmgr/stpmgrd.cpp`: initialization order
- `src/sonic-swss/cfgmgr/stpmgr.cpp`: `sendMsgStpd()`, `isPortInitDone()`
- `src/sonic-stp/stp/stp_intf.c`: `stp_intf_event_mgr_init()`
- `src/sonic-stp/stp/stp_netlink.c`: initial link dump and link-event processing

**Actual control/data flow:** manager startup -> unconditional readiness -> one datagram -> `stpd` link dump -> later netlink events. There is no replay request or applied-state acknowledgement.

**Component that should be changed:** `stpmgrd`/`stpd` IPC lifecycle and readiness state.

**Proposed solution:** Add a HELLO/READY exchange carrying protocol version, daemon epoch, discovered-port status, and configuration generation. After READY, replay the full desired STP configuration in deterministic order: global, physical/LAG ports, VLAN instances, VLAN membership, and per-VLAN port overrides. Acknowledge each sequence or complete generation. On `stpd` restart, netlink resync, port appearance, bridge re-enslavement, or link change, reconcile desired state with current kernel state. Publish the daemon epoch and applied generation to STATE_DB.

## Problem 4: PVST forwarding state mutates VLAN configuration instead of bridge STP state

**Problem:** A non-forwarding STP transition runs `bridge vlan del`; forwarding runs `bridge vlan add`.

**Test evidence:** This code path was not reached because STP never activated. The source defect is nevertheless confirmed and would affect the redundant-topology test after activation is fixed.

**Observed behavior:** Not exercised in the latest run. The safe topology retained VLAN 100 on all configured ports.

**Expected behavior:** A port can remain a configured member of VLAN 100 while its VLAN-specific forwarding state changes among disabled, listening, learning, forwarding, and blocking. Configuration ownership and dynamic protocol state must remain separate.

**Root cause — confirmed in source:** `stputil_set_kernel_bridge_port_state()` and its MST equivalent treat membership deletion as the blocking mechanism. They update the cached `kernel_state` before executing the command and regard only `system() == -1` as failure; a command that exits nonzero is incorrectly accepted. This can desynchronize internal and kernel state and can race `vlanmgrd` reconciliation. The comment claiming that a VLAN-aware bridge lacks VLAN/port STP state is outdated for the deployed kernel.

**Relevant source files/functions:**

- `src/sonic-stp/stp/stp_util.c`: `stputil_set_kernel_bridge_port_state()`, `stputil_set_port_state()`
- `src/sonic-stp/mstp/mstp_util.c`: the corresponding MST functions
- Linux UAPI `/usr/include/linux/if_bridge.h`: `BRIDGE_VLANDB_ENTRY_STATE`
- iproute2 `bridge-vlan(8)`: `bridge vlan set dev DEV vid VID state STP_STATE`

**Actual control/data flow:** STP state-machine transition -> shell command deletes/adds bridge VLAN membership -> Linux bridge -> switchdev VLAN-object changes. No actual per-VLAN STP state is programmed.

**Component that should be changed:** `sonic-stp` kernel adapter.

**Proposed solution:** Add a small rtnetlink bridge adapter and set `BRIDGE_VLANDB_ENTRY_STATE` for `(ifindex, VID)`. Map STP states to the kernel's `BR_STATE_DISABLED`, `LISTENING`, `LEARNING`, `FORWARDING`, and `BLOCKING` values. Preserve the VLAN membership and its PVID/untagged flags. Update the cached applied state only after a successful netlink acknowledgement, and resync it from a kernel dump after errors or link/bridge changes. This existing Linux bridge API supplies the per-VLAN semantics PVST needs and allows the bridge/switchdev path to propagate the result to hardware-capable drivers.

Before enabling this on physical switchdev hardware, verify that the target driver offloads VLAN database state changes. Even without offload, the Linux bridge provides software enforcement in SONiC-VS; missing hardware offload must be exposed as an error or unsupported capability rather than silently accepted.

## Problem 5: Topology-change FDB actions disappear into APP_DB

**Problem:** PVST fast-aging and MST per-instance/port flush requests have no effect in this architecture.

**Test evidence:** Convergence and recovery were skipped, so stale-FDB behavior was not measured. Source tracing confirms that the only current action is a `ProducerStateTable` update connected to APP_DB, and Switchdev builds suppress those writes.

**Observed behavior:** Not exercised in the latest run.

**Expected behavior:** A topology change must remove or age affected dynamic FDB entries so traffic moves promptly to the new forwarding path.

**Root cause — confirmed in source; runtime impact not measured:** `stputil_set_vlan_topo_change()` calls `stpsync_update_fastage_state()`, and MST calls `stpsync_flush_instance_port()`. Both write APP_DB tables intended for downstream orchestration. There is no downstream consumer in the Switchdev architecture, and the global APP_DB guard returns without performing the operation.

**Relevant source files/functions:**

- `src/sonic-stp/stp/stp_util.c`: `stputil_set_vlan_topo_change()`
- `src/sonic-stp/mstp/mstp_util.c`: `mstputil_flush()`
- `src/sonic-stp/stpsync/stp_sync.cpp`: `updateStpVlanFastage()`, `flushStpInstancePort()`
- `src/sonic-swss-common/common/producerstatetable.cpp`: Switchdev APP_DB suppression

**Actual control/data flow:** topology-change state machine -> APP_DB producer call -> suppressed return -> no Linux bridge FDB operation -> no switchdev driver notification.

**Component that should be changed:** The same `sonic-stp` rtnetlink kernel adapter.

**Proposed solution:** Perform targeted dynamic FDB deletion through rtnetlink for the affected VLAN and, where specified by MST, port. Preserve permanent/static/local entries. Let Linux bridge notifications drive switchdev offload removal. Treat kernel acknowledgement as part of STP transition success and expose failures in STATE_DB and logs. Validate whether the deployed bridge honors its native ageing controls for the exact PVST topology-change interval; use targeted flush where immediate reconvergence is required.

## Problem 6: Operational state and diagnostics are misleading

**Problem:** The test cannot distinguish disabled protocol, rejected configuration, failed kernel programming, or merely missing telemetry.

**Test evidence:** STATE_DB is empty. APP_DB is also empty as intended. `stpctl all` can return exit code zero and no output when the protocol is disabled. Earlier runs reported `invalid file` because the fixed dump file did not exist.

**Observed behavior:** Running processes appear healthy while STP is nonfunctional.

**Expected behavior:** Operators and tests should see protocol mode, applied generation, root and bridge IDs, port role/state per VLAN, last BPDU transmit/receive times and counters, kernel apply status, and the last error.

**Root cause — confirmed:** `stpsync` still constructs all runtime tables on APPL_DB; the Switchdev common-library guard intentionally drops those writes. `stpctl` uses a shared `/var/log/stp_dmp.log` file, acknowledges even when no protocol is active, and has race/staleness risks.

**Relevant source files/functions:**

- `src/sonic-stp/stpsync/stp_sync.cpp`: global APPL_DB connector and STP tables
- `src/sonic-swss-common/common/producerstatetable.cpp`: APP_DB suppression
- `src/sonic-stp/stpctl/stpctl.c` and `src/sonic-stp/stp/stp_debug.c`: fixed-file dump protocol

**Actual control/data flow:** internal STP state -> discarded APP_DB write; `stpctl` request -> optional file generation -> unconditional ACK -> client reads a global file.

**Component that should be changed:** `sonic-stp` state publisher and control socket.

**Proposed solution:** In Switchdev builds, connect operational tables directly to STATE_DB and use ordinary state tables with explicit ownership/cleanup. Define stable keys for global status, VLAN instance, VLAN-port state, counters, kernel apply status, and daemon generation. Return `stpctl` data or a structured error in the socket response itself; do not use a shared file. A disabled protocol must return a nonzero status and a clear reason.

## Problem 7: Service metadata still names a forbidden dependency

**Problem:** The STP systemd template orders the container after `syncd.service` even though syncd is absent from this architecture.

**Test evidence:** STP did start in this run, so the stale `After=` entry was not the direct failure.

**Observed behavior:** No current startup block was observed, but the unit does not accurately describe its dependencies.

**Expected behavior:** STP should start after the database, SWSS configuration services required for kernel objects, and the kernel/network prerequisites it actually consumes.

**Root cause — confirmed configuration residue; not causal in this run:** `files/build_templates/stp.service.j2` contains `After=swss.service syncd.service`.

**Relevant source files/functions:** `files/build_templates/stp.service.j2`.

**Actual control/data flow:** systemd ordering includes a component outside the Switchdev architecture.

**Component that should be changed:** SONiC build-image service template.

**Proposed solution:** Remove the syncd ordering reference. Express readiness through the STP HELLO/READY protocol and kernel/STATE_DB prerequisites instead of an unrelated service name.

## Implementation plan

No implementation is included in this document.

### 1. Repair and harden IPC

Modify:

- `src/sonic-stp/include/stp_ipc.h` or a new exported `include/stp_ipc_wire.h`
- `src/sonic-swss/cfgmgr/stpmgr.h`
- `src/sonic-swss/cfgmgr/stpmgr.cpp`
- `src/sonic-swss/cfgmgr/stpmgrd.cpp`
- `src/sonic-stp/stp/stp_mgr.c`

Create one versioned wire definition, encode/decode helpers, static layout assertions, validation, sequence numbers, and ACK/NACK responses. Set protocol mode explicitly. Retain desired configuration until `stpd` confirms the applied generation, and replay it after either daemon restarts.

### 2. Add a Linux bridge/switchdev kernel adapter

Modify or add:

- `src/sonic-stp/stp/stp_util.c`
- `src/sonic-stp/mstp/mstp_util.c`
- new shared rtnetlink adapter under `src/sonic-stp` for VLAN state and FDB operations

Replace shell commands and VLAN-membership deletion with acknowledged rtnetlink `BRIDGE_VLANDB_ENTRY_STATE` updates. Implement targeted dynamic FDB flush for topology changes. Keep desired state separate from last successfully applied kernel state, and reconcile after netlink link/bridge/VLAN events.

### 3. Complete asynchronous event handling

Modify:

- `src/sonic-stp/stp/stp_intf.c`
- `src/sonic-stp/stp/stp_netlink.c`
- manager/daemon IPC lifecycle files above

Handle initial dumps and later events idempotently. Reapply state when a configured interface appears, changes ifindex, joins the bridge, regains carrier, or regains VLAN membership. On disappearance, stop BPDU I/O, invalidate applied state, and retain desired configuration for later reconciliation. Avoid using sparse SONiC port suffixes as allocation sizes without bounds checks.

### 4. Publish operational state to STATE_DB and repair `stpctl`

Modify:

- `src/sonic-stp/stpsync/stp_sync.cpp` and `.h`
- schema constants in the appropriate shared header
- `src/sonic-stp/stpctl/stpctl.c`
- `src/sonic-stp/stp/stp_debug.c` and MST debug equivalent

In Switchdev builds, publish status directly to STATE_DB. Return control output over the socket with request correlation and explicit error status. Keep APP_DB absent.

### 5. Correct service ordering

Modify `files/build_templates/stp.service.j2` to remove `syncd.service` and retain only real dependencies.

## State flow after the fix

1. `stpd` creates its control socket, performs a netlink dump, subscribes to link/bridge/VLAN changes, and announces READY with its epoch and discovered-port status.
2. `stpmgrd` reads CONFIG_DB and sends a complete, ordered configuration generation with an explicit PVST or MST mode.
3. `stpd` validates and applies the generation, creates VLAN instances and BPDU sockets, then ACKs it.
4. STP state machines exchange BPDUs and calculate per-VLAN port roles and states.
5. The kernel adapter programs `(port, VLAN, STP state)` through rtnetlink. The Linux bridge enforces it and passes the change through switchdev to the driver.
6. Topology changes trigger targeted kernel dynamic-FDB operations, which propagate through the same bridge/switchdev path.
7. `stpd` writes operational state, counters, applied generation, and errors to STATE_DB. Tests use STATE_DB, `stpctl`, packet capture, and kernel bridge dumps as independent evidence.
8. Netlink changes or daemon restarts trigger reconciliation until desired STP state, kernel state, and reported state agree.

## Side effects and safeguards

- Per-VLAN bridge state requires kernel and iproute2 capability detection. The deployed 6.12 kernel exposes it, but startup should fail clearly on unsupported targets.
- Some switchdev drivers may implement VLAN membership offload but not VLAN STP-state offload. Add a capability/integration test for each target driver and never report a successful hardware apply solely from a local send.
- Changing from membership deletion to VLAN state preserves PVID/untagged configuration and removes races with `vlanmgrd`, but stale memberships created by older code may need one-time reconciliation.
- FDB flush must exclude static, permanent, and local entries. An over-broad flush can temporarily flood traffic.
- IPC versioning changes both packages and requires coordinated deployment. Reject mixed versions with a clear diagnostic.
- STATE_DB writes add Redis load. Publish on state change and rate-limit counters rather than writing every BPDU.
- Existing ebtables handling for PVST destination MAC should be tested for duplicate consumption and forwarding; do not change it until packet-path tests establish the required behavior.

## Required validation

### Unit and component tests

- Compile-time and runtime IPC size/offset tests in C and C++ for every message type.
- Encode/decode round trips, truncated datagrams, invalid mode/type combinations, excessive port counts, bad VLAN IDs, and mixed protocol versions.
- Verify `sendMsgStpd()` places PVST/MST in the envelope and retains unacknowledged work.
- Kernel-adapter tests for all five bridge STP states, netlink error ACKs, interface replacement, missing VLAN membership, and idempotent retries.
- FDB tests proving dynamic entries for the intended VLAN/port are removed while static/local entries remain.
- STATE_DB lifecycle tests and `stpctl` disabled/error/success responses.

### Three-switch GNS3 acceptance test

- Recreate the VLAN 100 triangle and verify BPDUs on every active inter-switch link.
- Verify the configured lowest bridge priority wins root election.
- Verify exactly one redundant path blocks for VLAN 100 before starting continuous traffic.
- Check `bridge -details -j vlan show` or an equivalent netlink dump for the expected per-VLAN states while confirming VLAN membership remains configured.
- Confirm STATE_DB and `stpctl` agree on root ID, port roles/states, and BPDU counters.
- Run host or namespace traffic through the topology; the existing switch-SVI ping is insufficient to prove transit loop prevention.
- Fail and restore a forwarding link, record state transitions and traffic loss/recovery, and verify targeted FDB cleanup.
- Stop and restart `stpd`, then `stpmgrd`, in both orders and verify automatic replay without rewriting CONFIG_DB.
- Create link-down/link-up and interface re-enslavement events while the protocol is running and verify reconciliation.

### Switchdev regression tests

- APP_DB remains at the architecture's allowed baseline and gains no STP keys.
- Existing VLAN create/delete, tagged/untagged/PVID behavior, bridge membership, link-state propagation, neighbor handling, and STATE_DB port/VLAN status still work.
- VLAN state changes do not remove configured membership or alter tagging flags.
- Linux software forwarding works in SONiC-VS, and supported physical switchdev hardware shows matching offloaded behavior.
- Dynamic FDB learn, age, move, flush, and relearn behavior remains correct outside STP topology changes.
- STP-disabled mode leaves ordinary Switchdev forwarding unchanged.
- PVST on multiple VLANs can place the same port in different states per VLAN.
- MST common and instance states continue to work through the same kernel adapter.

## Root-cause confidence summary

| Finding | Confidence | Causal for latest failure |
|---|---|---|
| IPC envelope `proto_mode` remains `L2_NONE` | Confirmed | Yes; primary cause |
| Sender/receiver payload packing differs | Confirmed | Masked by primary cause; will break or corrupt configuration after it is fixed |
| No ACK/replay/readiness protocol | Confirmed design gap | Possible contributor, not proven by collected logs |
| VLAN membership deletion used as STP blocking | Confirmed design defect | Not reached in latest run |
| FDB topology-change requests disappear into APP_DB | Confirmed architecture gap | Not exercised because convergence tests were skipped |
| Operational state still targets APP_DB | Confirmed | Explains missing telemetry, not missing BPDUs |
| `stpctl` can acknowledge an inactive protocol with empty output | Confirmed | Explains misleading diagnostics |
| `syncd.service` remains in ordering metadata | Confirmed residue | No evidence it caused this run |
| System-health/watchdog failures caused STP failure | Unsupported hypothesis | No; processes remained running |

