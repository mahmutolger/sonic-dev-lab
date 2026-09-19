# Switchdev Disable Plan — syncd, orchagent & ASIC_DB

## Overview

The switchdev bypass removes an entire vertical slice of the SONiC dataplane
programming path:

```
CONFIG_DB → *mgrd → APP_DB → orchagent → ASIC_DB → syncd → SAI (hardware)
                                    ↖──── notifications ────┘
```

`APP_DB` is already drained (`SWITCHDEV_FLAG`, 0 keys). This doc inventories
**every `*syncd` daemon** and **every `orchagent` orch class** — what each
consumes and produces — and concludes which are redundant once the remaining
ends (`orchagent`, `ASIC_DB`, `syncd`) are removed.

The target architecture collapses the old path to:

```
CONFIG_DB → *mgrd → kernel (tc / ip / bridge / netlink)
kernel → netlink → STATE_DB (via portsyncd & friends)
```

---

## 1. `*syncd` Daemon Inventory (job / consume / produce)

All daemons named `*syncd` in the repo, with their input, output, and fate.

| Daemon | Job | Consume (input) | Produce (output) | Verdict |
|---|---|---|---|---|
| **`portsyncd`** | Sync port create/delete | kernel netlink (`RTNLGRP_LINK`, `RTM_NEWLINK`/`DELLINK`) | `APP_DB` `PORT_TABLE` | **Keep** — repoint to also carry `IFLA_OPERSTATE` |
| **`neighsyncd`** | Sync ARP/ND neighbors | kernel netlink (`RTNLGRP_NEIGH`, `RTM_NEWNEIGH`/`DELNEIGH`) | `APP_DB` `NEIGH_TABLE` | **Keep** — kernel is source of truth |
| **`fdbsyncd`** | Sync MAC/FDB entries | kernel netlink (`RTNLGRP_NEIGH`/`NEXTHOP`) | `APP_DB` `FDB_TABLE` | **Keep** — kernel is source of truth |
| **`fpmsyncd`** | Sync routes from zebra/FRR | FPM (gRPC) + netlink `RTM_NEWROUTE` | `APP_DB` `ROUTE_TABLE` | **Keep** (if FRR routes needed) |
| **`natsyncd`** | Sync NAT state | kernel netfilter `conntrack` | `APP_DB` NAT tables | **Keep** (if NAT in switchdev) |
| **`teamsyncd`** | Sync LAG members | `teamd` + netlink | `APP_DB` `LAG_TABLE` | **Keep** |
| **`gearsyncd`** | Gearbox PHY sync | gearbox PHY driver | `APP_DB` `GEARBOX_TABLE` | **Drop** — no gearbox in VS/switchdev |
| **`countersyncd`** | Apply flex-counter config | `CONFIG_DB` `FLEX_COUNTER_TABLE` | `FLEX_COUNTER_DB` | **Disable** — its only consumer (`syncd`) is gone |
| **`mclagsyncd`** | MCLAG peer sync | `STATE_DB`/`ASIC_DB` (peer) | `APP_DB`/`STATE_DB` | **Disable** — ASIC MCLAG, no kernel analog |
| **`syncd`** | SAI programming + counters + notifications | `ASIC_DB` (SAI ops) | SAI/hardware, `COUNTERS_DB`, notifications | **Disable** |
| **`dbsyncd`** | Multi-ASIC DB replication | source Redis DB | per-ASIC Redis DB | **N/A** — multi-ASIC only |

### Key observations

- **`syncd` is the only daemon that consumes `ASIC_DB`** (as the SAI server,
  `sairedis/syncd/Syncd.cpp:161`). Remove it and `ASIC_DB` has no consumer.
- **The kernel-sync daemons (`portsyncd`/`neighsyncd`/`fdbsyncd`) read netlink,
  not `syncd`** — they survive independently. Their `APP_DB` writes become inert
  once `APP_DB` is drained, but their *read* direction (kernel → SONiC state)
  is exactly what switchdev needs; they should be repointed to write `STATE_DB`
  instead.
- **`fpmsyncd`/`natsyncd`/`teamsyncd`** are feature-specific kernel readers; keep
  only if their features (FRR routing, NAT, LAG) are in scope for switchdev.

---

## 2. `orchagent` Inventory (orch classes: job / consume / produce)

All orch classes instantiated in `orchagent/orchdaemon.cpp` (~55), grouped by
their primary input. "Produce" is always `SAI → ASIC_DB` unless noted.

### 2.1 Pure `APP_DB` consumers — **dead** (input drained)

| Orch class | Job | Consume | Produce |
|---|---|---|---|
| `PortsOrch` | port config | `APP_DB` + `STATE_DB` | SAI, `STATE_DB` |
| `IntfsOrch` | router interfaces | `APP_DB` | SAI |
| `NeighOrch` | neighbors | `APP_DB` | SAI |
| `FdbOrch` | FDB | `APP_DB` + `STATE_DB` | SAI |
| `RouteOrch` | routes | `APP_DB` | SAI |
| `VrfOrch` | VRFs | `APP_DB` | SAI |
| `VNetOrch` / `VNetRouteOrch` | VNET | `APP_DB` | SAI |
| `StpOrch` | STP state | `APP_DB` + `STATE_DB` | SAI |
| `CoppOrch` | CoPP | `APP_DB` | SAI |
| `BufferOrch` | buffer config | `APP_DB` + `CONFIG_DB` | SAI |
| `NatOrch` | NAT | `APP_DB` | SAI |
| `SflowOrch` | sFlow | `APP_DB` | SAI |
| `MacsecOrch` | MACsec | `APP_DB` | SAI |
| `MuxCableOrch` | MUX cable | `APP_DB` | SAI |
| `NhgOrch` / `CbfNhgOrch` / `NhgMapOrch` / `L2NhgOrch` | nexthop groups | `APP_DB` | SAI |
| `TunnelDecapOrch` | tunnel decap | `APP_DB` + `STATE_DB` + `CONFIG_DB` | SAI |
| `VxlanTunnelOrch` / `VxlanTunnelMapOrch` / `VxlanVrfMapOrch` / `EvpnNvoOrch` / `EvpnRemoteVnip2pOrch` | VXLAN | `APP_DB` (+ `STATE_DB`) | SAI |
| `IsolationGroupOrch` / `SplitHorizonOrch` | EVPN isolation | `APP_DB` | SAI |
| `P4Orch` | P4 runtime | `APP_DB` | SAI |
| `FabricPortsOrch` | fabric ports | `APP_DB` | SAI |

### 2.2 Direct `CONFIG_DB` consumers — **migrate to mgrd or drop**

| Orch class | Job | Consume | Fate |
|---|---|---|---|
| `AclOrch` | ACL | `CONFIG_DB` + `APP_DB` | ✅ **→ `aclmgrd` (done)** |
| `MirrorOrch` | mirror | `CONFIG_DB` | → mirror mgrd (tc mirror) |
| `QosOrch` | QoS maps | `CONFIG_DB` | → tc qdisc mgrd |
| `PolicerOrch` | policer/storm-control | `CONFIG_DB` | → tc filter mgrd |
| `MuxOrch` | MUX (dual-ToR) | `CONFIG_DB` | → drop or netlink mgrd |
| `PbhOrch` | policy-based hashing | `CONFIG_DB` | → drop (ASIC-only) |
| `MlagOrch` | MCLAG | `CONFIG_DB` | → drop (ASIC-only) |
| `CrmOrch` | resource mgmt | `CONFIG_DB` | → drop (ASIC resources) |
| `DTelOrch` | dataplane telemetry | `CONFIG_DB` | → drop |
| `WatermarkOrch` | buffer watermarks | `CONFIG_DB` | → drop (ASIC-only) |
| `DebugCounterOrch` | drop counters | `CONFIG_DB` | → drop or tc drop mgrd |
| `FlexCounterOrch` | flex-counter config | `CONFIG_DB` | → **disable** (no syncd) |
| `HFTOrch` | system telemetry | `CONFIG_DB` | → drop |
| `TwampOrch` | TWAMP | `CONFIG_DB` + `STATE_DB` | → drop |
| `NvgreTunnelOrch` / `NvgreTunnelMapOrch` | NVGRE | `CONFIG_DB` | → drop |
| `Srv6Orch` | SRv6 | `CONFIG_DB` + `APP_DB` | → drop or kernel seg6 mgrd |
| `FlowCounterRouteOrch` | flow counter | `CONFIG_DB` | → drop |
| `BgpGlobalStateOrch` | BGP global state | `CONFIG_DB` | → drop |
| `MacMoveGuard` | MAC move guard | `CONFIG_DB` | → bridge learning mgrd |
| `SwitchOrch` (partial) | switch attrs | `APP_DB` + `CONFIG_DB` + `STATE_DB` | → drop |

### 2.3 Hybrid (`CONFIG_DB` + `APP_DB`)

`ChassisOrch`, `FgNhgOrch`, `EvpnMhOrch`, `VNetCfgRouteOrch`, `DashEniFwdOrch` —
all dead or drop (VOQ/chassis/DASH features not in switchdev VS).

### 2.4 `ASIC_DB` notification consumers — **dead** (no syncd to emit)

These orch classes open `DBConnector("ASIC_DB")` as `m_notificationsDb` to
receive SAI notifications — gone once `syncd` is removed:

`PortsOrch` (`portsorch.cpp:1106`), `FdbOrch` (`fdborch.cpp:79`), `MacsecOrch`
(`macsecorch.cpp:689`), `BfdOrch` (`bfdorch.cpp:66`), `IcmpOrch`
(`icmporch.cpp:55`), `TwampOrch` (`twamporch.cpp:149`), `CoppOrch`
(`copporch.cpp:194`), `Srv6Orch` (`srv6orch.cpp:130`), `VxlanOrch`
(`vxlanorch.cpp:1310`), `IntfsOrch` (`intfsorch.cpp:69`),
`FlowCounterRouteOrch` (`flex_counter/flowcounterrouteorch.cpp:30`).

The only one worth salvaging is the **port link-state notification**
(`on_port_state_change`, `notifications.cpp:35`, registered `main.cpp:676`) —
to be replaced by netlink `IFLA_OPERSTATE` (extend `portsyncd`).

### 2.5 `STATE_DB` / `COUNTERS_DB` writers — **migrate**

- `STATE_DB` status (port/vlan/intf `oper_status`, ACL status) → migrate to
  `portsyncd` / `vlanmgrd` / `intfmgrd` / `aclmgrd`.
- `COUNTERS_DB` `*_NAME_MAP` + `ACL_COUNTER_RULE_MAP` + flex-counter config →
  replaced by the kernel-stats producer (see [[counter_db]] §12).

---

## 3. `ASIC_DB` — an orphaned private channel

| Direction | Producer | Consumer |
|---|---|---|
| SAI ops (down) | `orchagent` (libsairedis client) | `syncd` (libsairedis server) |
| Notifications (up) | `syncd` | `orchagent` + `mclagsyncd` |

No other subscriber exists anywhere in `src/` (verified by grep — only
`orchagent`, `syncd`, `mclagsyncd`, and test fixtures reference it).
Remove both ends and `ASIC_DB` (Redis DB 1) is orphaned — safe to deprecate.

---

## 4. Redundancy Summary (five categories)

| Category | What it is | Fate |
|---|---|---|
| **A — `APP_DB` consumers** | ~30 orch classes (§2.1) | dead (input drained) |
| **B — direct `CONFIG_DB` consumers** | ~20 orch classes (§2.2) | migrate to mgrd or drop |
| **C — SAI producers** | every orch class + `main.cpp` SAI init | dead (syncd removed) |
| **D — SAI notification consumers** | §2.4 | dead (no syncd); salvage link-state |
| **E — `STATE_DB`/`COUNTERS_DB` writers** | §2.5 | migrate to mgrds / kernel producer |

---

## 5. Keep / Disable Lists

### Disable (redundant)

| Component | Reason |
|---|---|
| **`orchagent`** (whole daemon) | every function dead or migrating |
| **`syncd`** (whole `docker-syncd-*` container) | SAI gone |
| **`countersyncd`** | flex-counter config has no consumer |
| **`mclagsyncd`** | ASIC MCLAG, no kernel analog |
| **`gearsyncd`** | no gearbox in VS/switchdev |
| **`ASIC_DB`** (Redis DB 1) | orphaned private channel |
| **`FLEX_COUNTER_DB`** (Redis DB 5) | only syncd consumed it |

### Keep

| Component | Role in switchdev |
|---|---|
| `portsyncd` | kernel port state → `STATE_DB` (repoint) |
| `neighsyncd` | kernel neighbor → `STATE_DB` (repoint) |
| `fdbsyncd` | kernel FDB → `STATE_DB` (repoint) |
| `fpmsyncd` / `natsyncd` / `teamsyncd` | if FRR/NAT/LAG in scope |
| all `*mgrd` daemons | `CONFIG_DB` → kernel (repoint) |
| `CONFIG_DB` / `STATE_DB` / `COUNTERS_DB` | remaining data stores (COUNTERS_DB via kernel producer) |

---

## 6. Prerequisites Before Disabling

> **⚠️ CRITICAL — `return 0` alone causes a crashloop on every non-VS device.**
>
> The compile-time guard (`#ifdef SWITCHDEV_FLAG return 0` in `orchagent/main.cpp`
> and `syncd/main.cpp`) makes the daemon exit immediately, but that is **not
> sufficient by itself**:
>
> - **sonic-vs** (single-container) has no `supervisor-proc-exit-listener-rs`, so
>   `main()` runs 1–2× (once from `start.sh`, once from the `dependent-startup`
>   listener) and the process just sits in `EXITED` — noisy but not an infinite loop.
> - **Real hardware** (multi-container swss) *does* run
>   `supervisor-proc-exit-listener-rs --container-name swss`
>   (`dockers/docker-orchagent/supervisord.conf.j2:16`) and `orchagent` is listed
>   in `critical_processes.j2`. A `return 0` is an **unexpected exit of a critical
>   process** → the listener restarts the container → `start.sh` re-runs
>   `supervisorctl start orchagent` → `main()` runs again → exits → restart →
>   **infinite crashloop**.
>
> **So `return 0` must be paired with:** (1) a `start.sh` launch gate (don't
> `supervisorctl start` the disabled daemons), and (2) removing
> `orchagent`/`syncd` from `critical_processes`. Without both, every non-VS
> device crashloops — this is exactly the "persistent for every device" concern.

1. **`#ifdef SWITCHDEV_FLAG return 0`** in `orchagent/main.cpp` + `syncd/main.cpp`
   (done) — plus the two launch-side companions above (start.sh gate +
   `critical_processes` removal).
2. **Add netlink `IFLA_OPERSTATE` path** — extend `portsyncd` to update
   `m_oper_status`/`STATE_DB`, replacing `on_port_state_change`.
3. **Repoint `portsyncd`/`neighsyncd`/`fdbsyncd`** from `APP_DB` to `STATE_DB`
   (so `show interface status` / `show mac` / `show neigh` keep working).
4. **Migrate remaining `CONFIG_DB`-direct features** to mgrds (mirror, QoS,
   policer) or drop them (PFC/PBH/watermark).
5. **Accept empty `COUNTERS_DB`** until the kernel-stats producer exists.

---

## 7. Key Source Files

| File | Role |
|---|---|
| `sonic-swss/orchagent/orchdaemon.cpp` (lines 200–980) | all orch class instantiation + DB wiring |
| `sonic-swss/orchagent/main.cpp:672,858,196` | SAI init / create_switch / notify_syncd |
| `sonic-swss/orchagent/notifications.cpp:35` | `on_port_state_change` handler |
| `sonic-swss/{portsyncd,neighsyncd,fdbsyncd,fpmsyncd,natsyncd,teamsyncd,gearsyncd}/` | kernel-sync daemons |
| `sonic-sairedis/syncd/Syncd.cpp:161` | syncd consumes `ASIC_DB` |
| `sonic-sairedis/syncd/FlexCounter.h:82` | syncd produces `COUNTERS_DB` |
| `sonic-swss/crates/countersyncd/` | flex-counter config daemon |

---

## 8. Related Documents / Memories

- [[counter_db]] — COUNTERS_DB reference + kernel-producer feasibility.
- [[app_db]] — APP_DB reference (the drained input side).
- [[switchdev_bypass]] — the bypass architecture this plan feeds into.
- [[orchagent]] — orchagent deep dive.
- [[state-db-reference]] — STATE_DB reference (the surviving status store).
