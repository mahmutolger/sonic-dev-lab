# Switchdev-STP Fix Plan (F1–F5) — Ranked, Concrete, Gated on `SWITCHDEV_FLAG`

**Date:** 2026-09-19
**Input:** `STP-FAULT-REPORT-2026-09-19.md` (same folder)
**Author:** network-architecture agent (verified against source in `sonic-buildimage`)

---

## 0. Verified architecture recap (what the plan is anchored to)

The switchdev bypass is implemented by compiling specific debs with the preprocessor
macro **`SWITCHDEV_FLAG`**, injected via **`ENABLE_SWITCHDEV=y`** in `rules/config.user`:

- `rules/config:462` — `ENABLE_SWITCHDEV ?= n`
- `rules/config.user:2` — `ENABLE_SWITCHDEV = y` (already set)
- `slave.mk:298` — `export ENABLE_SWITCHDEV`
- `slave.mk:1001-1003` — `${$*_BUILD_ENV}` is prefixed to `dpkg-buildpackage`, so `_BUILD_ENV = DEB_CPPFLAGS_APPEND="-DSWITCHDEV_FLAG"` reaches the compiler.
- `rules/swss.mk:18-20` — `$(SWSS)_BUILD_ENV = DEB_CPPFLAGS_APPEND="-DSWITCHDEV_FLAG"` → **`stpmgrd`/`stpmgr` are ALREADY compiled with `SWITCHDEV_FLAG`**.
- `rules/swss-common.mk:20-22` and `rules/sairedis.mk:17-19` — same flag for libswsscommon and sairedis.
- `src/sonic-swss-common/common/producerstatetable.cpp:132,176,213,266,307` — `#ifdef SWITCHDEV_FLAG` guards turn **`ProducerStateTable` APPL_DB writes into no-ops** (checked `getDbName()=="APPL_DB"`). `Table` reads are **not** suppressed.
- `rules/sonic-stp.mk` — **no `_BUILD_ENV` today**, so `stpd`/`stpsync` are compiled **without** the flag. This is the gap Phase 1 closes.

> **Correction vs. the fault report:** the report proposed a generic `#ifdef SWITCHDEV`.
> The real macro is **`SWITCHDEV_FLAG`**, and it is **already** threading into
> `stpmgrd`/`stpmgr` and libswsscommon — only the `sonic-stp` (stpd/stpsync) deb is
> missing it. This makes the fix smaller than the report implied.

STP gating (`F1`): `rules/config.user:8` `SONIC_INCLUDE_STP = y` → `slave.mk:262-263` sets `INCLUDE_STP = y` → `rules/docker-stp.mk:22-28` adds `docker-stp.gz` to `SONIC_DOCKER_IMAGES`/`SONIC_INSTALL_DOCKER_IMAGES`. `rules/sonic-stp.mk:10` already puts `stp_1.0.0_*.deb` in `SONIC_DPKG_DEBS` unconditionally.

---

## Phase 1 — Build/flag plumbing so STP ships and `SWITCHDEV_FLAG` reaches `stpsync` (completes F1, enables F3)

**Rank 1 (blocker).** No code-behavior change; unblocks everything.

**Change 1.1 — `rules/sonic-stp.mk`** (after line 10):

```make
# SWITCHDEV mode: compile stpd/stpsync with SWITCHDEV_FLAG so getPortSpeed()
# reads kernel/CONFIG_DB instead of APP_DB and the 9 APPL_DB telemetry writes
# become no-ops (libswsscommon guard). Stock ASIC path unchanged (flag unset).
ifeq ($(ENABLE_SWITCHDEV),y)
$(STP)_BUILD_ENV = DEB_CPPFLAGS_APPEND="-DSWITCHDEV_FLAG"
endif
```

**Change 1.2 — `rules/docker-stp.mk`** (after line 34) — deterministic kernel speed source for F3:

```make
ifeq ($(ENABLE_SWITCHDEV),y)
$(DOCKER_STP)_RUN_OPT += -v /sys:/sys:ro
endif
```

Rationale: `docker-stp` runs host-netns + `NET_ADMIN/SYS_ADMIN` but has no `/sys` bind
(only `-v /etc/sonic:/etc/sonic:ro` at line 34). `/sys/class/net/<if>/speed` inside
the container is therefore not guaranteed; the read-only mount removes the ambiguity.

**Build/deploy for Phase 1:**
```bash
cd /home/mahmut/sonic_workspace/sonic-buildimage
make BLDENV=trixie -f Makefile.work target/debs/trixie/stp_1.0.0_amd64.deb
make BLDENV=trixie -f Makefile.work target/debs/trixie/swss_1.0.0_amd64.deb   # rebuild swss (Phase 2 lands here too)
make BLDENV=trixie -f Makefile.work target/docker-stp.gz
```

**Missing `config spanning-tree` CLI (downstream F1 symptom):** verified the CLI is
registered **unconditionally** — `config/main.py:74` (`from . import stp`) and
`config/main.py:1806` (`config.add_command(stp.spanning_tree)`), full tree in
`config/stp.py` (groups at 488, 739, 802, 1010). Its absence on the box is a **stale
`sonic-utilities` package**, not a source gate. Rebuild/deploy `sonic-utilities` (or
the full image) and re-verify `config spanning_tree --help`.

---

## Phase 2 — Unblock `stpmgrd` startup (fixes F2, the second hard blocker)

**Rank 2 (blocker).** Without this, `stpd` never receives `STP_INIT_READY` and STP
never runs even after F1. Both functions already compile under `SWITCHDEV_FLAG`
(via `rules/swss.mk`), so no build-flag change — only source guards.

**Change 2.1 — `StpMgr::isPortInitDone()`** (`src/sonic-swss/cfgmgr/stpmgr.cpp:1261-1278`):

```cpp
bool StpMgr::isPortInitDone(DBConnector *app_db)
{
#ifdef SWITCHDEV_FLAG
    /* orchagent (the producer of APP_DB PORT_TABLE:PortInitDone) is disabled in
     * switchdev mode; kernel ports come from portsyncd. Do NOT wait on a key that
     * can never appear and do NOT forge it. */
    SWSS_LOG_NOTICE("SWITCHDEV: skipping APP_DB PortInitDone wait");
    return true;
#else
    ... existing unbounded while-loop unchanged ...
#endif
}
```

The call site `stpmgrd.cpp:72` stays as-is.

**Change 2.2 — `StpMgr::getStpMaxInstances()`** (`.../cfgmgr/stpmgr.cpp:1385-1418`). `STATE_DB STP_TABLE|GLOBAL.max_stp_inst` is written by StpOrch (disabled), so today this waits 60 s then falls back. Add:

```cpp
uint16_t StpMgr::getStpMaxInstances(void)
{
#ifdef SWITCHDEV_FLAG
    /* StpOrch (writer of STATE_DB STP_TABLE|GLOBAL) is disabled. */
    max_stp_instances = STP_DEFAULT_MAX_INSTANCES;   /* 255, stpmgr.h:38 */
    SWSS_LOG_NOTICE("SWITCHDEV: default max stp instances %d", max_stp_instances);
    return max_stp_instances;
#else
    ... existing 60s poll unchanged ...
#endif
}
```

This is a 60 s *delay* rather than a hard block (H4, medium confidence), so it is
**optional but recommended** — the `stp.service`/`02-start-stp.sh` 30-iteration (2 s)
gate would otherwise time out.

---

## Phase 3 — Correct auto path-cost in `stpsync` (fixes F3)

**Rank 3 (latent correctness).** Requires Phase 1's flag to take effect.

**Change 3.1 — `StpSync::getPortSpeed()`** (`src/sonic-stp/stpsync/stp_sync.cpp:478-496`):

```cpp
uint32_t StpSync::getPortSpeed(char * if_name)
{
#ifdef SWITCHDEV_FLAG
    /* switchdev: APP_PORT_TABLE is drained (orchagent disabled). Prefer kernel
     * truth, fall back to configured speed, then 0 (unknown). Values are Mbps,
     * matching the STP_PORT_SPEED enum (stp_intf.h:114-130). */
    uint32_t speed = 0;
    std::string path = std::string("/sys/class/net/") + if_name + "/speed";
    std::ifstream fs(path);
    if (fs >> speed) { SWSS_LOG_NOTICE("STP %s kernel speed %u", if_name, speed); return speed; }
    vector<FieldValueTuple> fvs;
    if (m_cfgPortTable.get(if_name, fvs)) {
        for (auto &fv : fvs) if (fv.first == "speed") { speed = std::atoi(fv.second.c_str()); break; }
    }
    SWSS_LOG_NOTICE("STP %s speed(fallback) %u", if_name, speed);
    return speed;
#else
    ... existing m_appPortTable read unchanged ...
#endif
}
```

`m_cfgPortTable` is already bound to `CFG_PORT_TABLE_NAME` (`stp_sync.cpp:44`), so no
new connector. Add `#include <fstream>` (and `<cstdlib>`/`<algorithm>` as needed).

**Why correct:** the caller `stp_intf_update_intf_db` (`stp/stp_intf.c:453`) and
`stp_intf_netlink_cb` (`stp_intf.c:506`) set `node->speed = stpsync_get_port_speed(...)`
then call `stputil_get_path_cost(node->speed, ...)`; the `STP_PORT_SPEED` enum is Mbps
(`stp_intf.h:114-130`), so an Mbps integer is a drop-in.

**Risk note:** the lab review package pins `path_cost=20000` explicitly, so F3 does
**not** block the test — it only fixes the auto-cost path for unconfigured ports.

---

## Phase 4 — F4 decision: single source of truth for STP state in switchdev

**Rank 4 (observability, not a convergence blocker).**

### Decision (recommended)

| Concern | Source of truth | Reason |
|---|---|---|
| Enforcement / forwarding truth | **Kernel bridge** (`/sbin/bridge vlan add/del`, `stp_util.c:143-178`) | Kernel IS the data plane in sonic-vs; `bridge vlan show` membership is the actual packet path. Already correct. |
| Protocol-state truth | **`stpd` in-process state via `stpctl`** (shipped at `docker-stp.mk:36`) | Authoritative root/port/role/state per VLAN. |
| Machine-readable telemetry sink (full scope) | **STATE_DB** | Standard derived/observed state store; already used by `portsyncd`/`vlanmgrd` in switchdev; survives with orchagent absent. |
| APPL_DB STP tables | **Stays drained** | The orchagent→SAI plane; keeping it empty is the point of the bypass, and libswsscommon already no-ops these writes. |

**Why not keep APPL_DB as sink:** no `StpOrch` consumer exists → dead data contradicting
the "APP_DB drained" invariant. **Why not kernel-only for `show`:** the kernel reports
membership, not root-bridge ID, path cost, designated bridge, or per-VLAN roles — those
live only in `stpd`, so `stpctl` (or a STATE_DB mirror) is required for a meaningful `show`.

### Concrete F4 steps

- **4.1 (MVP, no stpsync change):** the 9 APPL_DB `ProducerStateTable`s
  (`stp_sync.cpp:33-45`, `stp_sync.h:57-65`) are already suppressed at the library
  level (`producerstatetable.cpp` guards) once the STP deb builds against the
  switchdev libswsscommon (Phase 1). Confirm `sonic-db-cli APPL_DB KEYS 'STP*'` → empty.
- **4.2 (MVP, `show` change):** modify `src/sonic-utilities/show/stp.py`. Current flow
  reads CONFIG_DB `STP|GLOBAL` (~156-161) then APPL_DB `STP_VLAN_TABLE`/
  `STP_VLAN_PORT_TABLE`/`STP_PORT_TABLE` (172, 243, 303, 335, 358, 379-391). Add a
  switchdev fallback: when `APPL_DB` STP keys are empty **and** the `stp` container
  runs, render by shelling out to `docker exec stp stpctl global/vlan <id>/all` and
  cross-check `bridge -j vlan show` for the forwarding column. Gate at runtime (empty
  APPL_DB), not by a compile flag (sonic-utilities is Python, shared).
- **4.3 (Full scope, optional):** STATE_DB mirror. Under `SWITCHDEV_FLAG`, bind a
  second `ProducerStateTable` set to a STATE_DB connector (new member + `#ifdef` in the
  `StpSync` constructor and each set/del wrapper), and point `show/stp.py` at STATE_DB.
  Only option that keeps `show` a pure DB reader; higher risk/effort, **not** required
  to pass the lab.

---

## Phase 5 — System-health triage (F5, independent)

**Rank 5 (independent of STP, but gates the readiness sign-off).** `swss` supervisor
FATAL "Exited too quickly", plus failed `system-health.service` and `watchdog-control.service`.

- Pull `journalctl -u system-health -u watchdog-control --no-pager`, `/var/log/syslog`,
  and `docker exec swss supervisorctl status` / `docker logs swss`.
- Most likely cause class (unverified): the swss supervisor `critical_processes` still
  names processes that legitimately no-op under `SWITCHDEV_FLAG` (the
  `orchagent/main.cpp:431-433` and `portsyncd/portsyncd.cpp:122` guards make
  orchagent/others return 0 immediately), so `supervisor-proc-exit-listener` flags them
  "Exited too quickly". Fix: align the swss supervisor profile / `critical_processes`
  with the switchdev profile (a swss/sonic-buildimage recipe change, not STP code).
- **Do not** silently waive F5 — report STP and system-health separately.

---

## Phase 6 — Build/deploy/test sequence on the 3-switch lab

Run **only after Phases 1–4 guards are in the source** (`02-start-stp.sh` refuses
unless `SWITCHDEV_STP_PREREQUISITES_VERIFIED=yes`).

1. **Build** (Phases 1–4 edits included) — commands above. Gate check: `docker-stp.gz`
   contains `/usr/bin/stpd`, `/usr/bin/stpctl`, `/usr/bin/stpmgrd`; `systemctl
   list-unit-files 'stp*'` shows `stp.service` after install.
2. **Deploy** the image to the three GNS3 switches (console 5000/5002/5004, creds
   `mahmut`/`YourPaSsWoRd`, passwordless sudo).
3. **Pre-flight per switch:** `docker exec swss command -v stpmgrd; docker images | grep
   docker-stp; systemctl list-unit-files 'stp*'; config spanning_tree --help`.
4. **Review package** (`stp-topology-2026-09-19/`): `00-backup.sh` → `switchN/01-prepare.sh`
   → `02-start-stp.sh` (with `SWITCHDEV_STP_PREREQUISITES_VERIFIED=yes`), verify
   `pgrep -x stpd && pgrep -x stpmgrd && test -S /var/run/stpipc.sock`.
5. **Convergence gate:** `03-open-tree.md` (SW1 E0/E4 up, SW2 E0 up, SW3 E4 up; SW2-E4
   and SW3-E0 DOWN; wait ≥50 s). `04-evidence.sh` on all three. Accept only if `stpctl
   global` shows SW1 root (prio 4096) and **`bridge vlan show` kernel membership agrees**
   with `stpctl` per-port state.
6. **Triangle + failover:** `05-triangle-and-failover.md` — only after step 5 proves the
   deployed `stpd` removes VLAN100 membership on non-forwarding ports. Expected: SW3
   Ethernet0 alternate/blocking with VLAN100 removed; failover (shut SW1 E4) re-converges
   SW3 E0 to root/forwarding ≤60 s; pairwise SVI ping `192.0.2.{11,12,13}`.

---

## Risk / complexity / dependencies

| Phase | Risk | Complexity | Depends on |
|---|---|---|---|
| 1 (build/flag plumbing) | Low | Low | config.user (done) |
| 2 (stpmgrd guards) | Low; `#ifdef`-scoped | Low | Phase 1 rebuild (flag already on swss) |
| 3 (getPortSpeed) | Low; masked by `path_cost=20000` in lab | Low | Phase 1 (`-DSWITCHDEV_FLAG` on STP deb) |
| 4 (`show` source) | Medium (Python, subprocess vs DB) | Medium | Phases 1–3 deployed |
| 5 (system health) | Medium (separate swss regression) | Medium | none (independent) |
| 6 (deploy/test) | Medium (loop safety) | Low | 1–4; reuses review scripts |

**Independent:** Phase 5 can run in parallel with 1–4. Phases 2/3 are source edits that
only take effect at the Phase 1 rebuild; Phase 4 (MVP) effective only after 1–3 deploy.
All Phase 2/3/4 edits are `#ifdef SWITCHDEV_FLAG`-gated → stock ASIC STP path unchanged.

---

## Minimum viable STP vs full scope

- **MVP (unblocks the lab, PVST on one VLAN):** Phase 1 (flag + deps + docker-stp) +
  Phase 2 (both guards) + Phase 3 (`getPortSpeed` fallback) + Phase 4.1/4.2 (`show`
  reads `stpctl`). Deploy + `03-open-tree`/`05-triangle-and-failover` on VLAN 100.
- **Full scope:** MSTP validation, PortChannel determinism (`stp_intf.c:459-461,509-519`
  LAG speed/cost propagation), Phase 4.3 STATE_DB telemetry mirror, Phase 5
  supervisor/system-health remediation, BPDU-guard/root-guard/telemetry counters.

---

## Items the agent could not verify (flagged, not guessed)

1. **Exact `target/docker-stp.gz` make target spelling** — inferred from `slave.mk:700`
   (`$(TARGET_PATH)/$(1).gz`) + the report; not executed.
2. **`/sys/class/net/<if>/speed` inside the stp container** — mitigated by Change 1.2
   (`-v /sys:/sys:ro`); on sonic-vs virtual ports sysfs `speed` may be 0/absent, hence
   the CONFIG_DB fallback in Phase 3.
3. **Root cause of F5** (`supervisor-proc-exit-listener` FATAL) — hypothesis (supervisor
   `critical_processes` names processes that no-op under `SWITCHDEV_FLAG`) not yet proven.
4. **Whether `config spanning-tree` absence is purely a stale `sonic-utilities` package**
   — source registration verified unconditional; on-box cause inferred, not inspected.

### Critical files for implementation

- `src/sonic-swss/cfgmgr/stpmgr.cpp`
- `src/sonic-stp/stpsync/stp_sync.cpp`
- `rules/sonic-stp.mk`
- `rules/docker-stp.mk`
- `src/sonic-utilities/show/stp.py`
