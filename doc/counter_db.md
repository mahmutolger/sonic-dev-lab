# COUNTERS_DB — SONiC Counter/Statistics Database

## Overview

**COUNTERS_DB** is Redis Database **#2** in the SONiC architecture. It is the central store for **statistics and counter data** — port, LAG, queue, PG (priority group), RIF (router interface), ACL, tunnel, CoPP, and other object counters — as well as the mapping tables that translate opaque SAI OIDs back into human-readable names.

It is an **observability side-channel**, not a dataplane programming path. Nothing that forwards traffic reads or writes it; its entire purpose is to answer "how many packets/bytes went through X" for humans and monitoring systems.

### Quick Facts

| Property | Value |
|---|---|
| Redis DB ID | `2` |
| Separator | `:` (colon) |
| Instance | `redis` (default) |
| Redis key format | `COUNTERS:oid:<vid>` or `COUNTERS_PORT_NAME_MAP:<oid>` |
| Config source | `database_config.json` → `/var/run/redis/sonic-db/database_config.json` |
| C/C++ constant | `#define COUNTERS_DB 2` in `sonic-swss-common/common/schema.h:14` |
| Primary producer | `syncd` (flex-counter thread polls SAI stats) |
| Primary consumers | telemetry (gNMI/gRPC), SNMP agent, CLI (`show ... counters`) |
| On the dataplane path? | **No** — purely observability |

---

## 1. Why COUNTERS_DB Exists — Architecture Rationale

SONiC keeps counters in a dedicated Redis DB for the same reason it keeps everything else in Redis: **loose coupling**. Counter *producers* (the ASIC via `syncd`) and counter *consumers* (telemetry, SNMP, CLI) never talk to each other directly — they rendezvous through `COUNTERS_DB`.

```
┌──────────────────────────────────────────────────────────────┐
│  PRODUCERS                                                   │
│                                                              │
│  syncd (flex-counter thread)  — polls SAI hardware stats    │
│  orchagent                    — writes OID→name mapping     │
│  Redis Lua plugins            — computes rates (PORT_RATES) │
│                                                              │
│       │  each writes field/value pairs into DB 2             │
│       ▼                                                      │
├──────────────────────────────────────────────────────────────┤
│                   COUNTERS_DB (Redis DB 2)                   │
│                                                              │
│   COUNTERS:oid:<vid>   → { SAI_..._PACKETS, SAI_..._BYTES }  │
│   COUNTERS_PORT_NAME_MAP → { oid → "Ethernet0" }             │
│   ACL_COUNTER_RULE_MAP   → { rule → counter oid }            │
│   RATES:...             → { rates/utilization }              │
│                                                              │
│       │  read via direct Redis GET / SubscriberStateTable    │
│       ▼                                                      │
├──────────────────────────────────────────────────────────────┤
│  CONSUMERS                                                   │
│                                                              │
│  telemetry (gNMI/gRPC dial-out)  snmpagent  CLI/show         │
│  orchagent (countercheck/watermark)  mclagsyncd              │
└──────────────────────────────────────────────────────────────┘
```

The key decoupling property: **consumers are SAI-agnostic.** They only know Redis keys and field names. So the ASIC-specific producer (`syncd`) can be swapped for a kernel-based producer without touching any consumer.

---

## 2. Redis Database Number Assignment (All DBs)

From `sonic-swss-common/common/schema.h:12-29`:

| DB ID | Constant | Database |
|---|---|---|
| 0 | `APPL_DB` | APP_DB — northbound→orchagent intent bus |
| 1 | `ASIC_DB` | ASIC_DB — orchagent→syncd SAI ops |
| **2** | **`COUNTERS_DB`** | **Counter/statistics data** |
| 3 | `LOGLEVEL_DB` | Dynamic log-level control |
| 4 | `CONFIG_DB` | Persistent/configured intent |
| 5 | `PFC_WD_DB` / `FLEX_COUNTER_DB` | PFC watchdog + flex-counter config |
| 6 | `STATE_DB` | Daemon-reported state/status |
| 7 | `SNMP_OVERLAY_DB` | SNMP agent overlay |
| 8 | `RESTAPI_DB` | REST API |
| 9 | `GB_ASIC_DB` | Gearbox ASIC |
| 10 | `GB_COUNTERS_DB` | Gearbox counters |
| 11 | `GB_FLEX_COUNTER_DB` | Gearbox flex-counter config |
| 12 | `CHASSIS_APP_DB` | Chassis (supervisor) app DB |
| 13 | `CHASSIS_STATE_DB` | Chassis state DB |
| 14 | `APPL_STATE_DB` | DPU app state |
| 15 | `DPU_APPL_DB` | DPU app DB |
| 16 | `DPU_APPL_STATE_DB` | DPU app state DB |
| 17 | `DPU_STATE_DB` | DPU state DB |

`COUNTERS_DB` sits at ID 2, between the two halves of the programming path (`ASIC_DB`=1 and `CONFIG_DB`=4). Its siblings `GB_COUNTERS_DB` (10) and `DPU_COUNTERS_DB` are the gearbox/DPU counterparts.

---

## 3. Who Produces to COUNTERS_DB (Writers)

### 3.1 Primary Producer: `syncd` (raw counter values)

The **only** source of actual packet/byte/queue counter *values* is `syncd` (sonic-sairedis). Its flex-counter thread polls SAI statistics on a configurable interval and publishes the results to `COUNTERS_DB`.

- `syncd/FlexCounter.h:82` — `FlexCounter` constructor takes a `swss::DBConnector& counters_db`.
- `syncd/FlexCounter.cpp:2857` — writes non-zero meter classes to `COUNTERS_DB`.
- Poll intervals are per **flex-counter group** (see §6).

This is the piece that disappears in switchdev mode, because there is no SAI/ASIC to poll.

### 3.2 `orchagent` (metadata + name maps + derived data)

`orchagent` does **not** author raw counter values — it authors the **OID→name mapping tables** and some metadata/derived data that make the raw counters usable:

| Orch class | What it writes | Source ref |
|---|---|---|
| `FlexCounterOrch` | Flex-counter poll-interval config, `FLEX_COUNTER_STATUS` | `orchagent/flexcounterorch.cpp:71-102` |
| `AclOrch` | `ACL_COUNTER_RULE_MAP` (ACL rule → counter OID) | `orchagent/aclorch.cpp:26-27,47` |
| `CrmOrch` | CRM resource-usage counters | `orchagent/crmorch.cpp:400` |
| `WatermarkOrch` | Queue/PG watermark stats | `orchagent/watermarkorch.cpp:28` |
| `DebugCounterOrch` | Debug drop counters | `orchagent/debugcounterorch.cpp:32` |
| `PortsOrch` | Port counters + `GB_COUNTERS_DB` (gearbox) | `orchagent/portsorch.cpp:789,10654` |
| `IntfsOrch` | RIF counters | `orchagent/intfsorch.cpp:68` |
| `BufferOrch` | Buffer pool counters | `orchagent/bufferorch.cpp:56` |
| `Srv6Orch`, `VxlanOrch`, `TwampOrch`, `CoppOrch` | SRv6 / VXLAN / TWAMP / CoPP counters | various |

The `COUNTERS_*_NAME_MAP` tables (§5) are authored here — orchagent is the only component that knows "SAI OID `0x…` is actually `Ethernet0` / `queue 3` / `ACL rule X`".

### 3.3 Redis Lua Plugins (derived rates)

Rate/utilization computation runs *inside* Redis as Lua plugins:

- **`PORT_RATES`** / **`RIF_RATES`** — compute byte/packet rates and % utilization from raw counter deltas, using port speed read from the DB.
- Plugins are loaded into `COUNTERS_DB` context so they can `GET` old counters, `SET` new rates, and update the stored "previous" value atomically.

### 3.4 `countersyncd` (config pipeline, not raw values)

`countersyncd` (now a Rust crate in `sonic-swss/crates/countersyncd`) applies `FLEX_COUNTER_TABLE` configuration and (in newer images) exports counters to OTel. It configures the pipeline; it does not author raw counter values.

### 3.5 Summary Table

| Producer | Data kind | Raw values? |
|---|---|---|
| `syncd` (flex-counter) | SAI counter values (packets/bytes/drops) | ✅ yes |
| `orchagent` | `*_NAME_MAP` / `*_TYPE_MAP` / metadata | ❌ (mapping + status) |
| Redis Lua plugins | rates / utilization | ❌ (derived) |
| `countersyncd` | flex-counter config / OTel export | ❌ (config) |

---

## 4. Who Consumes from COUNTERS_DB (Readers)

### 4.1 Telemetry (gNMI / gRPC dial-out)

`sonic-gnmi` reads `COUNTERS_DB` directly and streams it off-box:
- `sonic_data_client`, `events_client`, `mixed_db_client` (`src/sonic-gnmi/gnmi_server/`, `sonic_data_client/`).
- `sonic-telemetry` (dial-out) streams counter tables to a collector.

### 4.2 SNMP Agent

`sonic-snmpagent` MIBs read `COUNTERS_DB`:
- `rfc1213.py` — `ifTable` (interface counters).
- `rfc2863.py` — `ifXTable` (64-bit counters).
- `ciscoSwitchQosMIB.py` — QoS/queue counters.
- `ciscoPfcExtMIB.py` — PFC counters.

### 4.3 CLI / `show` Commands (`sonic-utilities`)

- `show interfaces counters` → `portstat.py`
- `show queue counters` → queue counter tables
- `show acl counters` → `aclshow` (reads `ACL_COUNTER_RULE_MAP` + `COUNTERS`)
- `switchstat`, `srv6stat`, `show event counters`
- `crm show` → `crm/main.py` (CRM resource counters)
- `portstat`, `intfstat` (rates/utilization from `RATES`)

### 4.4 `orchagent` itself (partial)

Some orch classes read counters back from `COUNTERS_DB` for diagnostics/verification:
- `CounterCheckOrch` (`countercheckorch.cpp:26`) — verifies counter consistency.
- `WatermarkOrch`, `PortsOrch` (rate reads).

### 4.5 `mclagsyncd`

Reads `COUNTERS_DB` for MCLAG peer-link counters (`mclagsyncd/mclaglink.cpp:1798`).

---

## 5. COUNTERS_DB Data Model / Table Inventory

`COUNTERS_DB` holds two families of tables:

### 5.1 Raw Counter Table

| Table | Key format | Value (fields) |
|---|---|---|
| `COUNTERS` | `oid:<vid>` or `oid:<name>` | `SAI_..._PACKETS`, `SAI_..._BYTES`, `SAI_..._DROPPED_PKTS`, etc. |

Raw SAI counter stats are keyed by a **VID** (virtual ID), an opaque number. Consumers never see "Ethernet0" here — they see an OID and must consult the name-map tables to resolve it.

### 5.2 Mapping Tables (OID → human-readable)

Authored by `orchagent`; the name is self-describing:

- `COUNTERS_PORT_NAME_MAP` — port OID → `Ethernet0`
- `COUNTERS_LAG_NAME_MAP`, `COUNTERS_QUEUE_NAME_MAP`, `COUNTERS_PG_NAME_MAP`
- `COUNTERS_RIF_NAME_MAP`, `COUNTERS_TUNNEL_NAME_MAP`, `COUNTERS_POLICER_NAME_MAP`
- `COUNTERS_MACSEC_NAME_MAP` (+ `SA_TX/RX`, `FLOW_TX/RX` variants)
- `COUNTERS_SWITCH_NAME_MAP`, `COUNTERS_SYSTEM_PORT_NAME_MAP`, `COUNTERS_FABRIC_PORT/QUEUE_NAME_MAP`
- `COUNTERS_ROUTE_NAME_MAP`, `COUNTERS_TRAP_NAME_MAP`, `COUNTERS_HA_SET_NAME_MAP`, `COUNTERS_TWAMP_SESSION_NAME_MAP`

### 5.3 Type / Index / Port Auxiliary Maps

- `COUNTERS_QUEUE_TYPE_MAP`, `COUNTERS_RIF_TYPE_MAP`, `COUNTERS_TUNNEL_TYPE_MAP`
- `COUNTERS_QUEUE_INDEX_MAP`, `COUNTERS_PG_INDEX_MAP`, `COUNTERS_QUEUE_PORT_MAP`, `COUNTERS_PG_PORT_MAP`
- `COUNTERS_PORT_SERDES_ID_TO_PORT_ID_MAP`

### 5.4 Feature-Specific Tables

- `ACL_COUNTER_RULE_MAP` — ACL rule → counter OID (authored by `AclOrch`)
- `COUNTERS_ROUTE_TO_PATTERN_MAP` — flow-counter route → pattern
- `COUNTERS_EVENTS` — event counters
- `COUNTERS_NAT` / `COUNTERS_NAPT` / `COUNTERS_TWICE_NAT` / `COUNTERS_GLOBAL_NAT` — NAT counters
- `RATES` — computed rates/utilization (Lua plugin)

---

## 6. The Flex-Counter Pipeline (How `syncd` Produces Values)

The polling loop is the flex-counter framework, which moved counter polling **out of orchagent's single thread** and into `syncd`:

1. **Configure** — `FlexCounterOrch` reads `FLEX_COUNTER_TABLE` (CONFIG_DB) and maps each group name to a flex-counter group via `flexCounterGroupMap` (`flexcounterorch.cpp:71-102`). Groups include:

   ```
   PORT, PORT_PHY_ATTR, PORT_RATES, QUEUE, PG, RIF, RIF_RATES,
   QUEUE_WATERMARK, PG_WATERMARK, PG_DROP, BUFFER_POOL_WATERMARK,
   ACL, TUNNEL, DEBUG_COUNTER, DEBUG_MONITOR_COUNTER, PFCWD,
   FLOW_CNT_TRAP, FLOW_CNT_ROUTE, ENI, DASH_METER, WRED_ECN_*,
   SRV6, ICMP_SESSION, SWITCH, HA_SET
   ```

2. **Poll** — `syncd`'s flex-counter thread, per group interval, reads SAI stats and writes raw values to `COUNTERS_DB`.

3. **Augment** — orchagent keeps the `*_NAME_MAP` tables up to date as objects are created/deleted, so consumers can resolve OIDs.

4. **Derive** — Lua plugins compute rates and write `RATES`.

Key design points:
- **Detach, don't remove** — ACL counters are detached rather than removed on mirror-session deactivation so values aren't reset.
- **Cache + sum** — a cache holds old counter values to sum with newly created ones across re-creation.
- **Polling interval is per-group and configurable** — ACL defaults to 10 s, rates groups to shorter intervals.

---

## 7. End-to-End Data Flow — Example

**"show interfaces counters"** (port counters):

```
config port Ethernet0           → CONFIG_DB (PORT table)
        │
        ▼  (portmgrd)
APP_DB (PORT_TABLE)             → orchagent PortsOrch
        │
        ├─► creates SAI port + registers flex-counter group "PORT"
        └─► writes COUNTERS_PORT_NAME_MAP: <port_oid> → "Ethernet0"
                                        │
                                        ▼
syncd flex-counter thread polls SAI port stats every N ms
        │
        ▼
COUNTERS_DB: COUNTERS:oid:<port_vid> → { SAI_PORT_STAT_IF_IN_OCTETS: …,
                                          SAI_PORT_STAT_IF_IN_UCAST_PKTS: … }
        │
        ├─► portstat/show reads COUNTERS + NAME_MAP, prints "Ethernet0"
        ├─► snmpagent rfc1213.py maps to ifTable OIDs
        └─► telemetry streams the table off-box
```

Note the two distinct writes into `COUNTERS_DB`: the **OID→name map** (from orchagent) and the **raw values** (from syncd). Consumers join them.

---

## 8. Related Databases

| DB | Role |
|---|---|
| `FLEX_COUNTER_DB` (5) | Flex-counter *configuration* (groups, poll intervals, stats to poll). Config input to `syncd`'s polling. |
| `GB_COUNTERS_DB` (10) | Gearbox counters (same schema, gearbox ASIC). |
| `DPU_COUNTERS_DB` | DPU (SmartNIC) counters (`dashorch.cpp:71`). |
| `SNMP_OVERLAY_DB` (7) | SNMP agent overlay cache. |

`FLEX_COUNTER_DB` is the *control plane* ("what to poll and how often"), while `COUNTERS_DB` is the *data plane* ("the values just polled"). They are often confused; they are distinct DBs (IDs 5 and 2).

---

## 9. Switchdev Analysis — Do We Need COUNTERS_DB?

### 9.1 Short Answer

**Not for the dataplane — only if we want observability.** It is the one Redis DB that is entirely orthogonal to the switchdev bypass, because it is a read/observe path, not a programming path.

### 9.2 What Breaks in Switchdev Mode

The **producer**, not the DB:

- `syncd` polls **SAI** to source counter values. In switchdev, SAI is bypassed → there is nothing to poll → `COUNTERS` raw values go empty.
- `orchagent`'s `*_NAME_MAP` authorship is SAI-OID-driven; without SAI OIDs the maps also lose meaning (though in switchdev the "name" is often just the kernel name, so maps become trivial/avoidable).
- `AclOrch`'s `ACL_COUNTER_RULE_MAP` + ACL flex counters vanish (and `aclmgrd`'s `tc` path produces **no** counters today).

### 9.3 What Keeps Working

Every **consumer** is SAI-agnostic — they read Redis keys/fields only:
- gNMI/gRPC telemetry
- SNMP agent
- `show interfaces/queue/acl counters`, `portstat`, `intfstat`, `crm show`, `switchstat`

So if we supply counter data from the **kernel** into `COUNTERS_DB` under the same schema, all existing consumers work unchanged.

### 9.4 What We'd Need to Do (if counters are required)

Replace the `syncd` producer with a **kernel-stats producer** — a daemon that reads kernel counters and publishes them into `COUNTERS_DB`:

| Kernel source | Feeds |
|---|---|
| `/proc/net/dev`, netlink `RTM_GETLINK`/`RTM_GETSTATS` | port/interface counters |
| `tc -s filter show` | ACL rule counters (packets/bytes per flower filter) |
| `tc -s qdisc show` / `ethtool -S` | queue/PG-ish counters, drops |
| `ip -s link` | interface rates |

This is the switchdev "port" of `syncd`'s counter role — exactly analogous to `aclmgrd` replacing `AclOrch`.

### 9.5 Specific Gap: ACL Counters

`aclmgrd` programs `tc flower` filters but does **not** read back per-filter stats. `AclOrch` was the producer of `ACL_COUNTER_RULE_MAP` + ACL flex counters, and it will be gated. So `show acl counters` needs a `tc -s filter` reader if per-rule packet/byte stats are wanted.

### 9.6 Verdict

- **Minimal VS proof-of-concept (dataplane only):** skip `COUNTERS_DB` for now — but expect `show ... counters`, SNMP, and telemetry to come back empty.
- **Anything observability-facing:** keep `COUNTERS_DB`, invest in a kernel-stats producer. The DB and all its consumers can stay exactly as-is; only the producer changes.

---

## 10. Key Source Files

| File | Role |
|---|---|
| `sonic-swss-common/common/schema.h:14` | `#define COUNTERS_DB 2` + full DB ID map |
| `sonic-sairedis/syncd/FlexCounter.h:82` | `syncd` flex-counter takes `counters_db` connector |
| `sonic-sairedis/syncd/FlexCounter.cpp:2857` | `syncd` writes counter values to `COUNTERS_DB` |
| `sonic-swss/orchagent/flexcounterorch.cpp:71-102` | Flex-counter group map + poll-interval config |
| `sonic-swss/orchagent/aclorch.cpp:26-27,47` | `ACL_COUNTER_RULE_MAP` + ACL flex counter |
| `sonic-swss/orchagent/portsorch.cpp:789` | Port counter DB connector |
| `sonic-swss/orchagent/portsorch.cpp:10654` | `GB_COUNTERS_DB` (gearbox) |
| `sonic-swss/orchagent/crmorch.cpp:400` | CRM counters |
| `sonic-swss/orchagent/watermarkorch.cpp:28` | Watermark stats |
| `sonic-swss/mclagsyncd/mclaglink.cpp:1798` | MCLAG peer-link counter consumer |
| `sonic-gnmi/sonic_data_client/*` | gNMI telemetry consumer |
| `sonic-snmpagent/src/sonic_ax_impl/mibs/ietf/rfc1213.py` | SNMP ifTable consumer |
| `sonic-utilities/utilities_common/portstat.py` | CLI `show interfaces counters` consumer |
| `sonic-swss/crates/countersyncd` | Flex-counter config + OTel export |

---

## 11. Related Documents / Memories

- [[app_db]] — APP_DB reference (the programming-path counterpart).
- [[switchdev_bypass]] — the bypass architecture this analysis feeds into.
- [[state-db-reference]] — STATE_DB reference (the other "status/state" DB, ID 6).
- [[orchagent]] — orchagent deep dive (producer of the `*_NAME_MAP` tables).

---

## 12. Appendix — Kernel-Producer Feasibility Deep-Dive

> Can a kernel producer actually replace `syncd`'s SAI polling and reproduce
> what `syncd` writes to `COUNTERS_DB`? The honest answer is: **yes for the
> counters that matter, no for a large fraction that describes an ASIC the
> switchdev datapath doesn't have.**

### 12.1 Key Finding: In sonic-vs, the "ASIC" already reads the kernel

The VS SAI (`sonic-sairedis/vslib/SwitchStateBase.cpp`) sources its counters
from `/sys/class/net/<iface>/…` — it is *already* a kernel producer wrapped in
the SAI API. `queryPortStatsCapability()` (`SwitchStateBase.cpp:4542`) exposes
`SAI_PORT_STAT_IF_IN_OCTETS`, `IF_IN_UCAST_PKTS`, `IF_IN_ERRORS`, etc., all of
which map 1:1 to Linux netdev statistics.

So for sonic-vs, a kernel producer is **not a rewrite** — it reads the same
netdev counters that `syncd`→`libsaivs` reads today, minus the SAI indirection.

### 12.2 The Counter Surface Splits Into Three Tiers

`syncd` polls ~20 flex-counter groups (`flexcounterorch.cpp:71-102`). They are
**not** equally portable:

#### Tier 1 — Fully reproducible ✅ (the observability that matters)

| SONiC counter | Kernel source |
|---|---|
| Port/interface (octets, ucast/mcast/bcast pkts, errors, discards) | `/sys/class/net/<if>/statistics/*`, `ip -s link` |
| RIF (router interface) | same netdev stats |
| Rates / utilization | derive from deltas (Lua plugin, unchanged) |
| ACL rule counters | `tc -s filter show` (per flower filter, packets/bytes) |

Roughly 90% of operational counter use lives here, and it is fully and exactly
reproducible.

#### Tier 2 — Partially reproducible ⚠️ (driver-dependent)

| SONiC counter | Kernel source | Availability |
|---|---|---|
| Queue counters | `tc -s qdisc show`, `ethtool -S` per-queue | mlxsw/ocelot/felix expose rich stats; veth exposes almost nothing |
| EtherStats size histogram (64/128/…/9216-octet) | `ethtool -S` (`rx_64_byte_packets`, …) | some drivers only |
| Buffer / port drops | netdev `rx_missed_errors`, `tc drop`, `ethtool -S` | partial, coarse |

#### Tier 3 — NOT reproducible ❌ (ASIC-architectural, no kernel analog)

These describe a **hardware QoS/buffer/PFC architecture that does not exist in
the Linux switchdev datapath**:

- **PG (priority group) counters**, **PFC / PFCWD** stats (the 8×
  `PFC_n_RX/TX_PKTS` and pause-duration fields in the VS port-stat list)
- **Buffer watermarks** (`QUEUE_WATERMARK`, `PG_WATERMARK`,
  `BUFFER_POOL_WATERMARK`)
- **WRED / ECN per-color drops** (green/yellow/red WRED)
- **Debug drop-reason counters** (`DEBUG_COUNTER`), **hostif trap / flow
  counters**, switch-wide ASIC stats

These are not "counters we would fail to port" — they are counters for features
that switchdev **also does not have**. The kernel bridge+tc model has no
priority groups, no shared-buffer-pool watermarks, no PFC. The correct outcome
is to *drop* them, not port them.

### 12.3 Verdict

| Question | Answer |
|---|---|
| Reproduce the counters that matter (port/interface, rates, ACL, queue/drop)? | **Yes**, fully for Tier 1, best-effort for Tier 2 |
| Reproduce "everything `syncd` produces"? | **No — and you should not try.** A third of the surface is ASIC-architectural and belongs to a datapath switchdev intentionally replaces. |

The switchdev counter surface is *legitimately smaller*, not a porting
failure.

### 12.4 Integration Wrinkle: OIDs Disappear

Today consumers join `COUNTERS:oid:<vid>` with `COUNTERS_*_NAME_MAP`
(OID → name) because orchagent's SAI objects are OIDs. In switchdev there are
**no OIDs** — the interface name is the natural key. The producer should
either:

1. **Write a trivial `COUNTERS_PORT_NAME_MAP` where key == name** (existing
   `show`/SNMP consumers resolve identically — the whole point), **or**
2. Key `COUNTERS` directly by interface name and patch the small consumer-side
   lookup.

Option 1 keeps every existing consumer untouched.

### 12.5 Recommended Producer Shape

A `kernelstatsd`-style daemon:

```
/sys/class/net/<if>/statistics + netlink   → COUNTERS (port/RIF) + NAME_MAP
tc -s filter show                          → ACL_COUNTER_RULE_MAP + COUNTERS
tc -s qdisc / ethtool -S                   → queue/drop (best-effort)
Lua rate plugin (unchanged)                → RATES
Tier 3 counters                            → omit (unsupported)
```

This is the switchdev "port" of `syncd`'s counter role — exactly analogous to
`aclmgrd` replacing `AclOrch`: same `COUNTERS_DB`, same consumers, different
data source.

### 12.6 Key Source Files (Appendix)

| File | Role |
|---|---|
| `sonic-sairedis/vslib/SwitchStateBase.cpp:4542` | VS SAI port-stat capability — proves VS counters are kernel-backed |
| `sonic-swss/orchagent/flexcounterorch.cpp:71-102` | Flex-counter group list (the full surface to port) |
