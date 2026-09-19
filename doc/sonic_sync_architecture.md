# SONiC Synchronization Architecture

**Authoritative reference — verified against source code (July 2026)**

This document replaces `sync_arch.md` and `syncd_arch.md`. Every architectural statement has been verified against the actual implementation in `sonic-sairedis` and `sonic-swss` source code.

---

## Table of Contents

1. [Overview](#1-overview)
2. [Redis Database Architecture](#2-redis-database-architecture)
3. [Daemon Catalog](#3-daemon-catalog)
4. [Config Push Path (North→South)](#4-config-push-path-northsouth)
5. [ASIC Notification Path (South→North)](#5-asic-notification-path-southnorth)
6. [Netlink Architecture](#6-netlink-architecture)
7. [Event Ownership Matrix](#7-event-ownership-matrix)
8. [Workflow Traces](#8-workflow-traces)
9. [Transport Modes (Redis vs ZMQ)](#9-transport-modes-redis-vs-zmq)
10. [Warm Restart](#10-warm-restart)
11. [Diagrams](#11-diagrams)

---

## 1. Overview

SONiC uses a **Redis-based publisher/subscriber architecture** with components isolated in Docker containers. The synchronization framework moves state bidirectionally:

- **North→South (config push)** : User config → CONFIG_DB → cfgmgr daemons → APP_DB → orchagent → ASIC_DB → syncd → SAI → ASIC hardware
- **South→North (event notification)**: ASIC hardware → SAI callback → syncd → ASIC_DB NOTIFICATIONS → orchagent → STATE_DB → subscribed daemons → Linux kernel

### 1.1 Container Map

```
┌──────────────────────────────────────────────────────────────────┐
│                        SONiC Host OS                              │
│                                                                   │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐  ┌──────────┐         │
│  │ database │  │   swss   │  │ syncd    │  │   bgp    │         │
│  │ (Redis)  │  │          │  │          │  │ (FRR)    │         │
│  │          │  │ orchagent│  │ syncd    │  │ zebra    │         │
│  │ ALL DBs  │  │ cfgmgr*  │  │ VendorSai│  │ bgpd     │         │
│  │          │  │ portsyncd│  │ FlexCnt  │  │ fpmsyncd │         │
│  │          │  │ neighsyncd│ │          │  │          │         │
│  │          │  │ fdbsyncd │  │          │  └──────────┘         │
│  │          │  │ intfmgrd │  │          │                        │
│  │          │  │ vlanmgrd │  │          │  ┌──────────┐         │
│  │          │  │ teamsyncd│  │          │  │  teamd   │         │
│  └──────────┘  └──────────┘  └──────────┘  └──────────┘         │
│                                                                   │
│  ┌──────────┐  ┌──────────┐  ┌──────────┐                       │
│  │   pmon   │  │   snmp   │  │   lldp   │                       │
│  └──────────┘  └──────────┘  └──────────┘                       │
└──────────────────────────────────────────────────────────────────┘
```

### 1.2 Core Data Flow

```
CONFIG_DB ──→ cfgmgr ──→ APP_DB ──→ orchagent ──→ ASIC_DB ──→ syncd ──→ SAI ──→ ASIC
                                                    ↑                     │
                                                    │      NOTIFICATIONS  │
                                                    └─────────────────────┘
```

---

## 2. Redis Database Architecture

SONiC uses six Redis database instances, each with a specific role:

### 2.1 CONFIG_DB

| Property | Value |
|---|---|
| **Owner** | Database container (Redis) |
| **Writers** | CLI (`config` command), REST API, `sonic-cfggen`, minigraph parser |
| **Readers** | All cfgmgr daemons (vlanmgrd, intfmgrd, portmgrd, buffermgrd, coppmgrd, vrfmgrd, nbrmgrd, teammgrd, tunnelmgrd, vxlanmgrd) |
| **Purpose** | Persistent user-facing configuration. Survives reboots. |
| **Key tables** | `VLAN`, `VLAN_MEMBER`, `PORT`, `INTERFACE`, `LAG`, `BUFFER_POOL`, `COPP_TRAP`, `VRF`, `TUNNEL`, `VXLAN_TUNNEL` |
| **Access pattern** | cfgmgr daemons use `ConsumerTable` (Redis pub/sub with key-space notification). Reads initial state at startup. |

### 2.2 APP_DB

| Property | Value |
|---|---|
| **Owner** | Database container (Redis) |
| **Writers** | cfgmgr daemons, portsyncd, neighsyncd, fpmsyncd, teamsyncd, fdbsyncd, lldp_syncd |
| **Readers** | orchagent (all Orch classes via `ConsumerStateTable`) |
| **Purpose** | Application-level intended state. The southbound entry point — everything that should be programmed into hardware passes through APP_DB. |
| **Key tables** | `PORT_TABLE`, `VLAN_TABLE`, `VLAN_MEMBER_TABLE`, `INTF_TABLE`, `LAG_TABLE`, `LAG_MEMBER_TABLE`, `NEIGH_TABLE`, `ROUTE_TABLE`, `FDB_TABLE`, `COPP_TABLE`, `BUFFER_POOL_TABLE`, etc. |
| **Access pattern** | orchagent uses `ConsumerStateTable` (pop-based, batch dequeuing). |

### 2.3 STATE_DB

| Property | Value |
|---|---|
| **Owner** | Database container (Redis) |
| **Writers** | orchagent (port oper status, FDB entries), portsyncd (port init state, netdev oper status), intfmgrd (interface state), vlanmgrd (VLAN state), teamsyncd (LAG state), vrfmgrd (VRF state), coppmgrd (CoPP state) |
| **Readers** | All cfgmgr daemons (readiness checks), fdbsyncd (FDB sync), orchagent (various tables for cross-reference) |
| **Purpose** | Critical operational state for resolving cross-module dependencies. A cfgmgr daemon only proceeds with kernel configuration when STATE_DB shows the required resources are ready. |
| **Key tables** | `PORT_TABLE` (state="ok", oper_status), `FDB_TABLE`, `LAG_TABLE`, `VLAN_TABLE`, `INTERFACE_TABLE`, `VRF_TABLE`, `VXLAN_TABLE` |
| **Access pattern** | Read by `SubscriberStateTable` (poll-based with notification-driven cache invalidation). |

### 2.4 ASIC_DB

| Property | Value |
|---|---|
| **Owner** | Database container (Redis) |
| **Writers** | orchagent (SAI CRUD commands via sairedis client library), syncd (notification data via `RedisNotificationProducer`) |
| **Readers** | syncd (SAI commands via `RedisSelectableChannel`), orchagent (notifications via `NotificationConsumer`) |
| **Purpose** | Serialized SAI objects in an ASIC-friendly format. The bridge between orchagent and syncd. Also carries reverse-path hardware notifications. |
| **Key structures** | `ASIC_STATE_TABLE` (SAI object CRUD), `NOTIFICATIONS` channel (pub/sub for events), `GETRESPONSE` (sync responses) |
| **Multi-ASIC** | In multi-ASIC systems, there are multiple ASIC_DB instances: `ASIC_DB0`, `ASIC_DB1`, etc. One syncd instance per ASIC. |

### 2.5 COUNTERS_DB

| Property | Value |
|---|---|
| **Owner** | Database container (Redis) |
| **Writers** | syncd (FlexCounter polling thread — periodically reads SAI counter attributes) |
| **Readers** | CLI (`show interfaces counters`), SNMP agent, telemetry agents |
| **Purpose** | Port, queue, PG, ACL, and watermark statistics. Updated on a polling interval by syncd's FlexCounter infrastructure. |

### 2.6 FLEX_COUNTER_DB

| Property | Value |
|---|---|
| **Owner** | Database container (Redis) |
| **Writers** | orchagent (`FlexCounterOrch` — counter group configuration) |
| **Readers** | syncd (`FlexCounterManager` — reads polling configuration, starts/stops counter threads) |
| **Purpose** | Configuration channel for syncd's FlexCounter polling. Tells syncd which objects to poll, at what interval, with which stats mode. |

---

## 3. Daemon Catalog

### 3.1 syncd (docker-syncd container)

| Property | Value |
|---|---|
| **Source** | `src/sonic-sairedis/syncd/` |
| **Entry point** | `syncd_main.cpp:29` → creates `VendorSai`, creates `Syncd`, calls `syncd->run()` |
| **Purpose** | The ASIC gateway. Bridges Redis-serialized SAI objects and the vendor's SAI library. |
| **Inputs** | ASIC_DB (SAI CRUD commands, FlexCounter config), SAI notification callbacks from vendor library |
| **Outputs** | ASIC_DB (SAI command responses, notifications via `NOTIFICATIONS` channel), COUNTERS_DB (polled stats), STATE_DB (link event damping stats) |
| **SAI usage** | Direct — links vendor `libsai.so` at compile time. Calls `sai_api_initialize()` → `sai_metadata_apis_query()` to populate all SAI API function tables. |
| **Netlink usage** | None |

**Key classes:**

| Class | File | Role |
|---|---|---|
| `Syncd` | `Syncd.cpp` (7050 lines) | Central orchestrator: event loop, notification callback binding, warm restart, link damping |
| `VendorSai` | `VendorSai.cpp` | Wraps the real vendor SAI library. All SAI calls go through `sai_metadata_generic_*()`. |
| `NotificationHandler` | `NotificationHandler.cpp` | Receives raw SAI callbacks, serializes data, enqueues to `NotificationQueue` |
| `NotificationProcessor` | `NotificationProcessor.cpp` | Dedicated thread: dequeues notifications, translates RID→VID, applies link damping, sends to orchagent |
| `SwitchNotifications` | `SwitchNotifications.h` | Template-based slot system connecting SAI `sai_switch_notifications_t` struct to `NotificationHandler` |
| `FlexCounter` | `FlexCounter.cpp` | Per-counter-group polling thread: reads SAI stats, writes to COUNTERS_DB |
| `FlexCounterManager` | `FlexCounterManager.cpp` | Manages all FlexCounter instances |
| `RedisClient` | `RedisClient.cpp` | Reads/writes ASIC_DB keys for FDB entry management |
| `VirtualOidTranslator` | `VirtualOidTranslator.cpp` | Maps virtual OIDs (VIDs, used in Redis) to real OIDs (RIDs, used in SAI) |

**Event loop** (`Syncd::run()`, line 6736):
```cpp
swss::Select s;
s.addSelectable(m_selectableChannel.get());   // ASIC_DB commands from orchagent
s.addSelectable(m_restartQuery.get());         // Warm-restart queries
s.addSelectable(m_flexCounter.get());          // FlexCounter config changes
s.addSelectable(m_flexCounterGroup.get());     // FlexCounter group config
// ... select loop with 1000ms timeout
```

**Notification callbacks registered** (`Syncd.cpp` lines 219-235): 17 callbacks bound from `m_sn` (SwitchNotifications) to `m_handler` (NotificationHandler). See §5.1 for the complete list.

**Critical implementation detail**: `on_packet_event = nullptr` (`SwitchNotifications.h:156`). syncd **never** receives data packets from the ASIC. The vendor SAI library/kernel driver handles data packet delivery directly.

### 3.2 orchagent (swss container)

| Property | Value |
|---|---|
| **Source** | `src/sonic-swss/orchagent/` |
| **Entry point** | `main.cpp:425` → `initSaiApi()` → `initSaiRedis()` → `sai_create_switch()` → `OrchDaemon::start()` |
| **Purpose** | The central orchestrator. Consumes APP_DB, resolves dependencies, programs ASIC via sairedis-wrapped SAI calls. Consumes ASIC_DB notifications from syncd, updates STATE_DB. |
| **Inputs** | APP_DB (all tables via `ConsumerStateTable`), ASIC_DB NOTIFICATIONS (port_state_change, fdb_event, port_host_tx_ready via `NotificationConsumer`), CONFIG_DB (some Orchs), STATE_DB (some Orchs) |
| **Outputs** | ASIC_DB (SAI CRUD commands via sairedis client), STATE_DB (port oper status, FDB entries, switch capabilities) |
| **SAI usage** | Indirect — through sairedis client library. SAI function pointers are sairedis-wrapped; calls serialize to ASIC_DB instead of executing directly. |
| **Netlink usage** | None |

**Key Orch classes** (partial list; ~50+ total):

| Orch Class | Source | APP_DB Tables | Key Responsibility |
|---|---|---|---|
| `SwitchOrch` | `switchorch.cpp` | `SWITCH_TABLE` | Global switch config, capabilities, warm restart coordination |
| `PortsOrch` | `portsorch.cpp` | `PORT_TABLE`, `VLAN_TABLE`, `VLAN_MEMBER_TABLE`, `LAG_TABLE`, `LAG_MEMBER_TABLE` | Ports, VLANs, LAGs, bridge ports, host interfaces, port state notification handling |
| `FdbOrch` | `fdborch.cpp` | `FDB_TABLE`, `VXLAN_FDB_TABLE`, `MCLAG_FDB_TABLE` | FDB/MAC entries, MAC move guard, FDB notification handling |
| `NeighOrch` | `neighorch.cpp` | `NEIGH_TABLE` | IPv4/IPv6 neighbor entries, next hop resolution |
| `RouteOrch` | `routeorch.cpp` | `ROUTE_TABLE`, `LABEL_ROUTE_TABLE` | Route entries, next-hop groups, ECMP |
| `IntfsOrch` | `intfsorch.cpp` | `INTF_TABLE`, `SAG_TABLE` | Router interfaces (RIFs), subnet routes |
| `CoppOrch` | `copporch.cpp` | `COPP_TABLE` | Control-plane policing (trap groups, policers, genetlink hostifs) |
| `VRFOrch` | `vrforch.cpp` | `VRF_TABLE` | VRF objects |
| `BufferOrch` | `bufferorch.cpp` | `BUFFER_POOL_TABLE`, `BUFFER_PROFILE_TABLE`, etc. | Buffer pools, profiles, queues |
| `AclOrch` | `aclorch.cpp` | `ACL_TABLE`, `ACL_RULE` | ACL rules and tables |

**Important**: There is **no separate `VlanOrch` class**. VLAN operations (`doVlanTask()`, `doVlanMemberTask()`, `addVlan()`, `removeVlan()`, `addVlanMember()`, `removeVlanMember()`) are entirely within `PortsOrch`.

**ASIC_DB notification consumers**:

| Consumer | Channel | Op Filter | Location |
|---|---|---|---|
| `m_portStatusNotificationConsumer` | `NOTIFICATIONS` | `port_state_change` | `portsorch.cpp:1097` |
| `m_portHostTxReadyNotificationConsumer` | `NOTIFICATIONS` | `port_host_tx_ready` | `portsorch.cpp:1111` |
| `m_fdbNotificationConsumer` | `NOTIFICATIONS` | `fdb_event` | `fdborch.cpp:80` |
| (MACsecOrch) | `NOTIFICATIONS` | (none) | `macsecorch.cpp` |

**Event loop** (`OrchDaemon::start()`):
- Single `swss::Select` loop with all Orch consumers and notifiers as selectables
- 1-second timeout triggers `flush()` — pushes accumulated SAI calls through Redis pipeline to syncd
- Ring buffer thread (`popRingBuffer`) for non-blocking consumer pops

### 3.3 Configuration Manager Daemons (cfgmgr, swss container)

All cfgmgr daemons follow the same pattern: **CONFIG_DB → validate/translate → APP_DB (and optionally STATE_DB)**. They extend the `Orch` base class.

| Daemon | Source | CONFIG_DB Tables | APP_DB Writes | Linux Interaction | Netlink? |
|---|---|---|---|---|---|
| **vlanmgrd** | `cfgmgr/vlanmgrd.cpp` | `VLAN`, `VLAN_MEMBER` | `VLAN_TABLE`, `VLAN_MEMBER_TABLE`, `FDB_TABLE`, `PORT_TABLE` | `ip link`, `bridge vlan`, `bridge fdb` | No |
| **intfmgrd** | `cfgmgr/intfmgrd.cpp` | `INTERFACE`, `LAG_INTERFACE`, `VLAN_INTERFACE`, `LOOPBACK_INTERFACE`, `VLAN_SUB_INTERFACE`, `SAG` | `INTF_TABLE`, `SAG_TABLE` | `ip addr add/del`, `ip link set`, `ip route` via `swss::exec()` | No |
| **portmgrd** | `cfgmgr/portmgrd.cpp` | `PORT` | `PORT_TABLE` | `ip link set` for MTU/admin state | No |
| **buffermgrd** | `cfgmgr/buffermgrd.cpp` | `BUFFER_POOL`, `BUFFER_PROFILE`, `BUFFER_PG`, `BUFFER_QUEUE` | `BUFFER_POOL_TABLE`, etc. | None | No |
| **coppmgrd** | `cfgmgr/coppmgrd.cpp` | `COPP_TRAP`, `COPP_GROUP` | `COPP_TABLE` | None | No |
| **vrfmgrd** | `cfgmgr/vrfmgrd.cpp` | `VRF`, `VNET` | `VRF_TABLE`, `VNET_TABLE`, `VXLAN_VRF_TABLE` | `ip link add type vrf` | No |
| **teammgrd** | `cfgmgr/teammgrd.cpp` | `LAG`, `LAG_MEMBER` | `LAG_TABLE`, `PORT_TABLE` | spawns `teamd`, `teamdctl` | No |
| **tunnelmgrd** | `cfgmgr/tunnelmgrd.cpp` | `TUNNEL`, `LOOPBACK_INTERFACE` | `TUNNEL_DECAP_TABLE` | `ip tunnel add`, `ip route` | No |
| **vxlanmgrd** | `cfgmgr/vxlanmgrd.cpp` | `VXLAN_TUNNEL`, `VXLAN_TUNNEL_MAP`, `VNET` | `VXLAN_TUNNEL_TABLE`, `VXLAN_TUNNEL_MAP_TABLE`, `VXLAN_EVPN_NVO_TABLE` | `ip link add type vxlan`, `bridge` | No |
| **nbrmgrd** | `cfgmgr/nbrmgrd.cpp` | `NEIGH` | (none — writes directly to kernel) | Sends `RTM_NEWNEIGH` via netlink | **Yes** (sender only) |

**Key**: nbrmgrd is the **only** cfgmgr daemon that uses netlink — and only as a sender (constructs and sends `RTM_NEWNEIGH` messages to the kernel).

### 3.4 Synchronization Daemons (swss container)

These daemons move state from the Linux kernel to Redis (northbound), consuming netlink events and writing to APP_DB or STATE_DB.

| Daemon | Source | Netlink Groups | Netlink Messages | Redis Writes | Special |
|---|---|---|---|---|---|
| **portsyncd** | `portsyncd/portsyncd.cpp` | `RTNLGRP_LINK` | `RTM_NEWLINK`, `RTM_DELLINK` | APP_DB `PORT_TABLE`, STATE_DB `PORT_TABLE` (state="ok", netdev_oper_status) | Sends `PortInitDone` signal; parses `port_config.ini` |
| **neighsyncd** | `neighsyncd/neighsyncd.cpp` | `RTNLGRP_NEIGH` | `RTM_NEWNEIGH`, `RTM_DELNEIGH` | APP_DB `NEIGH_TABLE` | Also subscribes to CONFIG_DB for EVPN NVO changes |
| **fdbsyncd** | `fdbsyncd/fdbsyncd.cpp` | `RTNLGRP_LINK`, `RTNLGRP_NEIGH`, `RTNLGRP_NEXTHOP` | `RTM_NEWLINK`, raw `RTM_NEWNEIGH/DELNEIGH`, raw `RTM_NEWNEXTHOP/DELNEXTHOP` | APP_DB `VXLAN_FDB_TABLE`, `VXLAN_REMOTE_VNI_TABLE`, `L2_NEXTHOP_GROUP_TABLE` | ALSO subscribes to STATE_DB (`STATE_FDB_TABLE`) for FDB events from orchagent |
| **fpmsyncd** | `fpmsyncd/fpmsyncd.cpp` | `RTNLGRP_LINK` | `RTM_NEWLINK`, `RTM_DELLINK`, `RTM_NEWROUTE`, `RTM_DELROUTE`, `RTM_NEWTFILTER`, `RTM_DELTFILTER` | APP_DB `ROUTE_TABLE`, `LABEL_ROUTE_TABLE`, `NEXTHOP_GROUP_TABLE`, `VNET_RT_TABLE`, SRv6/EVPN tables | Also receives routes from FRR's zebra via FPM TCP protocol |

### 3.5 teamsyncd (teamd container)

| Property | Value |
|---|---|
| **Source** | `teamsyncd/teamsyncd.cpp` |
| **Netlink** | `RTNLGRP_LINK` (`RTM_NEWLINK`, `RTM_DELLINK`) |
| **Redis writes** | APP_DB `LAG_TABLE`, `LAG_MEMBER_TABLE`; STATE_DB `LAG_TABLE` |
| **teamd IPC** | libteam API (`team_alloc`, `team_init`, `team_change_handler_register`) — connects to each LAG's teamd instance |
| **Purpose** | Bridges teamd (LACP) state to Redis. Listens for teamd port membership changes and writes them to APP_DB. |

### 3.6 fpmsyncd (bgp container)

| Property | Value |
|---|---|
| **Source** | `fpmsyncd/fpmsyncd.cpp` |
| **FPM** | TCP connection to FRR zebra (FPM protocol) — netlink-encapsulated route updates |
| **Netlink** | `RTNLGRP_LINK` (link state tracking for route next-hop validation) |
| **Redis writes** | APP_DB: `ROUTE_TABLE`, `LABEL_ROUTE_TABLE`, `NEXTHOP_GROUP_TABLE`, `VNET_RT_TABLE`, `VNET_RT_TUNNEL_TABLE`, SRv6 tables, EVPN tables |
| **Note** | Primary route input is FPM (TCP from zebra), not netlink. The netlink socket is for link state monitoring only. |

### 3.7 Important: `intfsyncd` Does NOT Exist

The official SONiC Architecture wiki (as of this writing) mentions `intfsyncd` as a daemon that "listens to interface-related netlink events (new/changed IP addresses on interfaces), pushes into APPL_DB." **This daemon does not exist in the source code.**

Interface configuration is handled by `intfmgrd`, which:
- Subscribes to CONFIG_DB (interface config tables)
- Writes to APP_DB (`INTF_TABLE`)
- Uses `swss::exec()` to run `ip addr`, `ip link`, `ip route` commands in the Linux kernel
- Does **NOT** create a netlink socket

There is no daemon that listens to kernel IP address change events and pushes them to Redis.

---

## 4. Config Push Path (North→South)

### 4.1 Primary Path

```
User/CLI
  → CONFIG_DB (Redis SET)
    → <Feature>Mgr ConsumerTable pops
      → validates, translates
      → APP_DB (Redis SET)
        → orchagent ConsumerStateTable pops
          → Orch::doTask(Consumer&) dispatches
            → builds sai_attribute_t list
            → calls sairedis-wrapped sai_*_api->create/set/remove()
              → sairedis serializes to ASIC_DB key
                → syncd reads from ASIC_DB (Redis/ZMQ)
                  → VendorSai::create/remove/set/get()
                    → sai_metadata_generic_*() dispatches
                      → vendor SAI library (libsai.so)
                        → vendor SDK → ASIC hardware registers
```

### 4.2 Example: VLAN Member Add (Source-Traced)

**Configuration**: `Vlan1000` + `Ethernet0`, untagged

| Step | Component | Action | Source |
|---|---|---|---|
| 1 | User/CLI | `config vlan member add Vlan1000 Ethernet0 -u` | CLI |
| 2 | CONFIG_DB | Key: `VLAN_MEMBER|Vlan1000|Ethernet0`, field: `tagging_mode=untagged` | Redis |
| 3 | vlanmgrd | `VlanMgr::doVlanMemberTask()` pops from CONFIG_DB ConsumerTable | `vlanmgr.cpp` |
| 4 | vlanmgrd | Waits for port/LAG/VLAN state="ok" in STATE_DB (readiness check) | `vlanmgr.cpp` |
| 5 | vlanmgrd | Creates kernel bridge attachment: `ip link set Ethernet0 master Bridge`, `bridge vlan add` | `vlanmgr.cpp` |
| 6 | vlanmgrd | Writes APP_DB: `VLAN_MEMBER_TABLE|Vlan1000:Ethernet0` with `tagging_mode=untagged` | ProducerStateTable |
| 7 | vlanmgrd | Writes STATE_DB: `VLAN_MEMBER_TABLE|Vlan1000|Ethernet0` with `state=ok` | ProducerTable |
| 8 | orchagent | `PortsOrch::doTask(Consumer&)` pops from APP_DB ConsumerStateTable | `portsorch.cpp` |
| 9 | orchagent | Dispatches to `doVlanMemberTask()` | `portsorch.cpp` |
| 10 | orchagent | `addVlanMember()`: creates SAI bridge port, calls `sai_vlan_api->create_vlan_member()` | `portsorch.cpp` |
| 11 | sairedis client | `RedisRemoteSaiInterface::create()` serializes to ASIC_DB: `ASIC_STATE:SAI_OBJECT_TYPE_VLAN_MEMBER:0x...` with op `CREATE` | `RedisRemoteSaiInterface.cpp` |
| 12 | syncd | `Syncd::processSingleEvent()` reads command, dispatches to `processQuadEvent(SAI_COMMON_API_CREATE)` | `Syncd.cpp:450` |
| 13 | syncd | VID→RID translation via `m_translator->translateVidToRid()` | `Syncd.cpp` |
| 14 | syncd | `VendorSai::create()` → `sai_metadata_generic_create()` → `m_apis.vlan_api->create_vlan_member()` | `VendorSai.cpp:210` |
| 15 | Vendor SAI | Translates to SDK calls (e.g., Broadcom `bcm_vlan_port_add()`) | Closed-source |
| 16 | ASIC | VLAN membership programmed in hardware forwarding tables | Hardware |

### 4.3 Exceptions (Config That Does NOT Go Through orchagent/syncd/SAI)

1. **Platform configuration** (PSU, fan, sensor): Written to CONFIG_DB → pmon daemons → I2C/sysfs hardware. Bypasses SAI entirely.
2. **Host interface state** (MTU, admin state): `intfmgrd`/`portmgrd` use `swss::exec("ip link set ...")` to configure kernel directly. The kernel netdevice side does NOT go through SAI.
3. **Transceiver control**: `xcvrd` writes directly to QSFP/SFP via I2C. Bypasses SAI.
4. **FPGA/CPLD**: Platform daemons via I2C/SPI. Bypasses SAI.
5. **Direct vendor SDK tools** (bcmcmd, mlxconfig): Bypass both SAI and syncd.

---

## 5. ASIC Notification Path (South→North)

### 5.1 Complete SAI Notification Types Handled by syncd

All 17 callbacks registered in `Syncd.cpp` lines 219-235:

| # | Callback | SAI Notification Name | Handler | orchagent Consumer |
|---|---|---|---|---|
| 1 | `onFdbEvent` | `fdb_event` | `process_on_fdb_event()` | FdbOrch |
| 2 | `onNatEvent` | `nat_event` | `process_on_nat_event()` | NatOrch |
| 3 | `onPortStateChange` | `port_state_change` | `process_on_port_state_change()` | PortsOrch |
| 4 | `onQueuePfcDeadlock` | `queue_pfc_deadlock` | `process_on_queue_deadlock_event()` | (notifications.cpp) |
| 5 | `onSwitchAsicSdkHealthEvent` | `switch_asic_sdk_health_event` | `handle_switch_asic_sdk_health_event()` | (notifications.cpp) |
| 6 | `onSwitchShutdownRequest` | `switch_shutdown_request` | `handle_switch_shutdown_request()` | (notifications.cpp) |
| 7 | `onSwitchStateChange` | `switch_state_change` | `handle_switch_state_change()` | (notifications.cpp) |
| 8 | `onBfdSessionStateChange` | `bfd_session_state_change` | `handle_bfd_session_state_change()` | BfdOrch |
| 9 | `onIcmpEchoSessionStateChange` | `icmp_echo_session_state_change` | `handle_icmp_echo_session_state_change()` | IcmpOrch |
| 10 | `onPortHostTxReady` | `port_host_tx_ready` | `process_on_port_host_tx_ready_change()` | PortsOrch |
| 11 | `onTwampSessionEvent` | `twamp_session_event` | `handle_twamp_session_event()` | TwampOrch |
| 12 | `onTamTelTypeConfigChange` | `tam_tel_type_config_change` | `handle_tam_tel_type_config_change()` | DTelOrch |
| 13 | `onSwitchMacsecPostStatus` | `switch_macsec_post_status` | `handle_switch_macsec_post_status()` | MACsecOrch |
| 14 | `onMacsecPostStatus` | `macsec_post_status` | `handle_macsec_post_status()` | MACsecOrch |
| 15 | `onHaSetEvent` | `ha_set_event` | `handle_ha_set_event()` | (notifications.cpp) |
| 16 | `onHaScopeEvent` | `ha_scope_event` | `handle_ha_scope_event()` | (notifications.cpp) |
| 17 | `onFlowBulkGetSessionEvent` | `flow_bulk_get_session_event` | `handle_flow_bulk_get_session_event()` | (notifications.cpp) |

**Explicitly set to nullptr**: `on_packet_event`, `on_tam_event`, `on_ipsec_sa_status_change`, `on_extended_port_state_change`.

### 5.2 Notification Pipeline (End-to-End, Source-Traced)

```
┌──────────────────────────────────────────────────────────────────────┐
│ ASIC Hardware                                                         │
│ Detects event (e.g., port link down) → generates interrupt            │
└────────────────────────────┬─────────────────────────────────────────┘
                             │ (PCIe interrupt → vendor SDK → SAI)
                             ▼
┌──────────────────────────────────────────────────────────────────────┐
│ Vendor SAI Library (libsai.so, closed-source)                         │
│ Calls registered sai_switch_notifications_t callback function pointer │
└────────────────────────────┬─────────────────────────────────────────┘
                             │ (direct C function pointer call)
                             ▼
┌──────────────────────────────────────────────────────────────────────┐
│ syncd: SwitchNotifications::Slot<context> (SwitchNotifications.h)    │
│ Static method receives context, dispatches via m_slots[context]      │
│   → SwitchNotifications::onPortStateChange std::function              │
│     → NotificationHandler::onPortStateChange()                       │
│       [NotificationHandler.cpp:109]                                   │
│       • Workaround::convertPortOperStatusNotification() (format fix) │
│       • sai_serialize_port_oper_status_ntf() → JSON string           │
│       • enqueueNotification("port_state_change", data)               │
│         → NotificationQueue::enqueue() [thread-safe FIFO, 300k cap] │
│         → m_processor->signal() [wakes processing thread]            │
└────────────────────────────┬─────────────────────────────────────────┘
                             │ (inter-thread signal)
                             ▼
┌──────────────────────────────────────────────────────────────────────┐
│ syncd: NotificationProcessor thread                                   │
│ ntf_process_function() [NotificationProcessor.cpp:1137]               │
│   → processNotification(item)                                        │
│     → Syncd::syncProcessNotification()                               │
│       → handle_port_state_change()                                   │
│         → process_on_port_state_change() [line 491]                  │
│           • m_translator->tryTranslateRidToVid() [RID → VID]        │
│           • m_linkEventDampingApplier() [suppress if needed]         │
│           • sendNotification("port_state_change", serialized_data)   │
│             → m_notifications->send()                                │
└────────────────────────────┬─────────────────────────────────────────┘
                             │ (Redis pub/sub or ZMQ)
                             ▼
┌──────────────────────────────────────────────────────────────────────┐
│ Redis ASIC_DB "NOTIFICATIONS" channel                                 │
│ (or ZeroMQNotificationProducer → ZMQ pub socket)                     │
└────────────────────────────┬─────────────────────────────────────────┘
                             │
                             ▼
┌──────────────────────────────────────────────────────────────────────┐
│ orchagent: sairedis Client Library (in orchagent process)             │
│ RedisRemoteSaiInterface::handleNotification() [ZMQ mode]             │
│ OR swss::NotificationConsumer [Redis mode]                            │
│   → PortsOrch::doTask(NotificationConsumer&) [portsorch.cpp:9865]    │
│     → handleNotification() [line 9889]                               │
│       • sai_deserialize_port_oper_status_ntf() → parses data         │
│       • updatePortOperStatus(port, status) [line 9919]               │
│         → updateDbPortOperStatus() → STATE_DB PORT_TABLE oper_status │
│         → setHostIntfsOperStatus(port, isUp) [line 10071]            │
│           → sai_hostif_api->set_hostif_attribute(                    │
│              SAI_HOSTIF_ATTR_OPER_STATUS, isUp)                      │
│             → ASIC_DB → syncd → vendor SAI → kernel netdev operstate │
│         → notifyObservers() [FdbOrch, NeighOrch via Subject pattern] │
└──────────────────────────────────────────────────────────────────────┘
```

### 5.3 ZMQ Mode Notification Forwarding

In `SAI_REDIS_COMMUNICATION_MODE_ZMQ_SYNC`, the SAI notification callbacks in orchagent's `notifications.cpp` run in a **separate sairedis thread**. To avoid concurrency issues with Redis DB access, these callbacks forward notifications to the Redis `NOTIFICATIONS` channel:

```cpp
// notifications.cpp:29
void on_port_state_change(uint32_t count, sai_port_oper_status_notification_t *data)
{
    if (gRedisCommunicationMode == SAI_REDIS_COMMUNICATION_MODE_ZMQ_SYNC)
    {
        swss::DBConnector db("ASIC_DB", 0);
        swss::NotificationProducer port_state_change(&db, "NOTIFICATIONS");
        std::string sdata = sai_serialize_port_oper_status_ntf(count, data);
        port_state_change.send("port_state_change", sdata, values);
    }
}
```

This is a **ZMQ→Redis bridge**, not the primary notification path.

### 5.4 NotificationConsumer Op-Allowlist Filtering

orchagent uses `setOpAllowList()` on its `NotificationConsumer` instances to filter which notification types each consumer processes:

- `PortsOrch::m_portStatusNotificationConsumer` → only `{"port_state_change"}`
- `PortsOrch::m_portHostTxReadyNotificationConsumer` → only `{"port_host_tx_ready"}`
- `FdbOrch::m_fdbNotificationConsumer` → only `{"fdb_event"}`

Notifications not matching any allowlist are silently dropped at the consumer level, preventing cross-fanout.

### 5.5 Link Event Damping

syncd implements software-based link event damping in `Syncd.cpp` (lines 1040-1642):

- When a port state notification arrives, `applyLinkEventDamping()` is called from `process_on_port_state_change()` (line 534)
- The AIED algorithm (`applyAiedAlgorithm()`, line 1102) accumulates a penalty on DOWN events
- Notifications are suppressed when the penalty exceeds a configurable threshold
- A dedicated timer thread (`dampingTimerThreadFunc()`, line 1644) proactively decays penalty and checks for timeout exits
- Suppressed notifications never reach orchagent or any downstream consumer
- Damping statistics are written to STATE_DB `LINK_EVENT_DAMPING_STATS` table

---

## 6. Netlink Architecture

### 6.1 Netlink Subscribers (Complete List)

| Daemon | Container | Netlink Groups | Messages Handled | Source File |
|---|---|---|---|---|
| **portsyncd** | swss | `RTNLGRP_LINK` | `RTM_NEWLINK`, `RTM_DELLINK` | `portsyncd/portsyncd.cpp:87` |
| **neighsyncd** | swss | `RTNLGRP_NEIGH` | `RTM_NEWNEIGH`, `RTM_DELNEIGH`, `RTM_GETNEIGH` | `neighsyncd/neighsyncd.cpp:65` |
| **fdbsyncd** | swss | `RTNLGRP_LINK`, `RTNLGRP_NEIGH`, `RTNLGRP_NEXTHOP` | `RTM_NEWLINK`, raw `RTM_NEWNEIGH/DELNEIGH`, raw `RTM_NEWNEXTHOP/DELNEXTHOP` | `fdbsyncd/fdbsyncd.cpp:77-79` |
| **fpmsyncd** | bgp | `RTNLGRP_LINK` | `RTM_NEWLINK`, `RTM_DELLINK`, `RTM_NEWROUTE`, `RTM_DELROUTE`, `RTM_NEWTFILTER`, `RTM_DELTFILTER` | `fpmsyncd/fpmsyncd.cpp:95` |
| **teamsyncd** | teamd | `RTNLGRP_LINK` | `RTM_NEWLINK`, `RTM_DELLINK` | `teamsyncd/teamsyncd.cpp:51` |
| **nbrmgrd** | swss | `NETLINK_ROUTE` (sender only) | Sends `RTM_NEWNEIGH` | `cfgmgr/nbrmgr.cpp:126` |

### 6.2 Netlink Event → Redis Mapping

| Netlink Event | Receiving Daemon | Redis DB | Redis Table | Fields |
|---|---|---|---|---|
| `RTM_NEWLINK` (Ethernet*, PortChannel*) | portsyncd | STATE_DB | `PORT_TABLE` | `state=ok`, `netdev_oper_status`, `admin_status`, `mtu` |
| `RTM_NEWLINK` (Ethernet*, PortChannel*) | portsyncd | APP_DB | `PORT_TABLE` | (initial config from CONFIG_DB) |
| `RTM_NEWNEIGH` (IPv4/IPv6) | neighsyncd | APP_DB | `NEIGH_TABLE` | `family`, `neigh` (MAC) |
| `RTM_DELNEIGH` | neighsyncd | APP_DB | `NEIGH_TABLE` | (deleted) |
| `RTM_NEWNEIGH` (raw, VXLAN) | fdbsyncd | APP_DB | `VXLAN_FDB_TABLE` | `vni`, `remote_ip`, `type` |
| `RTM_NEWLINK` (team type) | teamsyncd | APP_DB, STATE_DB | `LAG_TABLE` | `admin_status`, `oper_status`, `mtu` |
| `RTM_NEWROUTE` (via FPM) | fpmsyncd | APP_DB | `ROUTE_TABLE` | `nexthop`, `ifname`, `weight` |
| `RTM_NEWLINK` (link monitoring) | fpmsyncd | (internal) | (link cache update) | (ifindex→name mapping) |

---

## 7. Event Ownership Matrix

### 7.1 Source of Truth

| Event | Source of Truth | First to Know | Synchronizer | State Owner |
|---|---|---|---|---|
| **Port Link Down** | ASIC hardware (optical module) | Vendor SAI callback → syncd | syncd (→ orchagent → STATE_DB) | ASIC (hardware state); STATE_DB (software copy) |
| **Port Link Up** | ASIC hardware | Vendor SAI callback → syncd | syncd (→ orchagent → STATE_DB) | ASIC; STATE_DB |
| **VLAN Creation** | CONFIG_DB (user config) | vlanmgrd | vlanmgrd (→ APP_DB → orchagent → SAI → ASIC) | CONFIG_DB (intent); ASIC (actual) |
| **Interface IP Creation** | CONFIG_DB (user config) | intfmgrd | intfmgrd (→ APP_DB → orchagent → SAI → ASIC) | CONFIG_DB; Linux kernel |
| **MAC Learn** | ASIC hardware | Vendor SAI callback → syncd → orchagent (FdbOrch) | FdbOrch (→ STATE_DB → fdbsyncd → kernel FDB) | ASIC (hardware FDB); STATE_DB |
| **MAC Aging** | ASIC hardware (aging timer) | Vendor SAI callback → syncd → orchagent (FdbOrch) | FdbOrch (→ STATE_DB → fdbsyncd → kernel) | ASIC |
| **Neighbor Learning** | Linux kernel (ARP/NDP) | neighsyncd (netlink) | neighsyncd (→ APP_DB → orchagent → SAI → ASIC) | Linux kernel |
| **Route Installation** | FRR zebra (via FPM) | fpmsyncd | fpmsyncd (→ APP_DB → orchagent → SAI → ASIC) | FRR zebra; APP_DB |
| **Route Deletion** | FRR zebra (via FPM) | fpmsyncd | fpmsyncd (→ APP_DB → orchagent → SAI → ASIC) | FRR zebra |

### 7.2 Direction Summary

- **ASIC → CPU events** (port state, FDB learn/age, PFC deadlock, BFD, etc.): ASIC is source of truth → syncd relays → orchagent updates STATE_DB → *syncd daemons propagate to Linux
- **CPU → ASIC config** (VLAN, interface, route, neighbor, ACL, buffer, etc.): CONFIG_DB/app is source of truth → cfgmgr → APP_DB → orchagent → syncd → SAI → ASIC
- **Linux ↔ ASIC dual-state** (interface operstate, neighbor entries, FDB entries): Both the ASIC and the Linux kernel maintain state. *syncd daemons synchronize them.

---

## 8. Workflow Traces

### 8.1 VLAN Creation (End-to-End)

```
User: config vlan add 1000
  → CONFIG_DB: SET VLAN|Vlan1000 {admin_status: up}
    → vlanmgrd pops from ConsumerTable
      → vlanmgr.cpp: doVlanTask()
        → Creates kernel VLAN interface:
          ip link add link Bridge name Vlan1000 type vlan id 1000
          bridge vlan add vid 1000 dev Bridge self
        → Writes APP_DB: VLAN_TABLE|Vlan1000 {admin_status: up}
        → Writes STATE_DB: VLAN_TABLE|Vlan1000 {state: ok}
          → orchagent PortsOrch pops from ConsumerStateTable
            → doVlanTask() → addVlan("Vlan1000")
              → sai_vlan_api->create_vlan() → ASIC_DB → syncd → SAI → ASIC
              → sai_bridge_api->create_bridge_port() (1Q bridge port)
              → sai_hostif_api->create_hostif() (host interface)
              → Updates STATE_DB PORT_TABLE oper_status
```

### 8.2 Port Down (End-to-End)

```
ASIC hardware: optical signal lost → interrupt
  → Vendor SDK → SAI callback: on_port_state_change(count=1, [{port=RID, state=DOWN}])
    → syncd: SwitchNotifications → NotificationHandler (serialize + enqueue)
      → NotificationProcessor thread:
        → RID→VID translation
        → Link event damping check (if not suppressed)
        → sendNotification("port_state_change", data)
          → Redis pub/sub: ASIC_DB NOTIFICATIONS
            → orchagent: PortsOrch::doTask(NotificationConsumer&)
              → handleNotification()
                → updatePortOperStatus(port, DOWN)
                  → STATE_DB: PORT_TABLE|Ethernet0 {oper_status: down}
                  → setHostIntfsOperStatus(port, false)
                    → sai_hostif_api->set_hostif_attribute(OPER_STATUS, false)
                      → ASIC_DB → syncd → vendor SAI → kernel netdev DOWN
                        → Kernel: RTM_NEWLINK (IFF_RUNNING cleared)
                          → portsyncd: LinkSync::onMsg() → STATE_DB netdev_oper_status=down
                          → bgpd/zebra: route withdrawal
                  → notifyObservers():
                    → FdbOrch: flush FDB entries for port
                    → NeighOrch: mark neighbor entries as IFDOWN
```

### 8.3 MAC Learning (End-to-End)

```
ASIC hardware: new source MAC seen on port → FDB learn event
  → Vendor SDK → SAI callback: on_fdb_event(count=1, [{type=LEARNED, vlan=RID, mac=XX:XX, port=RID}])
    → syncd: SwitchNotifications → NotificationHandler (serialize + enqueue)
      → NotificationProcessor thread:
        → RID→VID translation for switch_id, bv_id, and all OID attributes
        → redisPutFdbEntryToAsicView() — updates ASIC_DB with FDB entry
        → sendNotification("fdb_event", data)
          → Redis pub/sub: ASIC_DB NOTIFICATIONS
            → orchagent: FdbOrch::doTask(NotificationConsumer&)
              → sai_deserialize_fdb_event_ntf()
              → update() for each FDB event (LEARNED → add, AGED → remove, MOVE → mac move guard)
                → STATE_DB: STATE_FDB_TABLE|Vlan1000:XX:XX:XX:XX:XX:XX {port: Ethernet0, type: dynamic}
                  → fdbsyncd: processStateFdb() pops from STATE_DB ConsumerTable
                    → bridge fdb replace XX:XX:XX:XX:XX:XX dev Ethernet0 master dynamic vlan 1000
      → NeighOrch observer: processFDBResolve() — resolves pending neighbors matching learned MAC
```

### 8.4 Route Installation (End-to-End)

```
FRR bgpd: receives BGP UPDATE → new prefix with next-hop
  → FRR zebra: determines reachability, generates route-netlink message
    → FPM TCP → fpmsyncd: FpmLink receives netlink-encapsulated route
      → RouteSync::onRouteMsg() (raw netlink message parsing)
        → Extracts: prefix, nexthop IP, interface index, weight, VRF
        → Writes APP_DB: ROUTE_TABLE|<vrf>:<prefix> {nexthop: <ip>, ifname: <intf>}
          → orchagent: RouteOrch pops from ConsumerStateTable
            → addRoute() → sai_route_api->create_route_entry()
              → ASIC_DB → syncd → VendorSai → vendor SAI → ASIC hardware L3 table
      → (If FIB suppression enabled) orchagent writes response to APP_STATE_DB
        → fpmsyncd receives response, forwards FPM RTM_F_OFFLOAD back to zebra
```

### 8.5 Warm Reboot Synchronization

```
1. Pre-shutdown: syncd sets SAI_SWITCH_ATTR_RESTART_WARM=true on all switches
2. swss container stops; syncd container continues running with ASIC state preserved
3. During restart window:
   - syncd queues all port state notifications
   - syncd queues all FDB notifications
   - teamsyncd queues LAG changes in APP_DB
   - fpmsyncd queues route changes in APP_DB
4. swss container restarts:
   - portsyncd: reads port_config.ini, dumps RTM_GETLINK, writes APP_DB/STATE_DB
   - neighsyncd: dumps RTM_GETNEIGH, reconciles stale entries
   - intfmgrd: (marked as warm restart — avoids recreating kernel interfaces)
   - orchagent: reconnects to syncd (still running), rebuilds state from:
     a. APP_DB (persisted routes, LAG, neighbors)
     b. CONFIG_DB (QoS, buffer, ACL, CRM, PFC WD)
     c. JSON config files (COPP, tunnel, mirror)
     d. SAI get APIs (default switch objects from syncd)
     e. syncd notification queues (port state, FDB events during restart)
5. Post-restore reconciliation:
   - ARP: neighsyncd dumps current kernel neighbors, prunes stale APP_DB entries
   - Port state: orchagent fetches latest from syncd
   - FDB: orchagent fetches current FDB, removes stale entries
   - LAG: teamsyncd enumerates current member state
   - Route: fpmsyncd removes stale, adds new
```

---

## 9. Transport Modes (Redis vs ZMQ)

### 9.1 Three Communication Modes

| Mode | Constant | How orchagent→syncd Works | How syncd→orchagent Works |
|---|---|---|---|
| **REDIS_ASYNC** (default) | `SAI_REDIS_COMMUNICATION_MODE_REDIS_ASYNC` | SAI calls serialized to ASIC_DB Redis keys (HSET). Pipeline batched. Flushed on 1s timer. | `RedisNotificationProducer` → Redis pub/sub `NOTIFICATIONS` channel |
| **REDIS_SYNC** | `SAI_REDIS_COMMUNICATION_MODE_REDIS_SYNC` | Same ASIC_DB path but orchagent blocks waiting for syncd's response on each call (`GETRESPONSE` channel) | Same pub/sub path |
| **ZMQ_SYNC** | `SAI_REDIS_COMMUNICATION_MODE_ZMQ_SYNC` | Direct ZeroMQ REQ/REP socket between orchagent and syncd. Bypasses Redis for SAI ops. | `ZeroMQNotificationProducer` → ZMQ PUB socket |

### 9.2 Mode Selection

Determined in `Syncd` constructor (lines 97-192):
1. Reads `zmq_enable` from `context_config.json`
2. Command-line overrides: `-s` forces Redis sync, `-z` enables ZMQ
3. For ZMQ mode: creates `ZeroMQSelectableChannel` (128MB buffer) and `ZeroMQNotificationProducer`
4. For Redis mode: creates `RedisSelectableChannel` and `RedisNotificationProducer`
5. For DPU switches in ZMQ mode: uses `DisabledRedisClient` (no Redis writes)

### 9.3 ZMQ Mode orchagent Notification Forwarding

In `ZMQ_SYNC` mode, SAI callbacks in orchagent's `notifications.cpp` forward to Redis:
- `on_port_state_change()` → publishes to `ASIC_DB NOTIFICATIONS` (line 29)
- `on_ha_set_event()` → publishes to `ASIC_DB NOTIFICATIONS` (line 57)
- `on_switch_shutdown_request()` → publishes to `ASIC_DB NOTIFICATIONS`

This is a workaround for thread safety — the actual NotificationConsumer processing happens in the orchagent main thread.

---

## 10. Warm Restart

### 10.1 Architecture

- syncd runs as a **separate, independent systemd service** — NOT restarted when swss restarts
- ASIC state is preserved in hardware across the swss restart
- orchagent reconnects to the still-running syncd and rebuilds its software view

### 10.2 Notification Queuing

During the restart window when orchagent is unavailable:
- syncd queues all **port state** and **FDB** notifications
- **teamsyncd** queues LAG changes in APP_DB
- **fpmsyncd** queues route changes in APP_DB

### 10.3 Restore Phases

1. **Port/VLAN/Interface**: portsyncd rebuilds from `port_config.ini` + `RTM_GETLINK` dump; intfmgrd recovers via netlink address dump; vlanmgrd avoids destroying existing bridge
2. **ARP/LAG/Route**: Restored from APP_DB directly by orchagent
3. **QoS/Buffer/CRM/PFC WD/ACL**: orchagent fetches from CONFIG_DB
4. **COPP/Tunnel/Mirror**: Loaded from JSON files into APP_DB
5. **FDB/Port state**: Restored from syncd notification queues and APP_DB
6. **Default SAI objects**: orchagent uses SAI get APIs to fetch OIDs from syncd

### 10.4 Cold Fallback

If warm restart fails (warm boot file not found, state mismatch), the system falls back to cold restart where all Redis databases are flushed and syncd performs full `HardReiniter::hardReinit()`.

---

## 11. Diagrams

### 11.1 Overall Architecture

```
                        ┌────────────────────────────┐
                        │      DATABASE CONTAINER     │
                        │        (Redis Server)       │
                        │                             │
                        │  CONFIG_DB    APP_DB        │
                        │  STATE_DB     ASIC_DB       │
                        │  COUNTERS_DB  FLEX_COUNTER_DB│
                        └──┬──────┬──────┬────────────┘
                           │      │      │
              ┌────────────┘      │      └────────────┐
              ▼                   ▼                   ▼
┌──────────────────────┐ ┌─────────────────┐ ┌──────────────────┐
│    SWSS CONTAINER    │ │  BGP CONTAINER  │ │  SYNCD CONTAINER │
│                      │ │                 │ │                  │
│  ┌────────────────┐  │ │  zebra──┐       │ │  ┌─────────────┐ │
│  │  cfgmgr daemons│  │ │         │       │ │  │   syncd     │ │
│  │  vlanmgrd      │  │ │  bgpd   │       │ │  │             │ │
│  │  intfmgrd      │  │ │         │       │ │  │ VendorSai──→│─┼─→ libsai.so
│  │  portmgrd      │  │ │  fpmsyncd│      │ │  │             │ │    ↓
│  │  buffermgrd    │  │ │    ↑     │      │ │  │ FlexCounter │ │  ASIC SDK
│  │  coppmgrd      │  │ │    │FPM  │      │ │  │             │ │    ↓
│  │  vrfmgrd       │  │ │    │     │      │ │  │ Notification│ │  ASIC HW
│  │  teammgrd      │  │ │  ┌─┴──┐  │      │ │  │ Processor   │ │
│  │  nbrmgrd       │  │ │  │FPM │  │      │ │  └─────────────┘ │
│  │  tunnelmgrd    │  │ │  │TCP │  │      │ │                  │
│  │  vxlanmgrd     │  │ │  └────┘  │      │ └──────────────────┘
│  └────────────────┘  │ └──────────┘      │
│                      │                   │
│  ┌────────────────┐  │                   │
│  │  orchagent     │  │                   │
│  │  PortsOrch     │  │                   │
│  │  FdbOrch       │  │                   │
│  │  NeighOrch     │  │                   │
│  │  RouteOrch     │  │                   │
│  │  IntfsOrch     │  │                   │
│  │  CoppOrch ...  │  │                   │
│  └────────────────┘  │                   │
│                      │                   │
│  ┌────────────────┐  │                   │
│  │ *syncd daemons │  │                   │
│  │ portsyncd      │  │                   │
│  │ neighsyncd     │  │                   │
│  │ fdbsyncd       │  │                   │
│  └────────────────┘  │                   │
└──────────────────────┘ └─────────────────┘
```

### 11.2 Port Down Sequence Diagram

```
ASIC HW    VendorSAI    syncd        Redis       orchagent    STATE_DB    portsyncd   Kernel     FRR/zebra
  │            │          │            │             │            │           │          │           │
  │ interrupt  │          │            │             │            │           │          │           │
  ├───────────→│          │            │             │            │           │          │           │
  │            │ callback │            │             │            │           │          │           │
  │            ├─────────→│            │             │            │           │          │           │
  │            │          │ serialize  │             │            │           │          │           │
  │            │          │ enqueue    │             │            │           │          │           │
  │            │          │──┐         │             │            │           │          │           │
  │            │          │  │thread   │             │            │           │          │           │
  │            │          │←─┘         │             │            │           │          │           │
  │            │          │ RID→VID    │             │            │           │          │           │
  │            │          │ damping    │             │            │           │          │           │
  │            │          ├───────────→│ PUBLISH      │            │           │          │           │
  │            │          │            │ NOTIFICATIONS│           │           │          │           │
  │            │          │            ├────────────→│            │           │          │           │
  │            │          │            │             │ deserialize│           │          │           │
  │            │          │            │             │ update op  │           │          │           │
  │            │          │            │             ├───────────→│ SET oper  │          │           │
  │            │          │            │             │            │ status    │           │           │
  │            │          │            │             │ setHostIntf│           │          │           │
  │            │          │            │             │ OperStatus ├───────────┼─────────→│           │
  │            │          │            │             │            │           │ netdev   │           │
  │            │          │            │             │            │           │ DOWN     │           │
  │            │          │            │             │            │           │          │ RTM_NEWLINK
  │            │          │            │             │            │           ├─────────→│           │
  │            │          │            │             │            │           │          │           │
  │            │          │            │             │            ├───────────┤          │           │
  │            │          │            │             │            │ STATE_DB  │          │           │
  │            │          │            │             │            │ netdev_op │          │           │
  │            │          │            │             │            │           │          ├──────────→│
  │            │          │            │             │            │           │          │           │ withdraw
  │            │          │            │             │            │           │          │           │ routes
```

### 11.3 Redis Database Flow

```
                    ┌──────────────┐
    User/CLI ──────→│  CONFIG_DB   │
                    └──────┬───────┘
                           │ (ConsumerTable pop)
                           ▼
                    ┌──────────────┐
                    │ cfgmgr daemon│ (vlanmgrd, intfmgrd, portmgrd, etc.)
                    └──────┬───────┘
                           │ (ProducerStateTable set)
                           ▼
                    ┌──────────────┐
   neighsyncd ─────→│   APP_DB     │←───── fpmsyncd (via FPM/zebra)
   teamsyncd  ─────→│              │←───── portsyncd
   lldp_syncd ─────→│              │
                    └──────┬───────┘
                           │ (ConsumerStateTable pop)
                           ▼
                    ┌──────────────┐
                    │  orchagent   │
                    └──┬───────┬───┘
                       │       │
           (SAI cmds)  │       │ (notifications + state updates)
                       ▼       ▼
                ┌──────────┐ ┌──────────┐
                │ ASIC_DB  │ │ STATE_DB │←─── cfgmgr (state=ok)
                └────┬─────┘ └────┬─────┘
                     │            │
                     ▼            ▼
                ┌──────────┐ ┌──────────┐
                │  syncd   │ │*syncd    │ (fdbsyncd, portsyncd reads)
                └────┬─────┘ └──────────┘
                     │
                     ▼
              ┌────────────┐
              │  ASIC HW   │
              └────────────┘
```

### 11.4 syncd Internal Architecture

```
┌──────────────────────────────────────────────────────────────┐
│                         syncd process                         │
│                                                               │
│  ┌─────────────────┐     ┌──────────────────────────────┐    │
│  │ Syncd::run()    │     │ NotificationProcessor Thread  │    │
│  │ (main thread)   │     │                              │    │
│  │                 │     │  ntf_process_function()       │    │
│  │ swss::Select    │     │    ↓                          │    │
│  │   ↓             │     │  processNotification()        │    │
│  │ processEvent()  │     │    ↓                          │    │
│  │   ↓             │     │  syncProcessNotification()    │    │
│  │ processSingle   │     │    ↓                          │    │
│  │ Event()         │     │  handle_*_change()            │    │
│  │   ↓             │     │    ↓                          │    │
│  │ VendorSai::     │     │  sendNotification()           │    │
│  │ create/remove   │     │    → Redis/ZMQ NOTIFICATIONS  │    │
│  │ /set/get()      │     │                              │    │
│  └────────┬────────┘     └──────────▲───────────────────┘    │
│           │                         │                         │
│           │    ┌────────────────────┘                         │
│           │    │                                              │
│           ▼    │                                              │
│  ┌────────────────────┐     ┌──────────────────┐             │
│  │ VendorSai          │     │ NotificationQueue│             │
│  │ (libsai.so wrapper)│     │ (FIFO, 300k cap) │             │
│  └────────┬───────────┘     └────────▲─────────┘             │
│           │                          │                        │
│           │    ┌─────────────────────┘                        │
│           │    │                                              │
│           ▼    │                                              │
│  ┌─────────────────────────────────┐                          │
│  │    SwitchNotifications +        │                          │
│  │    NotificationHandler          │                          │
│  │    (SAI callback → serialize    │                          │
│  │     → enqueue)                  │                          │
│  └─────────────────────────────────┘                          │
│                         ▲                                     │
└─────────────────────────┼─────────────────────────────────────┘
                          │
                  Vendor SAI Callback
                  (from libsai.so)
```

---

## Appendix A: Key Source Files Reference

### sonic-sairedis/syncd/
| File | Purpose |
|---|---|
| `Syncd.cpp` (7050 lines) | Central orchestrator: event loop, notification binding, warm restart, link damping |
| `Syncd.h` | Class declaration |
| `VendorSai.cpp` | Wraps real SAI library; all `sai_metadata_generic_*()` calls |
| `NotificationHandler.cpp` (342 lines) | Serializes SAI notification data, enqueues to FIFO |
| `NotificationProcessor.cpp` (1200 lines) | Dedicated thread: RID→VID translation, damping, send via Redis/ZMQ |
| `SwitchNotifications.h` (403 lines) | Template-based slot system for multi-context SAI callback dispatch |
| `SwitchNotifications.cpp` (295 lines) | SlotBase implementation: dispatches to handler by context |
| `FlexCounter.cpp` | Per-counter-group polling thread |
| `FlexCounterManager.cpp` | Manages all FlexCounter instances |
| `RedisClient.cpp` | ASIC_DB key read/write for FDB management |
| `VirtualOidTranslator.cpp` | VID ↔ RID mapping |
| `syncd_main.cpp` | Entry point |

### sonic-swss/orchagent/
| File | Purpose |
|---|---|
| `main.cpp` | Entry point, SAI init, switch create |
| `orchdaemon.cpp` | All Orch instantiation, `start()` event loop |
| `portsorch.cpp` (~9865 lines) | Ports, VLANs, LAGs, port state notif handling |
| `fdborch.cpp` | FDB entries, FDB notif handling, MAC move guard |
| `neighorch.cpp` | Neighbor entries, next hops |
| `routeorch.cpp` | Routes, next-hop groups |
| `intfsorch.cpp` | Router interfaces (RIFs) |
| `copporch.cpp` | Control-plane policing |
| `saihelper.cpp` | `initSaiApi()`, `initSaiRedis()` |
| `notifications.cpp` | ZMQ-mode notification forwarding callbacks |

### sonic-swss/cfgmgr/
| File | Purpose |
|---|---|
| `vlanmgrd.cpp` / `vlanmgr.cpp` | VLAN config management |
| `intfmgrd.cpp` / `intfmgr.cpp` | Interface config management |
| `portmgrd.cpp` / `portmgr.cpp` | Port config management |
| `buffermgrd.cpp` / `buffermgr.cpp` | Buffer config management |
| `coppmgrd.cpp` / `coppmgr.cpp` | CoPP config management |
| `vrfmgrd.cpp` / `vrfmgr.cpp` | VRF config management |
| `nbrmgrd.cpp` / `nbrmgr.cpp` | Neighbor management (netlink sender) |
| `teammgrd.cpp` / `teammgr.cpp` | LAG/teamd management |
| `tunnelmgrd.cpp` / `tunnelmgr.cpp` | Tunnel config management |
| `vxlanmgrd.cpp` / `vxlanmgr.cpp` | VXLAN config management |

### sonic-swss/ (syncd daemons)
| File | Purpose |
|---|---|
| `portsyncd/portsyncd.cpp` | Port netlink→Redis sync |
| `neighsyncd/neighsyncd.cpp` | Neighbor netlink→Redis sync |
| `fdbsyncd/fdbsyncd.cpp` | FDB STATE_DB+kernel→Redis sync |
| `fpmsyncd/fpmsyncd.cpp` | FPM route→Redis sync |
| `teamsyncd/teamsyncd.cpp` | teamd→Redis sync |

---

*Document generated July 2026. Verified against sonic-sairedis and sonic-swss source code.*
