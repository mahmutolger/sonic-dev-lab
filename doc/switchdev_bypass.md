# SONiC Switchdev Bypass — Architecture Plan

## TL;DR

Remove APP_DB, orchagent, ASIC_DB, syncd, and SAI from the data path. Each `xxxmgrd` daemon already writes to the Linux kernel (netlink, `ip`, `bridge`, `tc`). The kernel's **switchdev** subsystem programs the ASIC directly.

```
BEFORE:  CONFIG_DB → mgrd → APP_DB → orchagent → ASIC_DB → syncd → SAI → ASIC
AFTER:   CONFIG_DB → mgrd → Linux kernel → switchdev → ASIC
                              ↑
                     netlink events from hardware
                              │
                     portsyncd, neighsyncd, fdbsyncd (already netlink-based)
```

---

## 1. What Already Works (No Changes Needed)

### 1.1 Netlink-Based State Sync Daemons

These daemons already listen to kernel netlink — they work **identically** with or without orchagent:

| Daemon | Netlink Source | Redis Output | Status |
|---|---|---|---|
| **portsyncd** | `RTNLGRP_LINK` (`RTM_NEWLINK`) | STATE_DB `PORT_TABLE` | ✅ Verified working 2026-07-25 |
| **neighsyncd** | `RTNLGRP_NEIGH` (`RTM_NEWNEIGH`) | APP_DB `NEIGH_TABLE` | ✅ Netlink-native |
| **fdbsyncd** | `RTNLGRP_NEIGH`, `RTNLGRP_NEXTHOP` | APP_DB `VXLAN_FDB_TABLE` | ✅ Netlink-native |
| **fpmsyncd** | FPM TCP (FRR zebra), `RTNLGRP_LINK` | APP_DB `ROUTE_TABLE` | ✅ FPM-native |
| **teamsyncd** | `RTNLGRP_LINK`, libteam API | APP_DB `LAG_TABLE` | ✅ Netlink-native |

### 1.2 Daemons That Already Bypass APP_DB Entirely

These daemons **never write to APP_DB** — they already talk directly to the kernel or external processes:

| Daemon | Mechanism | What It Does |
|---|---|---|
| **nbrmgrd** | Netlink `RTM_NEWNEIGH` | Static ARP/NDP entries → kernel neighbor table |
| **stpmgrd** | Unix socket → stpd | STP config → stpd (which does PF_PACKET + `bridge link`) |
| **macsecmgrd** | Unix socket → wpa_supplicant | MACsec keys/ciphers → wpa_supplicant with `-Dmacsec_linux` |

These are already **switchdev-compatible with zero changes**.

### 1.3 Mgrds That Already Configure the Linux Kernel

Every mgrd daemon already has kernel configuration code — it's half the work they do:

| Daemon | Kernel Operation | Command Used |
|---|---|---|
| **vlanmgrd** | Create VLAN interface, add bridge port, set VLAN membership | `ip link add link Bridge name VlanX type vlan id X`, `bridge vlan add`, `ip link set master Bridge` |
| **intfmgrd** | Configure IP addresses, routes, link state | `ip addr add/del`, `ip link set up/down`, `ip route` |
| **portmgrd** | Set MTU, admin state | `ip link set mtu X`, `ip link set up/down` |
| **vrfmgrd** | Create VRF device | `ip link add type vrf table X` |
| **tunnelmgrd** | Create tunnel interfaces, routes | `ip tunnel add`, `ip route` |
| **vxlanmgrd** | Create VXLAN interfaces, bridge FDB | `ip link add type vxlan`, `bridge fdb` |
| **nbrmgrd** | Static neighbor entries | `RTM_NEWNEIGH` via netlink (sender) |
| **teammgrd** | Spawn teamd for LAG | teamd + teamdctl |
| **stpmgrd** | STP state via bridge | `bridge link set dev X state Y` (or via stpd IPC) |

---

## 2. What Gets Removed (Bypassed Entirely)

| Component | Container | Role | Why Removable |
|---|---|---|---|
| **APP_DB** | database (Redis DB 0) | Intent queue between mgrds and orchagent | mgrds write directly to kernel instead |
| **orchagent** | swss | 50+ Orch classes, SAI translation | Kernel's switchdev replaces SAI |
| **ASIC_DB** | database (Redis DB 1) | Serialized SAI objects | No SAI → no ASIC_DB |
| **syncd** | syncd | SAI-to-ASIC bridge | Kernel switchdev drivers talk directly to ASIC |
| **saiplayer** | syncd | SAI diagnostic tool | Obsolete |
| **saidump** | syncd | Redis ASIC_DB dump tool | Obsolete |
| **FlexCounter** | syncd | SAI counter polling | Replaced by `ethtool -S` + `tc -s` |
| **libsaivs.so** | syncd | Virtual switch simulation | Replaced by kernel switchdev in software mode |
| **Counter DB** (or modified) | database | Polled ASIC counters | Could be populated from `/sys/class/net/*/statistics/` |

---

## 3. What Changes (Per-Daemon Breakdown)

Each mgrd currently follows this pattern:

```cpp
// Current: dual-write pattern
void VlanMgr::doVlanTask() {
    // Step 1: Configure Linux kernel
    exec("ip link add link Bridge name Vlan100 type vlan id 100", ...);
    exec("bridge vlan add vid 100 dev Bridge self", ...);
    
    // Step 2: Write to APP_DB for orchagent
    m_appVlanTable.set("Vlan100", { {"admin_status", "up"} });
    
    // Step 3: Write to STATE_DB for state tracking
    m_stateVlanTable.set("Vlan100", { {"state", "ok"} });
}
```

**The change**: Remove Step 2. Keep Step 1 and Step 3.

### 3.1 Per-Daemon Change Summary

#### vlanmgrd — VLAN Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `VLAN_TABLE`, `VLAN_MEMBER_TABLE`, `FDB_TABLE` |
| **Keep** | Kernel: `ip link`, `bridge vlan`, `bridge fdb` |
| **Keep** | STATE_DB: `VLAN_TABLE`, `VLAN_MEMBER_TABLE` (state tracking) |
| **Add** | `STP_VLAN_TABLE` logic currently in orchagent → move to vlanmgrd/stpmgrd |
| **Risk** | Low. Kernel bridge VLAN is well-tested upstream. |

#### intfmgrd — Interface Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `INTF_TABLE`, `SAG_TABLE` |
| **Keep** | Kernel: `ip addr add/del`, `ip link set`, `ip route` |
| **Keep** | STATE_DB: `INTERFACE_TABLE` |
| **Risk** | Low. `ip addr` is universal. |

#### portmgrd — Port Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `PORT_TABLE` (admin state, MTU, speed, FEC, autoneg) |
| **Keep** | Kernel: `ip link set mtu`, `ethtool -s speed/autoneg/fec` |
| **Keep** | STATE_DB: port state (already handled by portsyncd) |
| **Add** | Speed/FEC/autoneg via `ethtool` instead of APP_DB fields |
| **Risk** | Low. ethtool is universal. |

#### stpmgrd — STP Management

| Change | Description |
|---|---|
| **Remove** | **NOTHING** — stpmgrd already writes zero APP_DB entries! It talks to stpd via Unix socket (`/var/run/stpipc.sock`) |
| **Keep** | stpd BPDU engine (PF_PACKET sockets) — unchanged |
| **Keep** | stpd already enforces port state via `bridge link set` through kernel |
| **Add** | (Optional) Have stpd set bridge STP state via netlink `IFLA_BRPORT_STATE` instead of PF_PACKET TX for BPDUs |
| **Risk** | Low. stpmgrd already bypasses APP_DB and orchagent entirely. |

#### buffermgrd — Buffer Management (HIGH COMPLEXITY)

**Why it's hard:**

buffermgrd doesn't just set a few buffer sizes — it implements a **physics-based shared buffer allocation model** that the Linux kernel has no equivalent for.

**What buffermgrd actually does:**

1. **PG Profile Lookup**: Reads a CSV file mapping `(port_speed, cable_length)` → `(size, xon, xoff, threshold, xon_offset)`. This is vendor-specific and calibrated to real hardware behavior.

2. **Headroom Calculation** (`buffer_headroom_vs.lua`): Uses **actual physics** to calculate lossless buffer requirements:
   ```
   propagation_delay = port_mtu + bytes_on_cable + 2×bytes_on_gearbox 
                       + mac_phy_delay + peer_response_time + kb_on_tile
   
   xoff = lossless_mtu + propagation_delay × cell_occupancy
   xon  = pipeline_latency (doubled for 8-lane ports)
   headroom = xoff + xon + speed_overhead  (or just xon if SHP enabled)
   ```
   This uses: speed of light (198,000,000 m/s), IEEE 802.3 pause quanta, ASIC cell size, pipeline latency, MAC/PHY delay, gearbox delay, and worst-case cell occupancy factors.

3. **Shared Buffer Pool Calculation** (`buffer_pool_vs.lua`): A complex Lua script running inside Redis that:
   - Counts all PGs and queues across all ports
   - Calculates `accumulative_occupied_buffer` = sum of all profile sizes × profile reference counts
   - Computes shared headroom pool (SHP) with over-subscription ratios
   - Adds private headroom (10 KB per lossless port)
   - Adds management PG, egress mirror, and modification descriptors overhead
   - Splits remaining `mmu_size - occupied` across ingress/egress pools
   - **Runs atomically inside Redis to avoid race conditions during warm restart**

4. **Dynamic Mode**: Can recalculate everything when port speed, cable length, or PFC configuration changes.

5. **6 APP_DB tables** produced:
   - `BUFFER_POOL_TABLE` — total pool sizes (ingress_lossless, ingress_lossy, egress_lossy)
   - `BUFFER_PROFILE_TABLE` — per-profile (size, xon, xoff, xon_offset, dynamic_th)
   - `BUFFER_PG_TABLE` — per-port priority group → profile binding
   - `BUFFER_QUEUE_TABLE` — per-port egress queue → profile binding
   - `BUFFER_PORT_INGRESS_PROFILE_LIST_TABLE` — per-port ingress profile list
   - `BUFFER_PORT_EGRESS_PROFILE_LIST_TABLE` — per-port egress profile list

6. **In orchagent** (`BufferOrch`): These tables become:
   - `sai_buffer_api->create_buffer_pool()` — pools with size, type (ingress/egress), threshold mode
   - `sai_buffer_api->create_buffer_profile()` — profiles with pool binding, size, xon, xoff, xon_offset, dynamic_th
   - `sai_buffer_api->set_buffer_port_attribute()` — map PGs/queues to profiles
   - `sai_queue_api->set_queues_attribute()` — egress queue buffer configuration

**Why the Linux kernel can't do this:**

| SAI Buffer Concept | Nearest Linux Equivalent | Gap |
|---|---|---|
| **Buffer pool** (shared across ports) | `devlink-sb` (shared buffer) | devlink-sb can describe pools but can't auto-calculate sizes from speed/cable physics |
| **Priority Group** (ingress per-port) | None | Linux has no PG concept — packets sit in ring buffers, no per-priority headroom |
| **Lossless behavior** (PFC) | `ethtool -a` (pause frames) | PFC pause is a binary on/off; SAI PG has per-priority xon/xoff watermarks, dynamic threshold, shared headroom |
| **Dynamic threshold** | None | SAI supports `SAI_BUFFER_PROFILE_ATTR_DYNAMIC_TH` — buffer sharing is α-based; Linux has no equivalent |
| **Headroom calculation** | None | Kernel has no buffer headroom model — it's entirely ASIC-specific physics |
| **Warm restart atomic update** | N/A | Lua scripts run inside Redis to avoid partial updates during warm restart; kernel has no equivalent atomic mechanism |
| **XON/XOFF watermarks** | `ethtool -g` (ring params) | rx/tx ring size is a blunt tool — no per-priority watermark with cable-length-based headroom |

**Suggested Solutions:**

| Approach | Description | Effort | Completeness |
|---|---|---|---|
| **A. devlink-sb** | Use kernel's `devlink-sb` API (`devlink sb pool set`, `devlink sb port pool set`, `devlink sb tc bind`) to configure shared buffer pools and bind them to traffic classes. | Medium | ~40% — covers pool/TC binding, but no PG model, no auto-calculation, no xon/xoff |
| **B. Port buffermgrd's LUA to a standalone daemon** | Remove APP_DB writes but keep the headroom calculation logic. The daemon calculates PG/queue sizes using the same physics formulas, then writes them via `devlink-sb` or direct sysfs. | High | ~70% — keeps the physics but needs a new kernel API consumer |
| **C. Vendor switchdev driver handles it** | Trust the switchdev driver to implement reasonable default buffer configuration. Most switchdev drivers (mlxsw, bnxt_en) already configure buffers internally. Disable buffermgrd entirely. | Low | ~50% — loses per-port cable-length-based tuning, but works for most deployments |
| **D. Hybrid: keep buffermgrd, change its output target** | Instead of `BufferMgr → APP_DB → BufferOrch → SAI → ASIC`, change to `BufferMgr → devlink-sb / vendor-specific sysfs → switchdev driver`. The physics stays; only the output mechanism changes. | High | ~80% — best option for full feature parity |

**Recommendation**: Start with **Approach C** (trust switchdev defaults) for Phase 1-3, then implement **Approach D** if buffer tuning is needed in production. Most SONiC deployments use buffermgrd's static mode with platform-specific lookup tables — these tables could be ported to a simple script that writes to `devlink-sb` on boot.

---

#### coppmgrd — Control Plane Policing (HIGH COMPLEXITY)

**Why it's hard:**

CoPP in SONiC implements **hardware-level packet trapping with per-trap-type policers** — a model fundamentally different from Linux's software-based packet filtering.

**What coppmgrd actually does:**

1. **Trap ID Management**: Maps human-readable trap names to numeric SAI trap IDs. SONiC defines ~50+ trap types:
   - `bgp`, `bgpv6`, `ospf`, `ospfv6`, `lacp`, `lldp`, `stp`, `pvrst`, `arp`, `dhcp`, `dhcpv6`, `icmp`, `snmp`, `ssh`, `ntp`, `tacacs`, `radius`, `sflow`, `sample_packet`, `ip2me`, `nat`, `udld`, `bfd`, `bfdv6`, `vrrp`, `vrrpv6`, `src_nat_miss`, `dest_nat_miss`, etc.

2. **Trap Group Configuration**: Each trap group has:
   - **Queue** — which CPU queue the trapped packets land in
   - **Policer** — CIR (Committed Info Rate), CBS (Committed Burst Size), PIR (Peak Info Rate), PBS (Peak Burst Size)
   - **Meter type** — packets/bytes based
   - **Mode** — sr_tcm (single-rate three-color marker) or tr_tcm (two-rate)
   - **Color-aware actions** — green (forward), yellow (forward with lower priority), red (drop)
   - **Priority** — scheduling priority among trap groups
   - **Genetlink forwarding** — some traps forward to userspace via generic netlink (`sflow`, `sample_packet`)

3. **Feature Gating**: Traps can be conditionally enabled/disabled based on feature state:
   - `bgp` trap → only active when BGP feature is enabled
   - `lacp` trap → only active when LACP feature is enabled
   - Feature state is tracked in CONFIG_DB `FEATURE` table

4. **Init from JSON** (`/etc/sonic/copp_cfg.json`): All default trap→group mappings, policer rates, and queue assignments are loaded from a platform JSON file at boot.

5. **State machine**: Tracks per-trap and per-group "ok" state in STATE_DB. If all traps in a group are disabled (feature off), the entire group is removed from hardware.

6. **What orchagent does with it** (`CoppOrch`):
   - `sai_hostif_api->create_hostif_trap()` — creates a trap entry (packet type → trap group binding)
   - `sai_hostif_api->create_hostif_table_entry()` — creates hostif table entry
   - `sai_policer_api->create_policer()` — creates a policer with CIR/CBS/PIR/PBS
   - `sai_hostif_api->set_hostif_trap_group_attribute()` — sets queue, policer, priority
   - `sai_hostif_api->create_hostif()` — creates genetlink hostif for sFlow

**Why the Linux kernel can't do this:**

| SAI CoPP Concept | Nearest Linux Equivalent | Gap |
|---|---|---|
| **Trap IDs** (50+ ASIC trap types) | `iptables` input chain rules | Linux has no concept of "trap types" — all packets arriving at CPU look the same to iptables. The ASIC classifies packets by *why* they were sent to CPU (BGP packet? ARP miss? TTL error?) — Linux can't distinguish these at the filter level. |
| **Per-trap policer** | `iptables -m limit --limit X/s` | `limit` is a simple token bucket — no two-rate three-color marker (trTCM), no CBS/PBS, no color-aware actions |
| **Trap group queue assignment** | `tc qdisc` on CPU port | Can assign packets to queues via `tc filter`, but can't distinguish by *trap reason* — only by packet header fields |
| **Color-aware policing (green/yellow/red)** | `tc filter ... police rate X burst Y` | `tc police` supports `action drop`, `action ok`, `action pass` but doesn't have the green/yellow/red three-color model with per-color actions |
| **Genetlink trap forwarding** | `NFLOG` (netfilter log) | `iptables -j NFLOG --nflog-group X` is equivalent to genetlink forwarding — this one maps well |
| **Feature-gated trap enable/disable** | None | Linux has no concept of "only trap BGP if BGP daemon is running" — would need a separate orchestration daemon |
| **CPU queue protection** | `tc mqprio` on CPU interface | Can create multiple TX queues on CPU port but can't bind specific trap types to specific queues |

**Suggested Solutions:**

| Approach | Description | Effort | Completeness |
|---|---|---|---|
| **A. iptables/nftables + tc police** | Map each trap type to an iptables rule matching the protocol/port, apply `limit` or `tc police` for rate limiting. Use `tc mqprio` for CPU queue assignment. | Medium | ~30% — can rate-limit known protocols (BGP:179, SSH:22, etc.) but can't distinguish "BGP packet that was forwarded correctly" from "BGP packet that hit a route lookup miss and got punted to CPU" |
| **B. nftables with dynamic rule management** | Build a daemon that dynamically creates/deletes nftables rules + rate limits based on CONFIG_DB COPP tables. Feature-gating maps to rule enable/disable. | High | ~50% — better rule management but still can't distinguish by trap reason, only by packet header |
| **C. Keep coppmgr logic, use tc police + act_mirred for genetlink** | Keep the trap group → policer mapping logic but replace SAI policer creation with `tc filter ... police` on the CPU port. Use `act_mirred` to redirect sFlow samples to psample/genetlink. | High | ~60% — keeps the management model, loses per-trap-type hardware distinction |
| **D. Trust switchdev default trap policers** | Most switchdev drivers (mlxsw, bnxt_en) already implement reasonable default CoPP policers in hardware — the switchdev driver traps only what's needed with built-in rate limits. Disable coppmgrd; rely on driver defaults. | Low | ~40% — loses configurability but works for standard deployments |
| **E. Hybrid: coppmgr → nftables rules on CPU interface** | Rewrite coppmgr to translate trap groups into nftables rules on the CPU interface. Keep the JSON config, feature-gating, and state machine logic. Only the output mechanism changes. | High | ~55% — best balance of compatibility and functionality |

**Recommendation**: Start with **Approach D** (trust switchdev defaults) for Phase 1-3. Most switchdev drivers already have built-in CoPP. For production, implement **Approach E** — keep the coppmgr configuration model (it's well-understood by operators) but emit nftables rules instead of SAI objects. Use `nft add rule inet copp input ip protocol tcp tcp dport 179 limit rate 1000/second accept` for BGP, etc.

#### vrfmgrd — VRF Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `VRF_TABLE`, `VNET_TABLE`, `VXLAN_VRF_TABLE` |
| **Keep** | Kernel: `ip link add type vrf table X` |
| **Keep** | STATE_DB: `VRF_TABLE` |
| **Risk** | Low. Kernel VRF is mature. |

#### teammgrd — LAG Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `LAG_TABLE`, `LAG_MEMBER_TABLE`, `PORT_TABLE` |
| **Keep** | teamd (already creates kernel bond interfaces) |
| **Keep** | STATE_DB: `LAG_TABLE` |
| **Risk** | Low. teamd/bonding is kernel-native. |

#### tunnelmgrd — Tunnel Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `TUNNEL_DECAP_TABLE` |
| **Keep** | Kernel: `ip tunnel add`, `ip route` |
| **Risk** | Low. Kernel IP tunnels are mature. |

#### vxlanmgrd — VXLAN Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `VXLAN_TUNNEL_TABLE`, `VXLAN_TUNNEL_MAP_TABLE`, `VXLAN_EVPN_NVO_TABLE` |
| **Keep** | Kernel: `ip link add type vxlan`, `bridge fdb` |
| **Risk** | Medium. Kernel VXLAN + switchdev offload is mature but EVPN extensions may need work. |

#### nbrmgrd — Static Neighbor Management

| Change | Description |
|---|---|
| **Remove** | (Already doesn't write APP_DB — writes netlink directly) |
| **Keep** | Kernel: `RTM_NEWNEIGH` via netlink |
| **Risk** | None. Already kernel-only. |

#### macsecmgrd — MACsec Management

| Change | Description |
|---|---|
| **Remove** | **NOTHING** — macsecmgrd already writes zero APP_DB entries! Uses wpa_supplicant via Unix socket |
| **Keep** | wpa_supplicant with `-Dmacsec_linux` driver |
| **Risk** | Very Low. Already APP_DB-free. |

#### natmgrd — NAT Management

| Change | Description |
|---|---|
| **Remove** | APP_DB writes: `NAT_TABLE`, `NAPT_TABLE`, `NAT_GLOBAL_TABLE`, etc. (hardware NAT offload) |
| **Keep** | Kernel: `iptables -t nat`, `conntrack` (software NAT — already works) |
| **Trade-off** | Hardware-accelerated NAT is lost; kernel software NAT remains functional |
| **Risk** | Medium. Performance-sensitive NAT workloads need hardware offload; software path works. |

---

## 4. What's Hard (Needs Design Work)

### 4.1 Buffer/Queue Model (buffermgrd) — See §3.1 for full analysis

The SAI buffer model uses physics-based headroom calculation (speed of light, cable delay, IEEE 802.3 pause quanta), shared buffer pool management with over-subscription, and per-port priority groups with xon/xoff watermarks. Linux has **no equivalent** for lossless buffer architecture.

**Recommended approach**: Phase 1-3: trust switchdev driver defaults. Production: port buffermgrd's physics logic to write `devlink-sb` instead of APP_DB.

### 4.2 Control Plane Policing (coppmgrd) — See §3.1 for full analysis

CoPP uses 50+ hardware trap IDs that classify packets by **the reason they hit the CPU** (ARP miss, BGP packet, route lookup failure, TTL error). Linux's iptables/tc can only classify by **packet header fields** — it fundamentally can't distinguish "BGP packet forwarded correctly" from "BGP packet punted due to route miss."

**Recommended approach**: Phase 1-3: trust switchdev driver default policers. Production: rewrite coppmgr output to emit nftables rules on the CPU interface.

### 4.3 ACL / QoS / PFC Watchdog

| Feature | Current (SAI) | Kernel Equivalent | Risk |
|---|---|---|---|
| ACL rules | `AclOrch` → `sai_acl_api` | `tc flower` with `cls_flower` + `act_police`/`act_mirred` | Medium |
| QoS maps (DSCP→TC, TC→Queue) | `QosOrch` → `sai_qos_map_api` | `tc filter match ip tos`, `tc skbedit` | Medium |
| PFC watchdog | `PfcWdOrch` → `sai_port_api` | Custom daemon reading `/sys/class/net/*/statistics` + `ethtool -a` | High |
| Mirror/SPAN | `MirrorOrch` → `sai_mirror_api` | `tc filter ... action mirred` | Low |
| sFlow | `SflowOrch` → `sai_hostif_api` | `tc sample` + `psample` netlink | Medium |

### 4.4 Warm Restart

Current warm restart relies on:
- syncd staying alive with ASIC state preserved
- orchagent rebuilding from APP_DB + CONFIG_DB
- Notification queuing in syncd

**Switchdev replacement**: Kernel network namespace preserves state. Warm restart becomes:
1. Stop mgrds
2. Kernel keeps all interfaces, routes, bridge state
3. Restart mgrds → they read CONFIG_DB → reconcile against current kernel state
4. No need for notification queuing — kernel netlink replay handles it

### 4.5 Counters / Telemetry

Current: syncd FlexCounter polls SAI → COUNTERS_DB → SNMP/telemetry

**Replacement**:
```
/sys/class/net/*/statistics/  →  countersyncd (new simple daemon) → COUNTERS_DB
ethtool -S <port>             →  (periodic poll)
tc -s qdisc show dev <port>   →  (queue counters)
```

### 4.6 ASIC-Specific Features

Some features have no kernel equivalent and would be **lost**:
- Hardware hash/ECMP configuration
- ASIC-specific ACL field matches
- Vendor-specific debug counters
- Gearbox PHY configuration (gbsyncd)

---

## 5. Implementation Strategy (Phased)

### Phase 1: L2-Only Bypass (VLAN + STP + Port)

1. Modify **vlanmgrd** to skip APP_DB writes
2. Modify **stpmgrd** to skip APP_DB writes
3. Modify **portmgrd** to skip APP_DB writes
4. Verify: `bridge vlan show`, `ip link show`, `bridge link show` all work
5. Verify: portsyncd still sees netlink events
6. Verify: VLAN member add/remove works
7. Test in sonic-vs

**Effort**: ~2-3 days (mostly removing code and testing)

### Phase 2: L3 Bypass (Interface + Route + Neighbor + VRF)

1. Modify **intfmgrd** to skip APP_DB writes
2. Modify **vrfmgrd** to skip APP_DB writes
3. Modify **tunnelmgrd** to skip APP_DB writes
4. Verify: `ip addr`, `ip route`, `ip link show type vrf` work
5. Verify: neighsyncd still sees netlink events
6. Verify: fpmsyncd routes still work (FPM → netlink → kernel)
7. Test in sonic-vs

**Effort**: ~2-3 days

### Phase 3: Full Datapath (VXLAN + LAG + ACL + QoS)

1. Modify **vxlanmgrd** to skip APP_DB writes
2. Modify **teammgrd** to skip APP_DB writes
3. Implement tc-based ACL/QoS equivalents
4. Verify: VXLAN tunnels, LAG, ACL all work
5. Test with actual traffic

**Effort**: ~1-2 weeks

### Phase 4: Operational (Counters + Warm Restart + Polish)

1. Create countersyncd (simple `ethtool -S` + `/sys/class/net` poller)
2. Implement warm restart reconciliation
3. Remove orchagent, syncd from build
4. Full integration testing

**Effort**: ~1-2 weeks

---

## 6. Quick Test: Verify Kernel Path Works Today

In sonic-vs, the kernel bridge VLAN path already works independently of orchagent:

```bash
# Enter sonic-vs
docker exec -it sonic-vs bash

# Verify current VLAN state (kernel side)
bridge vlan show
bridge link show

# Test: does a kernel-level VLAN member add work without orchagent?
# (orchagent is still running, but this tests the kernel path)
bridge vlan add vid 200 dev Ethernet0
bridge vlan show | grep 200

# Verify portsyncd sees the change
grep "Ethernet0" /var/log/syslog | tail -3

# Cleanup
bridge vlan del vid 200 dev Ethernet0
```

---

## 7. Key Architectural Properties

### 7.1 What Stays the Same

- **CONFIG_DB**: Unchanged. mgrds still subscribe to config changes.
- **STATE_DB**: Unchanged. mgrds still report state="ok" for readiness.
- **Container layout**: mgrds still run in swss container (minus orchagent).
- **CLI/API**: `config vlan add`, `show vlan`, etc. unchanged (they read CONFIG_DB/STATE_DB).
- **FRR/BGP**: Unchanged. FPM → fpmsyncd → kernel route table.

### 7.2 What Goes Away

- **`docker-syncd-vs`** (or `docker-syncd-{vendor}`) — the entire container
- **`orchagent`** binary — no longer compiled or deployed
- **`syncd`** binary — no longer compiled or deployed
- **`libsaivs.so`** / **`libsairedis.so`** — no longer linked
- **`ASIC_DB`** (Redis DB 1) — no longer used
- **`COUNTERS_DB`** (Redis DB 2) — replaced with kernel-sourced counters
- **`FLEX_COUNTER_DB`** (Redis DB 5) — no longer needed

### 7.3 New Dependencies

- **switchdev-capable kernel** (CONFIG_NET_SWITCHDEV=y) — already true for SONiC kernels
- **switchdev driver** for target ASIC (e.g., `mlxsw` for Mellanox Spectrum, `bnxt_en` for Broadcom, etc.)
- **`devlink`** for ASIC-level configuration (port splitting, shared buffers)
- **`tc flower`** for ACL offload

---

## 8. Open Questions

1. **DPU/SmartNIC**: Does switchdev work for DPU-attached ASICs?
2. **Multi-ASIC**: How does multi-ASIC switchdev work? One netns per ASIC?
3. **Vendor switchdev drivers**: Are all required features offloaded by the target ASIC's switchdev driver?
4. **Gearbox**: Does kernel switchdev support gearbox PHY abstraction?
5. **Counters fidelity**: Are `ethtool -S` counters equivalent to SAI FlexCounter stats?
6. **EVPN**: Does kernel bridge support all EVPN route types needed?

---

## Appendix A: Source File References

| Component | Source File | Key Functions |
|---|---|---|
| **vlanmgrd** | `src/sonic-swss/cfgmgr/vlanmgrd.cpp` | `VlanMgr::doVlanTask()`, `doVlanMemberTask()` |
| **intfmgrd** | `src/sonic-swss/cfgmgr/intfmgrd.cpp` | `IntfMgr::doTask()` |
| **portmgrd** | `src/sonic-swss/cfgmgr/portmgrd.cpp` | `PortMgr::doTask()` |
| **stpmgrd** | `src/sonic-swss/cfgmgr/stpmgr.cpp` | `StpMgr::doStpTask()` |
| **portsyncd** | `src/sonic-swss/portsyncd/portsyncd.cpp` | `LinkSync::onMsg()` |
| **neighsyncd** | `src/sonic-swss/neighsyncd/neighsyncd.cpp` | `NeighSync::onMsg()` |
| **orchagent** | `src/sonic-swss/orchagent/portsorch.cpp` | `PortsOrch::doVlanTask()`, `doVlanMemberTask()` |
| **syncd** | `src/sonic-sairedis/syncd/Syncd.cpp` | `Syncd::processSingleEvent()` |
| **NetLink** | `src/sonic-swss-common/common/netlink.h` | `NetLink::readData()`, `nl_connect()` |

## Appendix B: Related Documentation

- `vlan.md` — VLAN implementation reference (22 functions, architecture diagram)
- `stp.md` — STP architecture (4 containers, IPC flow)
- `sonic_sync_architecture.md` — Complete daemon catalog, event flows, netlink mapping
- `app_db.md` — APP_DB table catalog, producer/consumer map
- `orchagent.md` — Orchagent internals, all Orch classes
- `syncd.md` — Syncd internals, notification pipeline

---

## Appendix C: SWITCHDEV_FLAG — Exceptions Not Covered by ProducerStateTable/ConsumerTable Guards

The `SWITCHDEV_FLAG` implementation in `swss-common` adds early-return guards to `ProducerStateTable::set()`/`del()`/`flush()` and `ConsumerTableBase::pop()`/`pops()`. These cover the vast majority of APP_DB access. However, there are **three additional Redis access classes** in swss-common that bypass these guards. This section explains each one in detail.

---

### Exception 1: `Table::set()` / `Table::del()` / `Table::hset()` / `Table::hdel()`

**Source**: `src/sonic-swss-common/common/table.h` (line 189), `table.cpp`

**What it is**: The `Table` class is a lower-level Redis access wrapper. Unlike `ProducerStateTable`, it does **not** use Lua scripts, does **not** track keys in a Redis SET, and does **not** publish change notifications. It simply translates C++ calls into raw Redis commands.

**How it accesses Redis**:

```
Table::set(key, values)          →  Redis HSET <table>:<key> <field1> <value1> ...
Table::del(key)                  →  Redis DEL <table>:<key>
Table::hset(key, field, value)   →  Redis HSET <table>:<key> <field> <value>
Table::hdel(key, field)          →  Redis HDEL <table>:<key> <field>
Table::flush()                   →  RedisPipeline::flush()
```

All four methods create a `RedisCommand`, format it as a raw Redis command string, push it to `m_pipe` (a `RedisPipeline*`), and optionally flush. The RedisPipeline holds a pointer to `DBConnector`, which knows the target database name.

**Where it's used with APP_DB**:

| Daemon | Member Variable | Table Name | Source |
|---|---|---|---|
| **fabricmgrd** | `m_appFabricMonitorTable` | `FABRIC_MONITOR_DATA_TABLE` | `cfgmgr/fabricmgr.cpp:18,114` |

In `fabricmgr.h:23`:
```cpp
Table m_appFabricMonitorTable;   // ← PLAIN Table, NOT ProducerStateTable
ProducerStateTable m_appFabricPortTable;  // ← this one IS covered
```

In `fabricmgr.cpp:18,114`:
```cpp
// Constructor: binds to APP_FABRIC_MONITOR_DATA_TABLE on appDb
m_appFabricMonitorTable(appDb, APP_FABRIC_MONITOR_DATA_TABLE),

// writeConfigToAppDb(): writes directly to APP_DB via Table::set()
m_appFabricMonitorTable.set(key, fvs);  // ← BYPASSES ProducerStateTable guard!
```

**Why it exists**: The fabric manager uses `Table` for the monitor data table because it only needs simple key-value storage — no state reconciliation, no consumer notification, no warm restart support. The `ProducerStateTable` is heavier (Lua scripts, keyset tracking, pub/sub) and unnecessary for this use case. The `m_appFabricPortTable` IS a `ProducerStateTable` because orchagent needs to consume port state changes via ConsumerStateTable.

**Why it's latent**: Fabric monitoring is only relevant for chassis-based (modular) switches with fabric ASICs. In a standard fixed-form-factor switch or sonic-vs, there is no fabric configuration, so `writeConfigToAppDb()` with `key == "FABRIC_MONITOR_DATA"` never fires.

**How to fix**: Add the same SWITCHDEV_FLAG guard pattern to `Table::set()`, `Table::del()`, `Table::hset()`, and `Table::hdel()` in `table.cpp`:

```cpp
void Table::set(const string &key, const vector<FieldValueTuple> &values, ...)
{
#ifdef SWITCHDEV_FLAG
    if (m_pipe && m_pipe->getDBConnector()->getDbName() == "APPL_DB")
        return;
#endif
    // ... existing logic
}
```

---

### Exception 2: `NotificationProducer::send()`

**Source**: `src/sonic-swss-common/common/notificationproducer.h` (line 17), `notificationproducer.cpp`

**What it is**: `NotificationProducer` uses Redis **PUBLISH** to send messages on a named pub/sub channel. It does not write to Redis keys — it publishes ephemeral event messages. Subscribers (`NotificationConsumer` instances) receive these messages in real-time and process them.

**How it accesses Redis**:

```
NotificationProducer::send(op, data, values)
    ↓
  command.format("PUBLISH <channel> <json_message>")
    ↓
  m_pipe->push(command, REDIS_REPLY_INTEGER)
    ↓
  Redis PUBLISH <channel> <json_message>
```

The constructor takes a `DBConnector*` and stores it inside a `RedisPipeline` (`m_pipe`). The channel name is set at construction time.

**Where it's used with APP_DB**:

| Daemon | Channel | Purpose | Source |
|---|---|---|---|
| **natmgrd** | `NAT_DB_CLEANUP_NOTIFICATION` | Notifies NAT cleanup of entries to remove | `cfgmgr/natmgrd.cpp:127` |
| **natsyncd** | `SETTIMEOUTNAT` | Notifies orchagent of NAT entry timeout | `natsyncd/natsync.cpp:63` |

In `natmgrd.cpp:127`:
```cpp
DBConnector appDb("APPL_DB", 0);
cleanupNotifier = std::make_shared<swss::NotificationProducer>(
    &appDb, "NAT_DB_CLEANUP_NOTIFICATION");
```

In `natsyncd/natsync.cpp:63`:
```cpp
setTimeoutNotifier = std::make_shared<swss::NotificationProducer>(
    appDb, "SETTIMEOUTNAT");
```

When NAT entries time out, natsyncd publishes:
```cpp
setTimeoutNotifier->send("SET-SINGLE-NAT", key, fvVector);
```

**Why it exists**: NAT management requires real-time event signaling between daemons. When a NAT entry times out in the kernel, natsyncd needs to tell orchagent to remove the corresponding hardware NAT entry. Redis pub/sub is the standard SONiC IPC mechanism for this. This is NOT key-value state — it's an ephemeral event notification.

**Why it's latent**: NAT timeouts only fire when NAT entries exist and their timers expire. In an idle sonic-vs with no NAT configuration, no timeouts occur.

**How to fix**: Add a SWITCHDEV_FLAG guard to `NotificationProducer::send()`:

```cpp
int64_t NotificationProducer::send(const string &op, const string &data, 
                                    vector<FieldValueTuple> &values)
{
#ifdef SWITCHDEV_FLAG
    if (m_pipe && m_pipe->getDBConnector()->getDbName() == "APPL_DB")
        return -1;  // return -1 (same as buffered mode: "unknown recipients")
#endif
    // ... existing PUBLISH logic
}
```

---

### Exception 3: `NotificationConsumer`

**Source**: `src/sonic-swss-common/common/notificationconsumer.h` (line 211), `notificationconsumer.cpp`

**What it is**: `NotificationConsumer` uses Redis **SUBSCRIBE** to receive messages on a named pub/sub channel. It is fundamentally different from `ConsumerTable`/`ConsumerStateTable`:

1. **Separate Redis connection**: It creates a dedicated `DBConnector` (`m_subscribe`) solely for SUBSCRIBE — not shared with the main Redis pipeline.
2. **Pub/sub, not key-value**: It subscribes to a Redis channel name (like `SETTIMEOUTNAT`), not to keyspace notifications on a table.
3. **Extends `Selectable`**: It integrates with the `swss::Select` event loop via its own file descriptor. The `getFd()` returns the underlying Redis connection's socket fd, and `readData()` calls `redisGetReply()` on the SUBSCRIBE context.

**How it accesses Redis**:

```
NotificationConsumer(db, channel)
    ↓
  m_subscribe = new DBConnector(*db)     ← dedicated Redis connection
    ↓
  redisAppendCommand("SUBSCRIBE <channel>")
    ↓
  select() wakes on m_subscribe->fd
    ↓
  readData() → redisGetReply(m_subscribe->getContext(), &reply)
    ↓
  processReply() → enqueues message
    ↓
  NotificationConsumer::pop(op, data, values) → returns the message
```

**Where it's used with APP_DB**:

| Daemon | Channel | Purpose | Source |
|---|---|---|---|
| **natmgrd** | `SETTIMEOUTNAT` | Receives NAT timeout events from natsyncd | `cfgmgr/natmgrd.cpp:149` |
| **natmgrd** | `FLUSHNATENTRIES` | Receives NAT flush requests from orchagent | `cfgmgr/natmgrd.cpp:152` |

In `natmgrd.cpp:149-153`:
```cpp
timeoutNotificationsConsumer = new NotificationConsumer(
    &appDb, "SETTIMEOUTNAT");
s.addSelectable(timeoutNotificationsConsumer);  // integrate into event loop

flushNotificationsConsumer = new NotificationConsumer(
    &appDb, "FLUSHNATENTRIES");
s.addSelectable(flushNotificationsConsumer);
```

In the event loop (line 168-185):
```cpp
if (sel == timeoutNotificationsConsumer) {
    timeoutNotificationsConsumer->pop(op, data, values);
    natmgr->timeoutNotifications(op, data);
}
if (sel == flushNotificationsConsumer) {
    flushNotificationsConsumer->pop(op, data, values);
    natmgr->flushNotifiations(op, data);
}
```

**Why it exists**: This is the receiving side of the NAT notification protocol. natsyncd publishes NAT timeout events via `NotificationProducer`; natmgrd receives them via `NotificationConsumer` and translates them into kernel operations (iptables/conntrack cleanup).

**Why it's latent**: Same as Exception 2 — NAT events only fire when NAT entries exist and expire.

**How to fix**: Two approaches:

**A) Guard `readData()`** — prevent the SUBSCRIBE connection from being read:
```cpp
uint64_t NotificationConsumer::readData()
{
#ifdef SWITCHDEV_FLAG
    if (m_subscribe && m_subscribe->getDbName() == "APPL_DB")
        return 0;  // no data available
#endif
    // ... existing redisGetReply logic
}
```

**B) Guard `getFd()`** — prevent the Select loop from waking on this fd (cleaner):
```cpp
int NotificationConsumer::getFd()
{
#ifdef SWITCHDEV_FLAG
    if (m_subscribe && m_subscribe->getDbName() == "APPL_DB")
        return -1;  // never selectable → never wakes → never reads
#endif
    return m_subscribe->getContext()->fd;
}
```

Option B is preferred — it prevents the select loop from waking on the APP_DB channel entirely, rather than waking and finding no data.

---

### Summary: All Three Exceptions

| # | Class | Method | Redis Operation | Used By | Trigger Condition |
|---|---|---|---|---|---|
| 1 | `Table` | `set()`, `del()`, `hset()`, `hdel()` | HSET, DEL, HDEL | fabricmgrd | Fabric monitor config exists |
| 2 | `NotificationProducer` | `send()` | PUBLISH | natmgrd, natsyncd | NAT entry timeout |
| 3 | `NotificationConsumer` | `readData()`, `getFd()` | SUBSCRIBE | natmgrd | NAT event received |

**Why they weren't caught in the sonic-vs test**: APP_DB showed 0 keys after restart because:
- fabricmgrd has no fabric config → never calls `Table::set()` on APP_DB
- NAT has no entries → no timeouts → no `NotificationProducer::send()` calls
- No send → no `NotificationConsumer::readData()` triggers

**To close these gaps**, the same `#ifdef SWITCHDEV_FLAG` + DB name check pattern should be added to:
1. `table.cpp`: `Table::set()`, `del()`, `hset()`, `hdel()` — 4 methods
2. `notificationproducer.cpp`: `NotificationProducer::send()` — 1 method
3. `notificationconsumer.cpp`: `NotificationConsumer::getFd()` — 1 method (disabling the fd prevents both readData and pop)

**Total**: 6 additional guard blocks across 3 `.cpp` files, same pattern as the existing 8 guards.

---

*Document generated 2026-07-25. Updated 2026-07-26 with SWITCHDEV_FLAG gap analysis.*
