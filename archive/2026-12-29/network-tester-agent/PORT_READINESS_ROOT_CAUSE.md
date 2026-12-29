# Port readiness root cause & fix (switchdev / APP_DB-disabled)

Status: **root cause confirmed · patch applied · build in progress**

## Summary

In the switchdev build, `orchagent`/`syncd` are no-ops and APP_DB writes are
disabled by `SWITCHDEV_FLAG`. `portsyncd` still gates its `STATE_DB` port
publication on the **APP_DB** `PORT_TABLE`, which is therefore always empty, so
`STATE_DB PORT_TABLE|*` is never populated. Downstream kernel managers
(`portmgrd`, `vlanmgrd`, `intfmgrd`) read `STATE_DB PORT_TABLE` `state=ok`
before acting on a port, so they are blocked. The fix makes `portsyncd`
validate the port against **CONFIG_DB** (the actual source of truth) under
`SWITCHDEV_FLAG`, and otherwise leaves standard SONiC behaviour untouched.

## Root cause chain (file:line)

| # | Where | What | Effect in switchdev |
|---|---|---|---|
| 1 | `src/sonic-swss-common/common/producerstatetable.cpp:132-135` | `#ifdef SWITCHDEV_FLAG` → `if (db == "APPL_DB") return;` in `ProducerStateTable::set` | every APP_DB write is a silent no-op |
| 2 | `src/sonic-swss/portsyncd/portsyncd.cpp:71,91` | `ProducerStateTable p(&appl_db, APP_PORT_TABLE_NAME)`; `handlePortConfigFromConfigDB()` does `p.set(k, attrs)` | APP_DB `PORT_TABLE` is never populated (writes dropped) |
| 3 | `src/sonic-swss/portsyncd/linksync.cpp:193` | `if (m_portTable.get(key, temp))` — membership check on **APP_DB** `PORT_TABLE` | always false → `onMsg` logs "Cannot find … in port table" and **never calls `m_statePortTable.set(...)`** |
| 4 | `src/sonic-swss/portsyncd/linksync.cpp:205` | the guarded `m_statePortTable.set(key, {state:"ok", …})` | never runs → `STATE_DB PORT_TABLE` stays empty |
| 5a | `src/sonic-swss/cfgmgr/portmgr.cpp:86-101` (`isPortStateOk`) | reads `STATE_DB PORT_TABLE` `state=ok` | `false` → port MTU/admin config skipped (callers at `:40,:73,:163`) |
| 5b | `src/sonic-swss/cfgmgr/vlanmgr.cpp:503` | reads `STATE_DB PORT_TABLE` `state=ok` | `false` → VLAN member add skipped |
| 5c | `src/sonic-swss/cfgmgr/intfmgr.cpp:754` | reads `STATE_DB PORT_TABLE` `state=ok` | `false` → interface IP config skipped |

`portsyncd` itself already reads the authoritative port list from CONFIG_DB in
`handlePortConfigFromConfigDB()` (`portsyncd.cpp:185`, `Table table(&cfgDb,
CFG_PORT_TABLE_NAME)`) — it just re-checks APP_DB later, which is the bug.

## The patch

Three files, all under `src/sonic-swss/portsyncd/`:

- `linksync.h` — constructor gains a `cfg_db` parameter; add `Table m_cfgPortTable`.
- `linksync.cpp` — construct `m_cfgPortTable(cfg_db, CFG_PORT_TABLE_NAME)`; in
  `onMsg`, under `#ifdef SWITCHDEV_FLAG` validate against `m_cfgPortTable`
  (CONFIG_DB) instead of `m_portTable` (APP_DB). Standard builds keep the
  APP_DB path unchanged.
- `portsyncd.cpp` — pass `&cfgDb` into the `LinkSync` constructor.

```cpp
// linksync.cpp — onMsg()
vector<FieldValueTuple> temp;
#ifdef SWITCHDEV_FLAG
    bool portFound = m_cfgPortTable.get(key, temp);   // CONFIG_DB PORT
#else
    bool portFound = m_portTable.get(key, temp);      // APP_DB PORT_TABLE (unchanged)
#endif
if (portFound) { g_portSet.erase(key); ... m_statePortTable.set(...); }
```

Design notes:
- **Does not re-enable APP_DB.** The patch only changes which DB `portsyncd`
  reads for the membership check; it does not make APP_DB writable again.
- **Does not fabricate readiness.** It publishes the *observed* kernel netlink
  state (`admin`, `oper`, `mtu`) for ports that are genuinely present in
  CONFIG_DB — the same state standard SONiC publishes.
- **Preserves standard behaviour.** The `#else` branch is byte-for-byte the
  original APP_DB check.

## Verification matrix

| Check | Result |
|---|---|
| Root cause identified with file/line evidence | **PASS** |
| Patch is confined to `portsyncd/` and standard path unchanged | **PASS** (by inspection) |
| Patch compiles under `-DSWITCHDEV_FLAG` (`swss_1.0.0_amd64.deb`) | **PENDING** (build running) |
| `STATE_DB PORT_TABLE` populated after deploy | **NOT TESTED** (needs VM deploy + reboot) |
| `portmgrd`/`vlanmgrd`/`intfmgrd` unblocked end-to-end | **NOT TESTED** |
| Standard (non-switchdev) SONiC unaffected | **NOT TESTED** (no standard image built) |

## Related findings (separate from this patch — not yet fixed)

These are the other gaps from the plan, with file/line evidence, but they are
deliberately out of scope for this focused patch:

1. **Kernel managers don't auto-start in the QEMU image.** The five managers
   (`aclmgrd`/`mirrormgrd`/`policermgrd`/`nvgretunnelmgrd`/`qosmgrd`) are
   registered with `dependent_startup_wait_for=swssconfig:exited`
   (`dockers/docker-orchagent/supervisord.conf.common.j2:405-476`), and
   `swssconfig` waits on `orchagent:running` (same file `:88-95`). With
   orchagent disabled the chain never fires. (Standalone `docker-sonic-vs`
   starts them explicitly in `platform/vs/docker-sonic-vs/start.sh:205-211`,
   but the QEMU image's `swss` container is `docker-orchagent`, which has no
   such script.)

2. **Front-panel veth→SONiC rename not persisted in the QEMU image.** The
   `eth1→Ethernet0 … eth9→Ethernet32` rename lives only in
   `platform/vs/docker-sonic-vs/start.sh:23-37` (standalone container), not in
   the QEMU multi-container path, so it must be re-done manually each boot.

## Next steps to fully validate

1. Confirm the build produced `target/debs/trixie/swss_1.0.0_amd64.deb` (or
   bookworm, per the active `BLDENV`) without errors.
2. Deploy the deb into the VM's `swss` container and `supervisorctl restart portsyncd`
   (and the managers), then check `STATE_DB PORT_TABLE|*` and `PortMgr` logs.
3. Reboot and confirm the managers still auto-start + port mapping persists
   (requires the two "related findings" fixes above).
