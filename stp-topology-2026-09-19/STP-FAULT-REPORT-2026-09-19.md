# SONiC Switchdev STP Test — Fault Report & Development Plan

**Date:** 2026-09-19
**Lab:** GNS3 project `my_switchdev_091926` (3 × SONiC-VS QEMU)
**Image under test:** `feature_switchdev.0-dirty-20260917.213514` (commit `2af129b13`, branch `feature/switchdev`)
**Overall result:** **STP TEST NOT RUN — blocked at the runtime-deployment gate.**
**Live access:** achieved (console credentials supplied); all three switches re-checked live on 2026-09-19 ~14:47 UTC — findings in §2/§3 are **live-confirmed**, not inferred.

---

## 1. Topology Summary

The topology is a three-switch triangle (redundant L2 loop) intended to exercise
Per-VLAN Spanning Tree (PVST) on VLAN 100.

```
            SW1 (root candidate, prio 4096)
           E0 /                    \ E4
             /                      \
 SW2 (8192) E4 ================ E0 SW3 (12288)
                redundant link
```

| Folder | GNS3 node (hostname) | Console | QEMU serial | VLAN100 SVI | STP priority |
|---|---|---|---|---|---|
| switch1 | SONiCmy-switchdev-190926-1 (`sonic`) | 127.0.0.1:**5000** | 127.0.0.1:5001 | 192.0.2.11/24 | 4096 |
| switch2 | SONiCmy-switchdev-190926-2 (`sonic`) | 127.0.0.1:**5002** | 127.0.0.1:5003 | 192.0.2.12/24 | 8192 |
| switch3 | SONiCmy-switchdev-190926-3 (`sonic`) | 127.0.0.1:**5004** | 127.0.0.1:5005 | 192.0.2.13/24 | 12288 |

**Inter-switch links (verified two-sided carrier + LLDP peer identity from the
same-day read-only run):**

| Link | Endpoint A | Endpoint B |
|---|---|---|
| L1 | SW1 Ethernet0 | SW2 Ethernet0 |
| L2 | SW1 Ethernet4 | SW3 Ethernet4 |
| L3 (redundant) | SW2 Ethernet4 | SW3 Ethernet0 |

**Intended STP design (from the review package, NOT applied):** PVST mode, all
three links carry VLAN 100 tagged, timers hello=2s / max-age=20s /
forward-delay=15s, path cost 20000 and port priority 128 on all six endpoints.
SW1 is the root bridge (prio 4096), SW2 (8192) and SW3 (12288) are non-roots.
The expected converged state blocks **SW3 Ethernet0** (alternate) and forwards
everywhere else.

**Live baseline (what is actually running today):** All six loop-facing ports are
admin/oper/carrier **up** but are **routed** L3 links carrying `/31` addresses
(`Ethernet0`=10.0.0.0/31, `Ethernet4`=10.0.0.2/31) and have **no bridge master**
(`Master=None`). No VLAN 100, no SVI, no bridge L2 domain exists. The triangle is
therefore currently **open** at the L2 level — there is no active forwarding loop,
but also no L2 domain to run STP over. The review package (`01-prepare.sh` +
`config.delta.json`) is designed to convert these links to VLAN-100 tagged bridge
members and inject STP config via `sonic-cfggen --write-to-db`, but it has not
been run.

---

## 2. Test Results (per switch)

All three switches are identical in build and in the relevant runtime state.
Console reachability was re-confirmed live (all three respond at a `sonic login:`
prompt); per-switch detail below is from the same-day read-only agent evidence
(see §7 for the access limitation).

| Switch | Reachable | SONiC identity | CONFIG_DB | STATE_DB | APPL_DB | ASIC_DB | stpd | stpmgrd | orchagent | syncd |
|---|---|---|---|---|---|---|---|---|---|---|
| -1 (SW1) | ✅ console 5000 | `feature_switchdev…2af129b13` | 228 keys | 770 keys | 3 keys (LLDP only) | 0 | **absent** | binary present, **not running** | DISABLED | DISABLED |
| -2 (SW2) | ✅ console 5002 | same | 228 | 770 | 3 (LLDP only) | 0 | **absent** | binary present, **not running** | DISABLED | DISABLED |
| -3 (SW3) | ✅ console 5004 | same | 228 | 771 | 3 (LLDP only) | 0 | **absent** | binary present, **not running** | DISABLED | DISABLED |

**STP-specific checks (all three switches — live-confirmed):**

| Check | Result |
|---|---|
| `stpd` binary in swss | ❌ absent (`docker exec swss command -v stpd` → nothing) |
| `stpmgrd` binary in swss | ✅ present at `/usr/bin/stpmgrd` |
| `docker-stp` image | ❌ absent (`docker images` has no `docker-stp` repository) |
| `stp` systemd unit / `stp.service` | ❌ absent (`systemctl list-unit-files 'stp*'` → **0 unit files listed**) |
| `config spanning-tree` CLI | ❌ absent (`config spanning_tree --help` → generic `Usage: config …`, no `spanning_tree` subcommand) |
| `show spanning-tree` CLI | ⚠️ **present** but returns `Spanning-tree is not configured` (reads empty APPL_DB; shipped, unlike `config`) |
| `systemctl start stp.service` | ❌ `Unit stp.service not found` (all three) |
| CONFIG_DB `STP*` keys | ❌ **empty** (no STP config applied) |
| CONFIG_DB `VLAN*` keys | ❌ **empty** (no VLAN 100; review package not applied — baseline intact) |
| STP mode / root election / port state | **NOT RUN** (no runtime) |
| Convergence / failover | **NOT RUN** |

The kernel `Bridge` exists on all three (UP, `stp_state 0` = native STP off, `vlan_filtering 1`, default priority 32768) but has **no member ports and no VLAN members** — the L2 domain does not exist yet. (`bridge` lives at `/usr/sbin/bridge` and is not in the `mahmut` PATH; `ip -d link show Bridge` was used instead.)

**Other kernel-manager daemons (running correctly on all three):** `aclmgrd`,
`intfmgrd`, `mirrormgrd`, `nbrmgrd`, `nvgretunnelmgrd`, `policermgrd`, `portmgrd`,
`portsyncd`, `qosmgrd`, `vlanmgrd`, `vrfmgrd` — 11 of 11 present. `orchagent`,
`syncd`, `swssconfig` are correctly DISABLED (this is the intended switchdev
bypass profile). The `database`, `swss`, and `syncd` **containers** are running.

**Pre-existing system-health failures (independent of STP, on all three):**
- `supervisor-proc-exit-listener` reports `swss` as **FATAL — "Exited too quickly"**.
- Host units `system-health.service` and `watchdog-control.service` are **failed**.

These are not caused by the STP work but they fail the readiness gate that the STP
test must clear before any traffic or failover is permitted.

---

## 3. Faults Found (mapped to architecture)

There is **one hard blocker** (F1) and **three latent incompatibilities** (F2–F4)
that would block STP even after F1 is fixed. F5 is a pre-existing, independent
system-health issue.

### F1 — STP runtime is not built or deployed into the switchdev image (HARD BLOCKER)

**Symptom:** `stpd` binary absent, `docker-stp` image absent, `stp.service` absent,
`config spanning-tree` absent.

**Architecture mapping — this is a build-system / recipe-gating defect, not a
daemon defect.** In the SONiC STP pipeline, the protocol engine (`stpd`) and the
config manager (`stpmgrd`) live in a dedicated **`docker-stp` container**
(`rules/docker-stp.mk`), and the CLI lives in sonic-utilities. None of these exist
on the box because the container was never assembled:

- `rules/docker-stp.mk:22` only registers `docker-stp.gz` into
  `SONIC_DOCKER_IMAGES` when `INCLUDE_STP == y`.
- `INCLUDE_STP` is only set when `SONIC_INCLUDE_STP == y` (`slave.mk:262-263`).
- The switchdev build override (`rules/config.user`) sets **`ENABLE_SWITCHDEV = y`
  but never sets `SONIC_INCLUDE_STP`/`INCLUDE_STP`**. (`rules/config:462` leaves
  `ENABLE_SWITCHDEV ?= n`; nothing in `rules/config` sets `SONIC_INCLUDE_STP`.)
- `rules/sonic-stp.mk` always lists the `stp_1.0.0_*.deb` in `SONIC_DPKG_DEBS`,
  but the deb is only *installed* into the final image through the `docker-stp`
  image's `$(STP)` dependency — which is never built when `INCLUDE_STP != y`.

**Net effect:** the STP deb may be buildable in isolation, but the `docker-stp`
image (and therefore `stpd`, `stpctl`, `stp.service`, and the running daemons)
never make it into the switchdev image. The missing `config spanning-tree` CLI is
a **downstream symptom** of the same packaging omission.

### F2 — `stpmgrd` blocks forever on an APP_DB gate that the switchdev build can never satisfy

**Symptom (would appear the moment `stp.service` starts):** `stpmgrd` never
finishes startup, never sends `STP_INIT_READY` to `stpd`, so STP never runs.

**Architecture mapping — real APP_DB dependency in `stpmgrd`, incompatible with the
switchdev "APP_DB-free" product:**

- `cfgmgr/stpmgrd.cpp:72` calls `stpmgr.isPortInitDone(&app_db);`.
- `cfgmgr/stpmgr.cpp:1261-1278` loops **unconditionally**:
  ```cpp
  while(!portInit) {
      Table portTable(app_db, APP_PORT_TABLE_NAME);
      portInit = portTable.get("PortInitDone", tuples);
      if(portInit) break;
      sleep(1);
  }
  ```
  `APP_PORT_TABLE` `PortInitDone` is written by **orchagent** (via PortsOrch), which
  is **disabled** in switchdev mode (`orchagent` = DISABLED in §2). In this build
  `APPL_DB` holds only LLDP metadata (3 keys) and is never populated with
  `PORT_TABLE`. So `isPortInitDone()` spins forever and `stpmgrd` deadlocks before
  doing any work. This is a **root-cause incompatibility in `stpmgrd`/`stpmgr`**, not
  merely a missing configuration.

### F3 — `StpSync` reads port speed from APP_PORT_TABLE (auto path-cost would be wrong)

**Symptom:** auto path cost computed as 0 (or absent), potentially corrupting root
election / port-role selection when explicit `path_cost` is not configured.

**Architecture mapping — APP_DB dependency in the `stpsync` telemetry layer:**

- `sonic-stp/stpsync/stp_sync.cpp:43` constructs `m_appPortTable(db, APP_PORT_TABLE_NAME)`.
- `StpSync::getPortSpeed()` (`stp_sync.cpp:478-496`) reads `APP_PORT_TABLE:<if>:speed`.
  In switchdev, that table is drained → speed=0. The review package papers over this
  with explicit `path_cost=20000`, but the underlying dependency remains.

### F4 — `StpSync` telemetry output targets APPL_DB, which has no consumer in switchdev

**Symptom:** STP computed state (root bridge, per-port state) has no down-stream
consumer; `show spanning-tree` cannot be populated; there is no ASIC-side
enforcement (only the kernel side works).

**Architecture mapping — the "ASIC side" of STP's dual enforcement is gone:**

- `stpsync` owns 9 `ProducerStateTable`s, **all** bound to `APPL_DB`
  (`stp_sync.cpp:33-45`, `stp_sync.h:57-65`) and writes `STP_VLAN_TABLE`,
  `STP_PORT_STATE_TABLE`, etc.
- In the stock pipeline these are consumed by `StpOrch` (`orchagent/stporch.cpp`)
  which calls SAI `set_stp_port_attribute(STATE)` → `syncd` → ASIC.
- In switchdev, `orchagent`/`syncd` are disabled, so the entire APPL_DB STP output
  path has no consumer. The **kernel enforcement path** — `stputil_set_kernel_bridge_port_state()`
  (`sonic-stp/stp/stp_util.c:143-178`, `/sbin/bridge vlan add/del`) — is the *only*
  surviving enforcement and is in fact the correct one for sonic-vs (kernel IS the
  data plane). So F4 is *functionally survivable* for sonic-vs, but the telemetry
  writes must be suppressed or redirected for a strict APP_DB-free product, and
  `show spanning-tree` would need a STATE_DB/kernel-backed source.

### F5 — Pre-existing system-health failures (independent, but gate the STP test)

- swss `supervisor-proc-exit-listener` → `swss` **FATAL "Exited too quickly"**.
- `system-health.service` and `watchdog-control.service` **failed**.

These are **not** STP faults; they are general switchdev-profile health issues that
must be triaged separately but that the STP readiness gate (correctly) refuses to
pass through.

---

## 4. Root Cause Analysis

Ranked by likelihood, with root-cause vs. downstream-symptom attribution.

| # | Hypothesis | Component (root cause) | Confidence | Notes |
|---|---|---|---|---|
| H1 | `INCLUDE_STP`/`SONIC_INCLUDE_STP` never set in the switchdev build, so `docker-stp` is not built/installed | **build recipe / `rules/config`+`rules/config.user`** | High | Fully explains F1 and the missing CLI. |
| H2 | `stpmgrd::isPortInitDone()` hard-waits on `APPL_DB PORT_TABLE:PortInitDone` whose producer (orchagent) is disabled | **`cfgmgr/stpmgr.cpp` (sonic-swss)** | High | Verified in source; will deadlock stpmgrd even once F1 is fixed. |
| H3 | `StpSync::getPortSpeed()` + telemetry `ProducerStateTable`s are hard-wired to APPL_DB | **`sonic-stp/stpsync/stp_sync.{h,cpp}`** | High | Verified in source; wrong auto-cost + orphaned telemetry in switchdev. |
| H4 | `getStpMaxInstances()` waits on STATE_DB `STP_TABLE|GLOBAL` written by StpOrch (disabled) | `cfgmgr/stpmgr.cpp` | Medium | Falls back to 255 after 60s — a delay, not a hard block. |
| H5 | Supervisor/system-health failures are a separate switchdev regression | swss supervisor + host services | Medium | Independent of STP; gating, not causal. |

**Which is root cause vs. symptom:**
- **F1 (no runtime) is the true root cause of "STP cannot be tested today."**
- **F2/F3/F4 are latent design incompatibilities** that would surface as soon as the
  runtime is deployed — they are *not* symptoms of F1, they are separate defects in
  the STP code's assumptions about APPL_DB.
- The missing `config spanning-tree` CLI, the absent `stp.service` unit, and the
  `Unit stp.service not found` error are all **downstream symptoms** of F1.

---

## 5. Development Plan

### 5.1 Fix sequencing

**Phase A — make STP buildable/deployable in switchdev (fixes F1).**

1. In the switchdev build config, enable STP packaging: add `SONIC_INCLUDE_STP = y`
   (or `INCLUDE_STP = y`) to the switchdev override (`rules/config.user` / the
   feature config block near `rules/config:462`), alongside `ENABLE_SWITCHDEV = y`.
2. Rebuild and confirm the artifacts appear:
   ```bash
   make BLDENV=trixie -f Makefile.work target/debs/trixie/stp_1.0.0_amd64.deb
   make BLDENV=trixie -f Makefile.work target/docker-stp.gz
   ```
   Verify `docker-stp.gz` contains `stpd`, `stpctl`, `stpmgrd`, and that
   `stp.service` + the `stp` supervisord profile are installed.
3. Ship the `config spanning-tree` CLI (sonic-utilities `config/stp.py`,
   `show/stp.py`) in the image.

**Phase B — decouple `stpmgrd` from APP_DB readiness (fixes F2).**

1. Replace `StpMgr::isPortInitDone()` (`cfgmgr/stpmgr.cpp:1261`) with a readiness
   check that the switchdev profile can satisfy — e.g. gate on CONFIG_DB/STATE_DB
   `VLAN_MEMBER_TABLE`/`PORT_TABLE` presence and kernel `Bridge` readiness, with a
   bounded timeout and a `SWITCHDEV`/`ENABLE_SWITCHDEV` build-time switch that skips
   the APPL_DB `PortInitDone` wait entirely. Do **not** forge the APPL_DB key.
2. Make `getStpMaxInstances()` (`stpmgr.cpp`) non-blocking under switchdev (return
   `STP_DEFAULT_MAX_INSTANCES` immediately rather than 60s wait on StpOrch's
   STATE_DB write).

**Phase C — remove APPL_DB dependence from the stpsync telemetry layer (fixes F3/F4).**

1. `StpSync::getPortSpeed()` (`sonic-stp/stpsync/stp_sync.cpp:478`): under
   switchdev, read speed from the kernel (`/sys/class/net/<if>/speed`) or
   STATE_DB, not `APP_PORT_TABLE`.
2. Under switchdev, either (a) suppress the 9 APPL_DB `ProducerStateTable` writes,
   or (b) redirect STP telemetry to an appropriate supported DB, and back
   `show spanning-tree` with kernel/STATE_DB evidence. Keep the kernel-side
   enforcement (`stp_util.c` `/sbin/bridge vlan add/del`) as the primary path — it
   is already correct for sonic-vs.

**Phase D — triage the independent system-health failures (F5).**

Pull `/var/log/syslog`, the swss supervisor log, and `journalctl -u system-health
-u watchdog-control` to root-cause the `swss … Exited too quickly` FATAL and the
failed host units. Fix or explicitly waive them in the STP readiness gate
(separately documented; do not silently mark them PASS).

### 5.2 Debugging steps to confirm root cause (once the runtime is deployable)

```bash
# On each switch:
docker exec swss  command -v stpd stpmgrd          # expect /usr/bin/stpmgrd + /usr/bin/stpd (after Phase A)
docker images | grep docker-stp                     # expect docker-stp present
systemctl list-unit-files 'stp*'                    # expect stp.service
config spanning-tree --help                         # expect the CLI (after Phase A)

# Start and watch for the F2 deadlock:
systemctl start stp.service
docker exec stp pgrep -x stpmgrd && docker exec stp pgrep -x stpd
tail -f /var/log/syslog | grep -iE 'stp|PORT_INIT_DONE'

# DB / kernel cross-check (the STP source of truth):
sonic-db-cli CONFIG_DB HGETALL 'STP|GLOBAL'         # mode=pvst, priority
sonic-db-cli CONFIG_DB HGETALL 'STP_VLAN|Vlan100'
sonic-db-cli APPL_DB KEYS 'STP*'                    # expect empty under bypass (Phase C) or populated
docker exec stp stpctl global; docker exec stp stpctl vlan 100; docker exec stp stpctl all
bridge vlan show                                     # kernel membership == STP forwarding state
bridge -d link show; bridge fdb show br Bridge
```

Then follow `03-open-tree.md` (loop-free tree only) → `04-evidence.sh` →
`05-triangle-and-failover.md` (triangle + failover), keeping the "never close the
triangle until the deployed stpd is proven to remove VLAN-100 membership on
non-forwarding ports" rule.

### 5.3 Proposed fix approach and validation

- **Fix:** Phases A–C above; Phase A is a config/packaging change, Phases B–C are
  small, `#ifdef SWITCHDEV`-style guarded edits in `sonic-swss/cfgmgr` and
  `sonic-stp/stpsync`.
- **Validation:** (1) open-tree convergence → SW1 root, SW2/SW3 root/forwarding at
  cost 20000; (2) close the triangle → SW3 Ethernet0 alternate/blocking with
  VLAN-100 membership **removed** in `bridge vlan show`; (3) failover (shut SW1
  Ethernet4) → SW3 Ethernet0 re-converges to root/forwarding within ≤60s, no flap;
  (4) SVI ping `192.0.2.{11,12,13}` pairwise. Confirm kernel membership agrees with
  `stpctl` at every step — process presence is **not** a PASS.
- **Regression scope:** no change to the stock (non-switchdev) STP path — all
  Phase B/C edits must be gated behind the switchdev build flag so hardware-ASIC STP
  behavior is unchanged.

### 5.4 Risk / complexity / topology needs

- **Risk:** Low-to-medium. Phase A is packaging-only. Phase B/C are guarded source
  edits in two components; the main risk is a subtle regression in `stpmgrd`
  startup ordering or a STP/VLAN membership leak on the kernel bridge.
- **Complexity:** Medium — three components (`sonic-buildimage` config,
  `sonic-swss` cfgmgr, `sonic-stp` stpsync) plus sonic-utilities CLI packaging.
- **Topology:** The existing 3-switch triangle is sufficient to validate all
  required scenarios. No new nodes needed. Keep the redundant link (SW2-E4 ↔ SW3-E0)
  admin-down until kernel enforcement is proven on the open tree.

---

## 6. Lab access limitations (steps I could not complete)

- **Resolved:** Console credentials were supplied (`mahmut`), so live access was
  established on all three nodes (ports 5000/5002/5004) and §2/§3 were re-verified
  live. Passwordless `sudo -n` is available.
- **Still not executed (and not guessed):** the actual STP convergence, triangle,
  reachability and failover procedures (`03-open-tree.md` → `05-triangle-and-failover.md`).
  These require a deployed STP runtime that does not exist on this image, so they
  remain **NOT RUN** by design — the readiness gate correctly refuses to proceed.

---

## 7. Evidence sources

- Review package: `stp-topology-2026-09-19/README.md`, `PREREQUISITES.md`,
  `check-baseline.py`, `switch{1,2,3}/config.delta.json`, `0*-*.sh`, `9*-*.sh`.
- Same-day read-only agent run: `reports/three-switch-2026-09-19/report.md` +
  `terminal.txt` (+ `evidence.json`).
- Source (verified this session):
  - `src/sonic-swss/cfgmgr/stpmgrd.cpp:72`, `stpmgr.cpp:1261-1278`
  - `src/sonic-stp/stpsync/stp_sync.cpp:33-52,478-496`, `stp_sync.h:57-65`
  - `src/sonic-stp/stp/stp_util.c:143-178`
  - `rules/docker-stp.mk`, `rules/sonic-stp.mk`, `slave.mk:262-263`,
    `rules/config:462`, `rules/config.user`
- Live: GNS3/QEMU console ports 5000/5002/5004 (login prompt confirmed), QEMU
  processes for `my_switchdev_091926`.
