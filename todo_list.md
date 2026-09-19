# SONiC Switchdev Development TODO / Investigation Notes

Last updated: 2026-09-05 (Europe/Istanbul).

Follow-up added: 2026-09-06 (Europe/Istanbul). The original inspection record
below is preserved as historical evidence; see the dated ACL follow-up at the end
for subsequent build/deployment/testing and agreed future work.

## Review scope and evidence

This is the first-phase investigation of **sonic-dev-lab**, not a review of
the current SONiC implementation. Lab HEAD inspected: `f3454f9`. Working-tree
files, including untracked documentation and build helpers, were included.
The only repository file created by this investigation is this notebook.
Existing notes, scripts, reports, and unrelated changes were preserved.

All 34 shell files, five topology definitions, relevant Markdown documents,
and the short manual-test note were inspected individually. Generated
Containerlab state/inventories were inspected as historical deployment
metadata. Logs were inspected through run boundaries, results, errors, and
relevant context, not treated as fresh execution evidence. Private-key bodies
were deliberately not read or reproduced. `.git/` internals are not engineering
material; repository history and status were inspected through Git.

No test suite, build, deployment, daemon restart, Docker operation, or Redis
operation was executed. `bash -n` parsed all 34 shell files without syntax
errors; this does not validate embedded Python, commands, semantics, or runtime
behavior. Source snippets already present in documentation were read, but the
sibling SONiC source checkout was not reviewed in this phase.

Evidence labels used below:

- **C — configuration:** CONFIG_DB keys/fields exist. A test can merely read
  back its own write without proving a daemon consumed it.
- **S — daemon-reported state:** STATE_DB/status or process-liveness assertion.
  This is stronger than configuration alone, but not proof of programming.
- **K — kernel programming:** `tc`, `ip`, or `bridge` properties are asserted.
  Printing a snapshot is diagnostic, not an assertion.
- **P — packets:** generated traffic has an asserted outcome, capture, or
  counter delta. The precise assertion still limits the conclusion.
- **Defined only / optional / informational:** not equivalent to verified.

“Present” means present in a script, not passed now. Script comments asserting
a source bug, fix, RFC interpretation, or upstream parity remain historical
claims until the next phase validates them. No hardware-offload claim follows
from these single-switch, software SONiC-VS labs.

## Project Understanding

The lab supports development toward CONFIG_DB-driven managers programming
Linux networking directly, with a SWITCHDEV_FLAG bypass experiment replacing
parts of the APP_DB/orchagent/SAI path. It contains:

- Five standalone Containerlab feature labs: ACL, Mirror, Policer, QoS, NVGRE.
- Five primary in-container manager regression scripts plus a broader, weaker
  QoS backup variant. These do not generate traffic.
- Five historical Orch-to-manager feature comparison tables.
- Eight host build/run/bootstrap/helper scripts.
- Architecture references covering VLAN, STP, synchronization, Redis, bypass
  design, and counters, plus dated progress and decision documentation.
- Two committed lab reports, six ignored ACL logs, generated Containerlab
  runtime files, and an untracked image-build log.

The current development focus in [project status](docs/project-status.md) is
QoS. Its source/build observations and reported 1/8 suite result belong to
earlier work, not this investigation. The user previously deferred QOS-08;
the current script still invokes it unconditionally. Do not execute the full
suite under a test-8 exclusion without agreeing a matching invocation first.

Lab history records scripts reorganized in July, feature comparisons and
regressions added August 24–28, and the five Containerlab labs committed on
September 5. Commit dates do not date the experiments: ACL and Mirror reports
describe August runs. No CI workflow, package manifest, root Makefile, unified
test runner, or automatic image-to-test provenance manifest was found here.

## Directory / File Inventory

Paths below are relative to sonic-dev-lab. Commands describe existing usage;
they are **not permission to run mutating operations**. For lab commands,
change into the corresponding directory first. Libraries are sourced by their
runner, not standalone entry points; sourcing them can already create temporary
directories and set shell options.

### Root and session documentation

| File | Purpose and use | Important notes |
|---|---|---|
| `README.md` | Historical personal-lab introduction and quick start | References absent `scripts/setup.sh`; VLAN/STP checklist predates five-manager work. |
| `AGENTS.md` | Session guidance, safety, command environments, links | Preserves ownership distinction between lab and sibling buildimage; explicitly flags QOS-08 scope conflict. |
| `.gitignore` | Excludes generated `clab-*/` and `results/` | Root `build-sonic-vs.log` is not covered. Do not broaden staging to generated secrets/logs. |
| `docs/project-status.md` | Dated completed work, historical implementation evidence, blockers | Current binary/source relationship is explicitly unverified; not a fresh test report. |
| `docs/decisions/README.md` | Conventions for short dated decisions | Accepted decisions require evidence/agreement. |
| `docs/decisions/2026-09-05-documentation-ownership.md` | Accepted location/ownership decision | Keep new session docs in lab and link existing references. Not approval of a dataplane design. |
| `build-sonic-vs.log` | Untracked captured image-build/load output | Added between inspection segments; reviewed separately below. No evidence the assistant ran it. |
| `todo_list.md` | This inspection notebook | Links and summarizes evidence; does not replace existing references. |

### `containerlab_test/containerlab-acl-test/`

| File | Purpose / use / component | Important notes |
|---|---|---|
| `topology.yml` | `containerlab deploy -t topology.yml`; one VS, three hosts | Local image, three data links; mapping below. |
| `setup.sh` | `bash setup.sh`; prepare ACL traffic environment | Installs Alpine tools; CLI VLAN/startup plus manual Linux bridge wiring; starts all five managers if absent; baseline pings. No build. |
| `acl_lib.sh` | Runner helpers for config, traffic, diagnostics, assertions | Actual rule loader uses `config load` with `ACL_TABLE`/`ACL_RULE`; raw Redis deletion. `tc` packet sum is not specific to drop actions. |
| `run_acl_tests.sh` | `bash run_acl_tests.sh`; ACL integration | Twenty defined cases, sixteen active calls; four commented out. Flagged failure stops the runner. |
| `cleanup.sh` | `bash cleanup.sh`; destroy lab using topology | Destructive Containerlab cleanup, not a read-only reset. |
| `README.md` | Topology/run model and intended assertions | Stale image and loader/schema descriptions; restart coverage is not active. |
| `report.md` | Results dated 2026-08-30 | Historical ACL-13 failure and deferred cases; source/binary explanation not revalidated here. |
| `results/*.log` | Six ignored captured runs | Individually classified under stored outputs below. |

### `containerlab_test/containerlab-mirror-test/`

| File | Purpose / use / component | Important notes |
|---|---|---|
| `topology-mirror.yml` | `containerlab deploy -t topology-mirror.yml` | One VS, h1/h2/h3, SPAN monitor, ERSPAN collector; five links. |
| `setup-mirror.sh` | `bash setup-mirror.sh`; prepare mirror/ACL lab | CLI plus manual bridge/L3 setup; starts mirror and ACL managers; monitor promiscuous, collector /30. |
| `mirror_lib.sh` | Config/capture/marker helpers | CLI sessions, CONFIG_DB JSON ACL loader, tcpdump ASCII matching. Outer-header helper exists but runner does not assert TTL/DSCP with it. |
| `run_mirror_tests.sh` | `bash run_mirror_tests.sh` | Ten active cases; flagged failure stops. Cases depend on earlier state; status case is best-effort. |
| `cleanup-mirror.sh` | `bash cleanup-mirror.sh` | Lab destruction; do not run during inspection. |
| `README-mirror.md` | Topology, marker method, caveats | Mapping agrees; colon-key ACL caveat is stale. |
| `report.md` | Review/run report dated 2026-08-29 | Explicitly warns its historical 10/10 summary masked failures; current loader/runner have since changed. |

### `containerlab_test/containerab-policer-test/`

The directory is actually spelled **containerab**, not containerlab.

| File | Purpose / use / component | Important notes |
|---|---|---|
| `topology-policer.yml` | `containerlab deploy -t topology-policer.yml` | One VS, h1/h2/h3; three links. |
| `setup-policer.sh` | `bash setup-policer.sh` | Tools including iperf3; CLI/manual VLAN; sets metadata switch_type=npu; starts policer/ACL/QoS managers; h2 server. |
| `policer_lib.sh` | JSON config, rate conversion, iperf parsing | ACL policer and QoS scheduler bindings; config load, not the apply-patch path described in comments. Broad QoS cleanup. |
| `run_policer_tests.sh` | `bash run_policer_tests.sh` | Ten defined cases, eight active; 06/10 restart calls disabled. Host jq required. Includes qosmgrd shaping, not just policermgrd. |
| `cleanup-policer.sh` | `bash cleanup-policer.sh` | Destroy topology / cleanup scope. |
| `README-policer.md` | Rate tests and tolerances | Still lists disabled cases and old loaders. Queue-08 is an unshaped control, not positive shaped-queue coverage. |

### `containerlab_test/containerlab-qos-test/`

| File | Purpose / use / component | Important notes |
|---|---|---|
| `topology-qos.yml` | `containerlab deploy -t topology-qos.yml` | One VS, three hosts; two senders converge on h2. |
| `setup-qos.sh` | `bash setup-qos.sh` | CLI/manual VLAN, metadata npu, qosmgrd startup, h2 iperf3 server, intended HTB egress cap (default 10 Mbit/s). |
| `qos_lib.sh` | Config object generator/loader, counters, iperf, cleanup | Host Python3/jq and Docker; tc fallback assumes class `1:<queue+1>`; cleanup deletes root cap and whole QoS tables. |
| `run_qos_tests.sh` | `bash run_qos_tests.sh` | Eight unconditional calls including deferred QOS-08. Continues after flag-recorded failures; final total controls exit. |
| `cleanup-qos.sh` | `bash cleanup-qos.sh` | Topology cleanup/destruction. |
| `README-qos.md` | Congestion rationale and intended coverage | Correctly limits PFC evidence, but loader, roadmap wording, and 3:1 assertion claim need updating. |

### `containerlab_test/containerab-nvgre-test/`

This directory also uses **containerab**.

| File | Purpose / use / component | Important notes |
|---|---|---|
| `topology-nvgre.yml` | `containerlab deploy -t topology-nvgre.yml` | One VS, h1/h2/h3 and privileged Linux peer; four links. |
| `setup-nvgre.sh` | `bash setup-nvgre.sh` | VLAN100/200 and routed underlay; CLI plus Linux fallbacks; metadata npu; starts nvgretunnelmgrd. |
| `nvgre_lib.sh` | CLI tunnel/map helpers, Linux peer tunnels, pings | Peer uses gretap and key `vsid << 8`; local device-presence helper matches any gretap, not a specific map. |
| `run_nvgre_tests.sh` | `bash run_nvgre_tests.sh` | Eight active calls; continues after flag failures; MTU case informational. |
| `cleanup-nvgre.sh` | `bash cleanup-nvgre.sh` | Feature/lab destruction; no build. |
| `README-nvgre.md` | GRE-key caveat, topology, intended tests | Peer privilege already set; one-device-per-tunnel and cascade assumptions conflict with regression expectations. |

### `test/xxxmgrd_coverage_tests/`

| File | Purpose / execution | Evidence level and limits |
|---|---|---|
| `README.md` | Index and host-copy/container-run pattern | “CLI-driven” is incomplete: QoS and NVGRE are direct Redis-driven. Correctly says no traffic. |
| `test-aclmgrd_claude.sh` | Run inside prepared VS with Bash | CLI tables, config-load rules, Redis deletions/dependencies; C/S/K assertions plus optional skips. |
| `test-mirrormgrd_claude.sh` | Run inside prepared VS with Bash | Session CLI plus direct Redis probes; C/S/K, cross-daemon ACL/policer, route/LAG changes, optional restart. |
| `test-policermgrd_claude.sh` | Run inside prepared VS with Bash | Storm-control CLI and direct POLICER registry writes; C/S/K of uneven strength. |
| `test-qosmgrd_claude.sh` | Run inside prepared VS with Bash | Direct CONFIG_DB, creates qostest0 dummy; mostly C/S, mqprio absence nonfatal. |
| `test-qosmgrd_claude_backup.sh` | Alternate expanded in-container Bash script | Fifteen table families, mostly C and daemon survival; printed tc snapshots do not prove programming. Not equivalent to primary QoS test. |
| `test-nvgretunnelmgrd_claude.sh` | Run inside VS with existing Bridge | Direct Redis; C/S/K, devices from STATE_DB dev; no Containerlab peer needed. KNOWNBUG can coexist with exit 0. |

Example existing execution model (not executed): from this directory on the
host, copy a chosen script using `docker cp test-aclmgrd_claude.sh sonic-vs:/tmp/`,
then `docker exec sonic-vs bash /tmp/test-aclmgrd_claude.sh`. Substitute the
actual target container deliberately. These are destructive lab regressions:
they can remove existing filters on Ethernet0/4, create/delete routes, LAGs and
VLANs, and restart daemons. They are not safe read-only diagnostics.

### `test/implementation_result/`

| File | Purpose / relevant component | How to interpret |
|---|---|---|
| `README.md` | Index and column meanings | Tables record manager/kernel capability claims, not test results. |
| `acl_compare_result.md` | AclOrch vs aclmgrd fields/actions/types | Broader “Yes” list than the actual regression assertions; warm reboot/counters claims need scoped evidence. |
| `mirror_compare_result.md` | MirrorOrch vs mirrormgrd | Records partial GRE/route/LAG support and missing dynamic updates; restart says No although tests attempt it. |
| `policer_compare_result.md` | PolicerOrch vs policermgrd | Registry/refcount/storm-control claims; parsed colors are not three-color enforcement evidence. |
| `qos_compare_result.md` | QosOrch vs qosmgrd | Columns reverse the other tables; red-only WRED and absent PFC contrast with green-WRED/PFC lab configuration. |
| `nvgretunnel_compare_result.md` | NvgreTunnelOrch vs manager | Decap Yes, encap mapper No, deferred parent deletion, hash naming; ping tests nevertheless require a return path. |

### `doc/` and `doc/notes/`

These are reading references, not executable tests. Source locations and
capability statements inside them have not been revalidated against source.

| File | Role / relevant material | Review observation |
|---|---|---|
| `vlan.md` | VLAN manager's 22-function walkthrough, readiness, dual writes, appended PortsOrch details | Explains why manual bridge setup can bypass manager readiness; older “358-line” descriptions miss appended content (now 599 lines). |
| `stp.md` | BPDU RX/TX, IPC, PVST/MSTP, stpsync, kernel membership enforcement, 30 function groups, build notes | Important APPL_DB/show and PortInitDone dependencies; no dedicated STP topology/regression found in this lab. |
| `app_db.md` | DB IDs, producer/consumer/table inventory, traditional flow and alternative switchdev plan | Section 8 keeps APP_DB/orchagent, unlike later bypass target. Mentions intfsyncd, which newer sync document explicitly says is absent. |
| `counter_db.md` | Counter producers/consumers, maps, kernel-producer proposal | Explains weak show/counter checks without syncd; broad “all consumers unchanged”/kernel-equivalence claims remain proposals requiring schema validation. |
| `orchagent.md` | Orch catalog, execution/retry/reference model, startup ordering | Existing dirty appended table has empty/truncated cells and whitespace errors. Preserved. Some container/table statements differ from newer sync reference. |
| `syncd.md` | Vendor boundary, VID/RID, notification threads, apply-view, counters | Traditional architecture, not current bypass runtime; dlopen description differs from newer compile-time-link description. |
| `sync_arch.md` | Early ASIC communication, diagnostic tools, VLAN/notification traces | Explicitly superseded by sonic_sync_architecture.md; VlanOrch and portsyncd STATE_DB chain conflict with newer traces. |
| `syncd_arch.md` | Earlier function-level notification/netlink/CPU-punt analysis | Explicitly superseded; strong timing claims are qualified as unverified in its own final section. |
| `sonic_sync_architecture.md` | July consolidated reference replacing previous two | Useful traditional architecture map, not proof current switchdev works; absolute “all claims verified” wording is stronger than evidence available here. |
| `switchdev_bypass.md` | July phased bypass design, per-daemon scope, buffer/CoPP/counter limitations | Appendix C records unguarded Table/Notification access. Zero idle keys is not proof all APPL_DB access is disabled. |
| `switchdev_disable_plan.md` | Keep/disable/migrate inventory and startup gating requirements | Historical: mirror/QoS/policer still future, NVGRE marked drop despite existing tests. Disabling critical processes requires deployment review. |
| `notes/port_link_cahnge_test.txt` | Manual CLI startup/shutdown and Redis observation scratchpad | Not automated; HGETALL line has an unterminated quote. MONITOR has no bounded duration or assertions. |

### Generated runtime material

Four directories were found: `clab-sonic-mirror-lab`, `clab-sonic-policer-lab`,
`clab-sonic-nvgre-lab`, `clab-sonic-qos-lab`, each under its corresponding lab.
They are ignored outputs, not additional authored topologies or live-status proof.
Each contains:

- `.state.clab.yaml`: resolved nodes, veth endpoints, historical generated time;
  records link MTU 9500, which the authored YAML does not explicitly pin.
- `topology-data.json`: machine-readable resolved topology/node/link data,
  image names, management addresses and public-key material. Only non-secret
  topology metadata was extracted for this review.
- `ansible-inventory.yml`: host addresses grouped by linux/sonic-vs.
- `nornir-simple-inventory.yml`: node platform/address connection inventory.
- `authorized_keys`: generated SSH authorization material; not test logic.
- `.tls/ca/ca.key` and `.tls/ca/ca.pem`: generated private CA key and certificate;
  classified by location/type, key contents not read. Never commit the key.

Different snapshots reuse management addresses (e.g. Mirror collector and
later QoS SONiC use the same address). Do not infer simultaneous deployments
or present conflicts from historical files. No separate authored Ansible or
Nornir orchestration playbooks were found.

## Existing Test Topologies

All five YAMLs use one privileged `sonic` node, kind `sonic-vs`, image
`docker-sonic-vs:latest`; other nodes use `alpine:3.20`, kind `linux`. Data
links are point-to-point Containerlab veths. There are **no two-SONiC-switch
topologies**. Management networking is implicit in authored YAML, not a named
custom bridge/subnet. Stored inventories use 172.20.20.x; do not hardcode those
allocations as desired configuration. Linux `Bridge` below is inside SONiC,
not the host Docker management bridge.

| Lab / YAML | Total nodes | Data links | Traffic purpose |
|---|---:|---:|---|
| sonic-acl-test / topology.yml | 4: sonic,h1,h2,h3 | 3 | Permit/drop between hosts in VLAN100 |
| sonic-mirror-lab / topology-mirror.yml | 6: sonic,h1,h2,h3,mon,collector | 5 | Bridged traffic plus local/remote mirror copies |
| sonic-policer-lab / topology-policer.yml | 4: sonic,h1,h2,h3 | 3 | h1 policed, h3 scope control, h2 receiver |
| sonic-qos-lab / topology-qos.yml | 4: sonic,h1,h2,h3 | 3 | h1+h3 converge on h2-facing egress |
| sonic-nvgre-lab / topology-nvgre.yml | 5: sonic,h1,h2,h3,peer | 4 | Bridged hosts communicate through peer gretap |

Container names follow `clab-<lab-name>-<node>`. Libraries' `LAB` overrides
only their name construction; they do not rewrite static topology names.

### Interface map and addresses

| YAML SONiC endpoint | Assumed SONiC/Linux name | Peer endpoint | Layer-2 / addresses |
|---|---|---|---|
| sonic:eth1 | Ethernet0 | h1:eth1 | VLAN100 untagged/PVID; h1 10.0.0.1/24 in all labs |
| sonic:eth2 | Ethernet4 | h2:eth1 | VLAN100 untagged/PVID; h2 10.0.0.2/24 in all labs |
| sonic:eth3 | Ethernet8 | h3:eth1 | VLAN100, h3 10.0.0.3/24 except NVGRE: VLAN200, 10.1.0.3/24 |
| sonic:eth4 (Mirror) | Ethernet12 | mon:eth1 | Unbridged SPAN monitor, promiscuous, no test L3 address |
| sonic:eth5 (Mirror) | Ethernet16 | collector:eth1 | Unbridged routed /30: SONiC 172.16.99.2, collector 172.16.99.1 |
| sonic:eth4 (NVGRE) | Ethernet12 | peer:eth1 | Unbridged underlay /30: SONiC 172.16.98.2, peer 172.16.98.1 |

The ethN→Ethernet(4×(N−1)) relationship is a script assumption, not dynamically
discovered or verified by this inspection. YAML exec commands still mention
ethN while setup uses EthernetN. Verify actual names/link peers after deployment;
do not silently remap them. The scripts expect `Bridge` to exist. They use
CLI startup/VLAN commands and then `ip link ... master Bridge` / `bridge vlan`
to establish forwarding even when SONiC state-driven managers do not.

Thus these labs exercise the feature manager on a **manually prepared** L2
path, not necessarily full CLI→portmgrd/vlanmgrd→kernel integration. They use
Docker exec/cp for setup/configuration and traffic; Containerlab creates the
nodes and data links. No lab runner rebuilds docker-sonic-vs.

### NVGRE peer details

The peer is privileged in current YAML. Its library creates Linux gretap
devices with local 172.16.98.1, remote 172.16.98.2 and key `vsid << 8`:
VSID5000 uses 10.0.0.50/24, VSID6000 uses 10.1.0.60/24, and unmapped VSID9999
uses 10.0.0.60/24. SONiC CLI creates tunnel/map objects mapping 5000→VLAN100
and 6000→VLAN200. A successful ping requires both request and return paths;
it cannot establish decapsulation independently of encapsulation.

## Existing Coverage Tests

File aliases in the matrices below mean the actual filenames, not separate
scripts: **ACL-C**, **MIR-C**, **POL-C**, **QOS-C**, **NVG-C** are respectively
`test-aclmgrd_claude.sh`, `test-mirrormgrd_claude.sh`,
`test-policermgrd_claude.sh`, `test-qosmgrd_claude.sh`, and
`test-nvgretunnelmgrd_claude.sh` under `test/xxxmgrd_coverage_tests/`.
**QOS-B** is `test-qosmgrd_claude_backup.sh` there. Numbers identify sections.
Lab case IDs identify functions/calls in the respective `run_*_tests.sh`.

The standalone coverage scripts generally fail fast, and their PASS totals
count assertions (including prerequisites), not feature cases. Optional SKIP
and warnings are common. Cleanup at successful end is not an EXIT cleanup
guarantee after fatal failure. Restart probes often delete kernel state before
checking whether supervisor can restart the manager.

### ACL

| Feature | Implemented test / evidence | Limitation |
|---|---|---|
| Table create/delete and rule CRUD | ACL-C 1–3,10,13–14,24; C/S/K | Some active statuses only warn; cascade config absence can warn. |
| IPv4 source/destination, combined matches | ACL-C 2,18; ACL-02/03/04 P | Lab bindings cover all three ports, not only ingress sender. |
| TCP protocol/ports/flags/DSCP | ACL-C 3; K; lab 05,07–12,19–20 | Lab cases differ substantially in assertion strength; see packet section. |
| EtherType/VLAN/ICMP type-code | ACL-C 4; ACL-06 P | ICMP CLI rejection may skip; no tagged-VLAN packet test. |
| IPv6 source | ACL-C 5; C/K | DST_IPV6 mentioned as TODO, not implemented assertion. |
| Redirect, mirror, policer, DSCP rewrite | ACL-C 6–9; K | Policer dependency optional/skip; pedit presence does not assert rewritten wire byte. |
| Update/idempotent rule load | ACL-C 10; new/old match and count | Lab modify16 disabled. |
| Priority ordering | ACL-C 11 prints expectation; ACL-13 defined only | Regression not a hard ordering assertion; lab assumes lower number first, coverage describes higher first. |
| Multi-rule / removal isolation | ACL-C 13; K | Lab14 disabled. |
| Invalid type/CIDR/priority, duplicate table | ACL-C 12,23; C/S/CLI | Missing status can be treated as rejection; duplicate table may skip. |
| Unsupported feature probes | ACL-C 15 | OUT_PORTS/TC/RDMA/DTEL/etc.; compares status against capitalized Active unlike earlier lowercase active. |
| Ingress/egress and multiple bound ports | ACL-C 20–21; K | No corresponding egress packet path assertion. |
| IPv6 actions | ACL-C 22; K redirect | Title also says MIRROR/DSCP, but only redirect implemented. |
| Lost-kernel-state restart | ACL-C 16 optional K; ACL-18 defined only | Neither is evidence of tested full warm reboot. |

Missing/unclear: hard priority semantics, IPv6 destination/action traffic,
positive rewrite-byte validation, exact per-rule counters, LAG dynamic changes,
and concurrent ownership with mirror/policer/QoS hooks. A comparison-table Yes
does not fill these coverage gaps.

### Mirror

| Feature | Implemented test / evidence | Limitation |
|---|---|---|
| SPAN RX/TX/BOTH and teardown | MIR-C 1–5; C/S/K; MIRROR-02/03/04/07 P | TX-only covered in kernel regression, not dedicated packet case. |
| Multiple source ports | MIR-C 6; K | No multi-source packet assertion. |
| Destination update / repeat | MIR-C 7/7b; K | Removes/re-adds session; not a no-op SET idempotency test. |
| Bad port, missing source, bad direction | MIR-C 8,9,9b; CLI/S | Rejection path must be distinguished from absent status. |
| ERSPAN create/delete/IP fields/route egress | MIR-C 10–13,11b/11c; S/K; MIRROR-08 P | tunnel_key or payload presence alone does not validate ERSPAN protocol/header semantics. |
| Sample-rate unsupported / policer ref | MIR-C 14–15; direct Redis/S/K | Policer can skip; comments claiming CLI-only not accurate. |
| LAG source | MIR-C 16; optional K | Environment-dependent; accepts LAG or member hook. No dynamic membership test. |
| Same-port independent sessions | MIR-C 17; K | Isolation on removal, no traffic. |
| Restart/lost filters | MIR-C 18 optional K; MIRROR-10 P attempt | Lab does not reliably prove process down/restarted; ACL manager remains active. |
| Destination-only ACL-invoked mirror | MIR-C 20; MIRROR-05 P attempt | Intentionally distinguishes inactive standalone session from ACL consumption. |
| IPv6 / source-IP validation | MIR-C 21–22 | Missing source-port arguments can confound rejection reason. |
| Queue attribute | MIR-C 23 optional generic skbedit/queue token | No exact queue mapping/counter or packet assertion. |
| Route selection | MIR-C 24; K | Route-at-SET only, not dynamic route/neighbor/FDB convergence; cleanup may delete an existing route. |
| Shared references / deletion | MIR-C 25–26 | 25 title says multiple ACL tables but creates one SPAN plus one ACL; 26 may only warn on deletion. |

Missing/unclear: verified outer TTL/DSCP/GRE type, truncation, sampling data,
dynamic nexthop/neighbor/FDB/LAG updates, strict shared-reference lifecycle,
and isolated restart reconciliation without another manager acting.

### Policer

| Feature | Implemented test / evidence | Limitation |
|---|---|---|
| Broadcast storm add/delete | POL-C 1; C/K | Kernel police absence may SKIP instead of fail. |
| Unknown-unicast/multicast storms | POL-C 2–3; C/K | MAC class masks do not by themselves distinguish FDB-known from unknown traffic. |
| Storm rate update, invalid type/rate | POL-C 4–5; C/S/K count | Does not assert exact updated kernel rate. |
| sr_tcm/tr_tcm registry | POL-C 6–8; C/S | Valid status often warn; missing PIR/PBS is hard invalid expectation. |
| storm mode / color / packet-byte modes | POL-C 9–10; C/S | Color tests mostly read own config; no color-aware packet enforcement. |
| Mirror consumer / referenced delete | POL-C 11–12; optional K, S | Delete protection requires active STATE_DB retention; comments allow alternatives the assertion does not. |
| Restart / lost storm filter | POL-C 13; optional K | Missing rebuilt filter may SKIP; not proven reconciliation. |
| VLAN/LAG rejection, rate boundaries | POL-C 14–15; CLI/C/S | Zero-rate meaning unresolved; no traffic. |
| Three types / cross-port isolation | POL-C 16–17; C | Configuration coexistence/isolation, not traffic isolation. |
| ACL consumer | POL-C 18; optional K | Deletes ACL rule/table before purported “while referenced” policer deletion; no refcount assertion there. |
| show statistics limitation | POL-C 19; output text | Failed show with no counter words could look like expected limitation. |
| ACL-bound policing packets | POLICER-01–05; P | Throughput/loss, not three-color equivalence; reconciliation06 disabled. |
| Port/queue shaping | POLICER-07–09; P controls | Tests qosmgrd; queue08 lacks positive shaped-queue flow; restart10 disabled. |

POL-C's header says schema uses red_action/green_action/yellow_action, but its
actual seed calls use red_packet_action/green_packet_action/yellow_packet_action,
as does the lab. This is a header/body inconsistency, not evidence the actual
scripts use two different schemas. Resolve against the real consumer later.

Missing/unclear: actual BUM packet rate tests and known-versus-unknown controls,
burst-size behavior, packet-meter traffic, three-color actions, strict invalid
field coverage, positive queue-shaper enforcement, and reference-update fanout.

### QoS

| Feature | Implemented test / evidence | Limitation |
|---|---|---|
| DSCP→TC, DOT1P→TC, TC→Queue, TC→DSCP | QOS-C valid/invalid/delete sections; C/S | No actual rewrite/tagged traffic; dummy interface setup. |
| Scheduler DWRR/STRICT / invalid or missing type | QOS-C scheduler section; S | Does not verify bandwidth distribution. |
| WRED red thresholds/probability/ECN / invalid config | QOS-C WRED section; S | Green accepts/logs ignored behavior; no packet/ECN assertion. |
| Port map / nonexistent interface | QOS-C port section; S | mqprio missing is informational; active state is not kernel proof. |
| Queue scheduler/WRED refs | QOS-C queue section; S | No hard qdisc-tree assertion. |
| Late references | QOS-C dependency section | Late map active asserted, dependent binding convergence not adequately asserted. |
| DSCP queue traffic / remap | QOS-01–03; P counter deltas | Only02 checks another queue stays unchanged. Egress-only binding assumption needs review. |
| STRICT and DWRR competition | QOS-04–05; P throughput comparison | Single-server contention and removed cap undermine inference; 05 asserts only larger throughput, not 3:1. |
| WRED overload | QOS-06; P loss proxy | Green profile vs red-only regression/comparison; generic loss does not identify early RED drop. |
| PFC config | QOS-07; C and diagnostics | No pause-frame assertion; not physical PFC verification. |
| Restart/remap | QOS-08; attempted P | User-deferred yet active script call; no robust daemon-stop proof. |
| Additional map families / global / multi-port | QOS-B sections 1–35; C/liveness | MPLS/FC/PG/PFC/TC→DOT1P writes do not establish support. |

QOS-B is not a superset of reliable assertions: it largely asserts that Redis
accepted writes and qosmgrd stayed alive. Section23 says a PORT_QOS_MAP was
“reduced” and section29 says WRED was removed, but both use HSET with fewer
fields, which does not remove omitted existing fields. Its late-created
SCHEDULER_CREATED_LATER is not in the main cleanup list. QOS-C's fatal diagnostic
also supplies multiple patterns to one Redis KEYS command, weakening diagnostics.

Missing/unclear: DOT1P/tagged and IPv6 classification traffic, DSCP rewrite
capture, queue0 defaults, precise scheduler hierarchy/weights under measured
congestion, WRED enable/disable plus ECN marking, hard dependent reprogramming,
and coexistence with ACL/mirror/police. Missing implementation is not inferred
solely from absence of tests.

### NVGRE

| Feature | Implemented test / evidence | Limitation |
|---|---|---|
| Tunnel create/delete/invalid fields | NVG-C 1–3; C/S | “No kernel device without map” still searches old name prefix, not hash-name devices. |
| Map create with local/remote/TTL/up/master/VLAN | NVG-C 4; S/K | VLAN output parser expects VID at line start, potentially missing first row prefixed by device name. |
| Map-before-tunnel deferral | NVG-C 5; S | Hard eventual-active assertion after parent arrives. |
| Invalid fields/VSID/VLAN/key | NVG-C 6–7; S | vsid=0 branch can count absent/non-inactive status as accepted; constants are script assumptions. |
| Tunnel/map no-op reapply | NVG-C 8–9; K ifindex | Map churn recorded KNOWNBUG, which does not force failing exit. |
| Source-IP change / multiple maps / removal isolation | NVG-C 10–11; S/K | No packets in this suite. |
| Distinct device naming | NVG-C 12; S/K | Tests two names, not mathematical collision freedom; comment “exactly 15” for xnvcollision000 is inaccurate (14). |
| GRE key | NVG-C 13; K | Checks vsid<<8 if parser succeeds; unrecognized value warns, literal key KNOWNBUG. No wire capture. |
| Parent deletion with maps | NVG-C 14; S/K | Expects deferred deletion, not cascade as lab06 expects. |
| Orphans / nonexistent deletes / restart | NVG-C 15–18; S/K, optional restart | Missing-key DEL may emit no event, so no-op does not prove daemon handler ran. |
| IPv6 | NVG-C 19; S/K, warning/KNOWNBUG | Header gap claim and feature comparison Yes need versioned reconciliation. |
| Bridge absent | NVG-C 20 defined explanation / SKIP | Deliberately not exercised. |
| End-to-end maps / removal / isolation | NVGRE-01–06; P | Cross-subnet isolation and cascade assumptions need correction/clarification. |
| Restart / MTU | NVGRE-07 attempted P;08 informational | Remap address mismatch; no MTU pass/fail requirement. |

NVG-C cleanup searches old xnv-prefixed devices although current helper obtains
ng-hash device names from STATE_DB. Fatal paths can leave devices/config behind.
Several headings still describe collision/cascade/key bugs that test bodies
have already changed to different expected behavior. “Hash never collides” is
not established by checking two map names.

## Communication / Data-Plane Tests

### What the active cases actually assert

| Runner | Active vs defined | Packet evidence and qualifications |
|---|---|---|
| ACL | 16 / 20 | 01 baseline ping;02–06 ping drops with selected pass controls;08 destination TCP drop/control;11 port-range endpoints and outside-range control;15 forwarding;17 remove/restore. 07/09/10/12 contain traffic commands whose status is ignored or not converted to fail. 19 UDP and20 DSCP rely on aggregated action counter growth; not exact drop-action proof. |
| Mirror | 10 / 10 | Marker captures/absence for baseline, RX, reverse exclusion, BOTH, selective ACL, scope, removal, ERSPAN;09 status only best-effort;10 restart attempt. A captured payload proves a copy arrived, not correct ERSPAN headers. |
| Policer | 8 / 10 | 01 5-Mbit sr_tcm under 20-Mbit offered load;02 unbound h3 >12 Mbit;03 >20% loss from01 JSON;04 tr_tcm 5/15 with 30 offered expects near15;05 CIR5→10;07 port8-Mbit shaping;08 unclassified queue0 >18 while queue1 configured;09 PIR8→16 expects16. Default tolerance ±30%. |
| QoS | 8 / 8 | 01 DSCP10→Q1 increase;02 DSCP46→Q2 with Q1 unchanged;03 remap→Q3 increase;04 STRICT high>low;05 DWRR weight3>weight1 (ratio printed);06 overload loss>0;07 config PFC only;08 counter persistence/remap restart attempt. |
| NVGRE | 8 / 8 | 01 negative unmapped baseline;02 bidirectional ping;03 VSID9999 excluded;04 map remove/readd;05 two positive segments plus cross-subnet negatives;06 teardown;07 restart/remap;08 ~1450-byte ping only printed. |

ACL calls 13 (priority),14 (multiple rules),16 (modify),18 (restart) are commented
out. Policer06 (aclmgrd reconciliation) and10 (qosmgrd reconciliation) are also
commented out. These are not automatic runtime SKIP results; the summary's
denominator excludes them. Mirror includes no separate TX-only packet case.

### Harness reliability and isolation

All five run helpers disable errexit around a case and judge its result using
the shared FAILED flag rather than also collecting the function's command
status. The flag catches explicit fail calls in the parent shell, but not
every failing command. A flag mutation inside command substitution occurs in
a subshell and does not update the parent. Thus “case PASS” is not conclusive
without checking the assertion path. ACL/Mirror/Policer stop on a recorded
failure; QoS/NVGRE continue and compare final totals. Fixed sleeps replace
bounded readiness polling in many places.

Mirror negative captures can pass when no marker exists because capture failed;
capture health/count and a positive control should be established before
interpreting absence. Its shared /tmp marker counter and broad tcpdump process
kills also limit concurrent runs. MIRROR-02 combines port and ACL mirroring,
so receiving one copy does not distinguish which mechanism produced it.
MIRROR-09 only warns and searches “active”, which also occurs in “inactive”.

Policer/QoS iperf helpers suppress client errors and parse
`.end.sum_received // .end.sum` fields with zero defaults, without rejecting
`.error`. QoS04/05 run two clients toward the same single iperf3 server/port5201;
confirm both sessions actually ran concurrently before interpreting a bandwidth
winner. Setup does not robustly manage an already-running server.

QoS cleanup deletes the root qdisc before each configuration sequence, including
the harness cap installed in setup. Hence the README's concern about daemon
replacement is not the only way the cap disappears. Neither generic loss nor
a larger weighted flow proves correct scheduling/WRED semantics.

NVGRE05's cross-VLAN negatives use different /24 subnets with no demonstrated
route, so lack of a ping reply does not isolate an L2 segmentation failure.
NVGRE07 remaps VSID5000 to VLAN200 then expects h3 (10.1.0.3/24) to reach peer
10.0.0.50 without adjusting addressing/routes. This is a harness precondition
problem independent of whether the manager correctly remaps the VLAN.

Many restart cases do not establish that the manager truly stopped, and a
supervisor start failure may be ignored. Most setup scripts start missing
managers directly with docker exec -d; this does not register them with
supervisor. Kernel persistence during daemon downtime is distinct from
configuration replay, missed-delete reconciliation, container restart, and
full SONiC warm reboot. None should be substituted for another in reports.

### Stored results and logs

| File | Recorded observation | Evidence limit |
|---|---|---|
| ACL report.md | 2026-08-30:16 passed,13 failed,14/16/18 skipped | Attributes13 to old deployed binary before34b924ce; attribution not checked against source/runtime here. |
| Mirror report.md | 2026-08-29: printed10/10 but05/08/10 masked failures | Documents old acl-loader schema exception, manual wiring/startup and show requiring Docker; not current run. |
| ACL results/run_1788097900.log | Baseline01 fails,100% ping loss | Environment failure before feature checks. |
| ACL results/run_clean.log | Reaches restart, supervisor reports no such process | Stops with cleanup rc1; no complete passing suite. |
| ACL results/run_full_1788099417.log | Fails ACL-13 expected-forward ping | Captured priority-case failure, not independently reproduced. |
| ACL results/run_final_1788099989.log | Fails ACL-17 empty status vs Active | Name “final” does not mean passing/final truth. |
| ACL results/run_v2_1788100631.log | Same ACL-17 empty-status failure | Historical intermediate assertion expectation. |
| ACL results/run_v3_1788101208.log | Prints16/16 PASSED, cleanup rc0 | Four calls excluded; repeated show errors and weak assertions still limit result. |
| build-sonic-vs.log | Bookworm invocation, Trixie slave build, image-load completion | Reports BuildKit/buildx and cache-file errors; near end “Nothing to be done” for docker-sonic-vs target, then loads existing214M tar. Does not establish fresh SWSS image contents. |

The ACL logs repeatedly contain `sudo: docker: command not found` in diagnostic
show commands. Do not equate missing show output with absent tc programming.
There are no corresponding stored packet logs/reports for the current Policer,
QoS, or NVGRE suites in the inspected authored material. Historical QoS outcomes
in project-status.md are narrative evidence, not a newly captured run here.
Build logs may contain credential-bearing configuration: review/redact before
sharing or committing; no credential values are copied into this notebook.

## Build / Deployment Scripts

These eight files were inspected, not executed. Host scripts normally expect
the sibling sonic-buildimage repository or SONIC_BUILDIMAGE_ROOT override.
Component make paths inside the slave use `/sonic/src/...`. All use existing
source/configuration; there is no explicit copy of modified SWSS into a clean
build context in these helpers.

| Script | Purpose / exact internal build target | Output / deployment | Distro and SWITCHDEV_FLAG |
|---|---|---|---|
| scripts/build-orchagent.sh | `make -C /sonic/src/sonic-swss/orchagent orchagent -j…` in detected slave | Host binary copied to target /usr/bin/orchagent; supervisor restart | Existing slave/configure; no explicit distro or flag. |
| scripts/build-vlanmgr.sh | `make -C /sonic/src/sonic-swss/cfgmgr vlanmgrd -j…` | Binary copy and supervisor restart vlanmgrd | Same inherited build state; no explicit flag. |
| scripts/build-stp.sh | Build sonic-stp stpd and SWSS cfgmgr stpmgrd with make | Copy both binaries; stpd kill/nohup, stpmgrd supervisor restart | No explicit distro/flag. Not docker-stp image generation. |
| scripts/build-sonic-vs.sh | Optional make init/configure; `make target/docker-sonic-vs.gz` or `make target/sonic-vs.img.gz` | Docker archive loaded/tagged unless BUILD_ONLY; VM output alternative; no running-node replacement | No explicit BLDENV or SWITCHDEV_FLAG; inherits buildimage rules/config. |
| scripts/build-switchdev-lib.sh | Direct `dpkg-buildpackage -rfakeroot -b -us -uc -j…` on swss-common | libswsscommon and optional Python3 deb under /tmp/swss-switchdev-build; installs/restarts/verifies VS unless SWITCHDEV_NO_DEPLOY=1 | Bookworm image/debs; exports SWITCHDEV_FLAG=1 and DEB_BUILD_PROFILES="nopython2 noyangmod". Not SWSS or image rebuild. |
| scripts/run-sonic-vs.sh | No build; locate local image or load target/docker-sonic-vs.gz | Replaces named container with privileged standalone VS and host Docker socket mount | No flag/distro selection; whatever image contains. No data topology. |
| scripts/setup-environment.sh | Ubuntu host bootstrap, apt/pip/Docker, clone/init/repos/remotes | Host environment; not a SONiC artifact/test deployment | Ubuntu22.04/24.04 expectations; no explicit SWITCHDEV compile invocation. |
| scripts/lib/container-detect.sh | Shared Docker command/container detection and creation functions | Reuses/starts slave or creates privileged sonic-build mounting repo at /sonic | Can pick arbitrary matching slave; no validation of matching distro/mount/config. |

Usage from lab root is `bash scripts/<chosen-script>.sh`, with intentional
environment overrides. Help is handled by most component helpers via -h/--help;
bootstrap behavior is controlled by its documented environment skip variables.
Do not use a build-and-deploy helper for a run-only test request.

### Important build risks

1. Component helpers use `set -uo pipefail` without errexit and do not guard
   every make/copy/restart status. Existing binary presence can allow a failed
   compile followed by stale-binary deployment. Check actual return codes and
   source/artifact identity in a later authorized workflow.
2. A detected slave need not mount the requested repo at /sonic. Host-copy and
   container-build paths can refer to different checkouts. Explicit overrides
   reduce ambiguity but do not themselves validate mounts or ABI.
3. build-sonic-vs uses checked make failures, but artifact existence is not
   freshness. The stored log demonstrates a no-op image target followed by
   loading an existing tar. Source changes in SWSS are not proven included.
4. VM mode builds `.img.gz` but checks OUTPUT `.img`; inspect intended artifact
   contract before relying on this branch. Init's `.git` directory check also
   assumes a normal checkout rather than worktree/gitfile layout.
5. build-switchdev-lib binds the real swss-common source into a temporary
   privileged root build container, installs local dependencies with
   force-depends, and discards much build output. It deletes a fixed output
   directory and can leave build products in the bound source.
6. Its ABI preflight extracts target `/tmp/libswsscommon_1.0.0_amd64.deb`
   **before copying the newly built deb** there (lines183–197). It can check
   stale/missing input; absence of “not found” alone is not a valid ABI check.
7. It requires a running target even for SWITCHDEV_NO_DEPLOY=1. Its restart
   list omits the five new feature managers. Its “verification” executes
   **APPL_DB FLUSHDB**, waits five seconds, checks size/state/process/import,
   and prints kernel diagnostics. This is destructive and does not prove
   every APPL_DB writer is guarded or all features function.
8. Exporting SWITCHDEV_FLAG is evidence of an environment variable, not proof
   every required compiler received -DSWITCHDEV_FLAG. Recipes and binaries
   must be inspected next phase. Other helpers rely on existing configuration.
9. run-sonic-vs has `local tarball=...` at top level (line47), invalid outside
   a function; its image-missing branch can fail despite bash -n succeeding.
   It destroys/replaces the existing container and checks running status after
   a fixed sleep, not manager/Redis/port health.
10. setup-environment can modify host packages, Docker/group settings, remotes,
    and submodules. HTTPS fallback is hardcoded to a particular fork rather
    than derived from the requested SSH repository. Git-directory assumptions
    miss typical submodule gitfiles; unchecked failures can mislead summaries.
11. Image build passes account/password make arguments; these may appear in
    process arguments or build logs. Do not record real values in docs.
12. Loading a new Docker tag does not update existing Containerlab nodes.
    Deployment and verification remain separate authorized steps. No helper
    here proves compiled/deployed/tested identity end to end.

## Documentation Review

### Accurate or useful correspondence

- Five lab topologies and main traffic directions match their actual setup
  shapes. Mirror's separate monitor/collector and NVGRE's peer are real nodes.
- Coverage README correctly distinguishes its scripts from traffic tests.
- QoS README explicitly limits PFC claims; NVGRE README labels MTU informational.
- Mirror report honestly documents a misleading historical pass summary.
- VLAN readiness and kernel dual-write references explain the manual Linux
  workarounds present in setups, without proving their current necessity.
- SWITCHDEV bypass Appendix C explicitly limits the original zero-key result.
- The newer synchronization document explicitly supersedes sync_arch.md and
  syncd_arch.md; keep their historical content, avoid treating all three as
  independently authoritative current descriptions.

### Outdated or inconsistent

- Root quick start points at absent scripts/setup.sh.
- ACL README says netreplica image; YAML uses local docker-sonic-vs:latest.
- ACL/Mirror/Policer READMEs and library comments still mention colon-delimited
  ACL_RULE_TABLE/config acl update full; bodies use CONFIG_DB ACL_RULE JSON
  and config load. QoS/Policer apply-patch descriptions are similarly stale.
- ACL and Policer README coverage includes commented-out cases. QoS says 3:1
  while assertion only compares which flow is larger.
- NVGRE README assumes one device per tunnel and cascade teardown; NVG-C uses
  per-map STATE_DB dev and deferred parent deletion. Peer privilege caveat is
  already addressed in YAML. Key mismatch should not be “fixed” merely by
  making both ends agree if that would abandon the intended protocol.
- Mirror report's exact old runner implementation is no longer current, though
  failure propagation is still incomplete in the new FAILED-flag design.
- Comparison tables have no per-row tested revision/date. Their implementation
  claims, regression comments, and lab expectations conflict in WRED colors,
  mirror restart, NVGRE IPv6/encap/deletion, and ACL priority.
- app_db.md's keep-orchagent recommendation and switchdev_disable_plan.md's
  future-manager/drop-NVGRE scope do not represent the current lab inventory.
- Documentation mixes stock multi-container SONiC, single-container VS, and
  proposed hardware switchdev. “All CLI unchanged,” “all writes disabled,” and
  “kernel supports/does not support” claims require narrower platform/version
  scope and evidence rather than copying them into an accepted design.
- STP notes say all state is APPL_DB but a port-ID lifecycle bullet calls
  STP_VLAN_PORT_TABLE STATE_DB. They describe VLAN membership enforcement,
  while bypass notes describe bridge-link state and imply no STP dependency.
  PortInitDone/max-instance/FDB-flush/show dependencies remain review questions.
- sync_arch.md references VlanOrch while vlan.md/newer sync document explicitly
  put VLAN handling in PortsOrch. Newer documents also distinguish netlink
  from the older portsyncd STATE_DB-subscription chain.
- Some diagrams/key examples blur DB name, table separator, and pub/sub channel;
  “NOTIFICATIONS DB” wording should not be copied as a separate database.
- Wiki-style memory links such as [[session-progress]] are not local Markdown
  file links in this inventory. Resolve their external location before relying
  on them. Existing orchagent.md appended table is visibly incomplete.

No existing document was rewritten in this phase. These observations are
recorded here to preserve the user's one-file modification boundary.

## Potential Problems Found

Unchecked items are pending investigation/remediation, not authorization to fix.
Static script defects are separate from hypotheses about daemon behavior.

### Priority 1 — trustworthiness and safe execution

- [ ] P01: Make case result accounting reflect explicit assertions AND command
  failures; define how subshell errors propagate (all five run helpers).
- [ ] P02: Agree an invocation honoring deferred QOS-08; no current skip flag.
- [ ] P03: Establish both concurrent iperf sessions succeeded, reject JSON errors
  and inappropriate fallback measurements (qos_lib/policer_lib).
- [ ] P04: Preserve/measure intended congestion; QoS cleanup removes setup cap.
- [ ] P05: Separate daemon-stop proof, kernel persistence, missed updates and
  confirmed restart in restart tests; ensure recovery if supervisor unavailable.
- [ ] P06: Limit destructive cleanup to isolated test-owned objects; current
  QoS/Policer cleanup deletes whole configuration tables/root qdiscs, and
  standalone regressions delete entire hooks/routes without full restoration.
- [ ] P07: Remove stale-artifact false success from build/deploy workflows;
  validate slave mounts, make status, image/binary hashes and deployed identity.
- [ ] P08: Review switchdev-lib's pre-copy ABI check, ignored errors, missing
  feature-manager restarts, and destructive FLUSHDB “verification”.

### Priority 2 — assertion and expectation gaps

- [ ] P09: ACL07/09/10/12 need explicit traffic expectations;19/20 need exact
  matching drop evidence; aggregate action counters are not drop counters.
- [ ] P10: Reconcile ACL priority direction and distinguish defined-disabled
 13/14/16/18 from active coverage before reporting all ACL functionality tested.
- [ ] P11: Require healthy captures and isolate port-vs-ACL mirror producers;
  assert exact active status instead of substring/warning in MIRROR-09.
- [ ] P12: Resolve NVGRE parent-deletion contract across suites; fix07 addressing
  preconditions and strengthen05 isolation and08 MTU evidence when authorized.
- [ ] P13: Correct NVG-C old-prefix device checks/cleanup and bridge VLAN parser;
  decide strict treatment of unknown GRE-key parse/KNOWNBUG results.
- [ ] P14: Correct QoS backup HSET-as-removal assumptions and late scheduler
  cleanup; strengthen primary dependency and kernel assertions.
- [ ] P15: Align WRED color/enable expectations; distinguish generic loss from
  early-drop/ECN behavior and weighted ordering from intended ratios.
- [ ] P16: Add positive queue-shaper and BUM known/unknown traffic evidence;
  fix POL-C18 deletion-before-refcount-check and misleading schema header.
- [ ] P17: Clarify optional/skip paths and case-sensitive active status across
  standalone suites; count omitted/unverified checks explicitly.
- [ ] P18: Validate interface mapping, bridge readiness and VLAN membership
  without assuming manual wiring proves manager reconciliation.

### Priority 3 — maintainability and documentation

- [ ] P19: Address run-sonic-vs top-level local and VM .img/.img.gz mismatch.
- [ ] P20: Review host bootstrap gitfile/remote fallback/error handling before use.
- [ ] P21: Update stale README loader/image/case descriptions with dated evidence.
- [ ] P22: Version feature comparison rows and resolve conflicting historical
  architecture claims; do not silently accept obsolete plans.
- [ ] P23: Add bounded setup readiness and unique per-run temporary/capture
  files; broad pkill and shared names undermine parallel/repeated execution.
- [ ] P24: Review intentional log retention/redaction and generated-key exclusions
  before commits. Preserve existing logs until retention is agreed.

## Questions for Source-Code Review

Do not answer these by assuming the tests or comparison tables are correct.

- [ ] Where is logical SONiC-port to Linux-device translation performed, and
  does it match Containerlab ethN renaming, LAG expansion and dynamic changes?
- [ ] Which manager paths depend on PORT_TABLE readiness, PortInitDone,
  orchagent capabilities, syncd-created host interfaces or ASIC_DB state?
- [ ] Which APPL_DB writes/reads remain: ProducerStateTable, plain Table,
  NotificationProducer/Consumer, Python/raw Redis and pipelines? Does disabling
  them preserve required IPC/state and avoid invalid-selectable behavior?
- [ ] How is SWITCHDEV_FLAG propagated through swss-common, SWSS, sairedis,
  utilities, packages and Docker build rules? What binary evidence proves it?
- [ ] Are disabled daemons gated consistently in startup, supervisor critical
  process lists and image packaging? Are the five new managers supervised?
- [ ] Does aclmgrd match upstream ACL priority/update/delete, IPv4/IPv6 match,
  redirect/mirror/policer/rewrite and reference behavior? Are tc errors fatal
  to activation, and are status/counters tied to exact programmed objects?
- [ ] Does mirrormgrd provide actual SPAN/ERSPAN wire semantics, RX/TX/BOTH,
  source-less ACL sessions, refcounts and dynamic route/neighbor/FDB/LAG updates?
- [ ] Does policermgrd distinguish registry from enforcement ownership? Are
  units, sr/tr modes, colors, burst attributes, reference deletion and updates
  consistent with consumer managers and upstream PolicerOrch behavior?
- [ ] Is storm “unknown” determined by FDB lookup or simply multicast/unicast
  address class? What coverage distinguishes the intended behavior?
- [ ] Where does QoS ingress classification feed egress queue selection? Can
  egress-only PORT_QOS_MAP bindings used by the lab classify this traffic?
- [ ] What are queue0/default class, scheduler hierarchy, STRICT precedence,
  WRR/DWRR weights and CIR/PIR/CBS/PBS semantics versus QosOrch?
- [ ] Which WRED colors/enable/ECN fields are supported, ignored or rejected?
  Are dependent queues reprogrammed on profile/map/scheduler updates and deletes?
- [ ] What is NVGRE's encap return path for remote-any gretap, per-map identity,
  GRE key/FlowID handling, IPv6 branch, parent deletion and rollback contract?
- [ ] Are all managers' restart paths consistent for existing kernel state,
  lost kernel state, missing dependencies and config changed while down?
- [ ] How do ACL, Mirror, Policer and QoS share clsact filters/action IDs/root
  qdiscs without deleting or shadowing each other's objects?
- [ ] What replaces SAI name maps/counter producers for show/telemetry, and which
  limitations are VS-specific versus target-hardware driver limitations?
- [ ] For later VLAN/STP work, which APPL_DB capability/status/FDB-flush paths
  remain required despite kernel membership enforcement already existing?

## Next Phase

**Not started.** No redesign or SONiC source modification is approved by this
notebook. The next requested phase will be:

1. Inspect our modified sonic-swss source code and establish revision/diff scope.
2. Identify all SWITCHDEV_FLAG changes and actual build propagation.
3. Review each new/modified manager daemon and its startup/dependencies.
4. Compare with corresponding upstream XxxOrch behavior at an identified revision.
5. Compare actual capabilities against the assertions and gaps recorded here.

The smallest useful starting point is to record source/artifact identities and
resolve the test expectations that conflict (especially QoS08 scope, ACL
priority, WRED colors and NVGRE parent deletion) before using test failures to
justify manager changes. Any test-harness fixes, builds, deployment changes or
live runs require their own agreed scope.

## Inspection completion record

- [x] Recursively inventoried authored and generated lab material.
- [x] Inspected all shell scripts and topology definitions; reviewed docs and
  stored result/error context, with secret-bearing material excluded from output.
- [x] Distinguished config, reported-state, kernel and actual packet evidence.
- [x] Recorded file roles, topology mappings, coverage gaps, build risks and
  source-review questions without fixing scripts or reviewing sibling source.
- [x] Preserved existing documentation and tests; created this notebook only.
- [x] Parsed all 34 shell files with bash -n (syntax only). Existing unrelated
  doc/orchagent.md whitespace errors were observed and left untouched.

## ACL verification follow-up — 2026-09-06

The user agreed to record the following work for a future task, not implement it
now. This expands P01, P05, P09, P10, P17 and P18 rather than replacing them.

### Current evidence and its limits

SWSS branch `feature/mgrd_implementation`, commit `fdfcefb8`, was built and
deployed to the ACL SONiC-VS node. The 16 enabled ACL cases passed their existing
assertions; ACL-13/14/16/18 remained disabled. See the
[dated test report](containerlab_test/containerlab-acl-test/report-2026-09-06.md)
for artifact identities, invocation method, per-case evidence and raw-log links.
This demonstrates the tested behaviors in that prepared lab, not complete
aclmgrd feature correctness. Configuration presence, Active status, exact kernel
programming and verified packet outcomes must remain distinct evidence levels.

### Ordered implementation checklist

1. [ ] **Make failures reliably visible (P01/P09).** Capture unexpected command
   failures and propagate subshell errors. Replace unchecked expected-drop
   commands with explicit assertions, including ACL-07/09/10/12. Continue after
   each failed case, retain its evidence and return a failing overall status.
   Verify the harness reports failure for a failed configuration command, a
   missing tool and unexpected forwarding; none may silently count as PASS.
2. [ ] **Strengthen packet and kernel assertions (P09).** Assert each intended
   filter's match fields, direction, priority and action, not just the existence
   of any filter. Check stale-filter absence after updates/deletes. Associate
   counter deltas with the exact rule/action rather than summing all tc actions.
   Check sender/tool health and positive control traffic so broken connectivity
   or tools cannot masquerade as an expected drop. Strengthen UDP/DSCP evidence.
3. [ ] **Validate and enable lifecycle coverage (P05/P10).** Resolve ACL priority
   direction against the intended contract before enabling ACL-13; review and
   enable multiple-rule ACL-14 and modification ACL-16. Exercise create, update,
   delete and repeated operations. Review ACL-18 separately: prove daemon stop,
   kernel persistence, CONFIG_DB changes while down, successful restart and
   convergence; guarantee recovery after a failed restart assertion.
4. [ ] **Create an implementation-to-test feature matrix.** Inventory the actual
   manager's supported match fields, actions and table types and link each to
   configuration, kernel and packet tests. Include positive, invalid/unsupported,
   update and deletion behavior. Reuse relevant standalone coverage tests, but
   do not label their configuration/kernel checks as packet verification.
5. [ ] **Add missing packet coverage and interactions.** Cover implemented IPv6,
   egress ACL, redirect, mirror, policer and DSCP-rewrite behavior, with exact
   positive/negative controls. Test cross-manager references and shared tc hook
   ownership, dependency ordering and deletion without affecting unrelated rules.
   Mark unsupported features explicitly; do not invent support from test names.
6. [ ] **Separate setup assistance from daemon correctness (P18).** Add startup
   and dependency-readiness/reconciliation tests that do not rely on manually
   wiring ports into Bridge. Keep existing manually prepared packet tests as a
   separate category; they do not establish automatic port/VLAN startup.
7. [ ] **Improve diagnostics and reporting (P17/P21).** Investigate the observed
   `sudo: docker: command not found` diagnostic failures and character-by-character
   ACL port-binding display. Report diagnostic errors, weak assertions, skipped
   cases and unsupported features separately from packet failures and passes.

### Next smallest task / completion criteria

Start with the ACL runner and assertion helpers (items 1–2), without changing
manager behavior to satisfy weak tests. A completed strengthening task must show
that a deliberately failing assertion or prerequisite is recorded, later cases
still execute, cleanup runs, and the overall exit status is nonzero. Then rerun
the enabled cases against an identified deployed binary and retain per-case logs.
Only expand correctness claims when the feature matrix has corresponding reliable
evidence. No test/source changes were made as part of adding this follow-up.

# Three-Switch Network Test Agent

Added 2026-09-19 (Europe/Istanbul). This is the separately requested test-agent
implementation, **not** the cancelled full SONiC source/architecture review.
All earlier notes above remain historical and unchanged.

## Implementation

Created [network-test-agent/README.md](network-test-agent/README.md) and the
modular Python runner [sonic_test_agent.py](network-test-agent/sonic_test_agent.py).
Modules separate topology, bounded command transport, switch evidence, daemon
expectations, interfaces, database classification, readiness policy, STP graph
analysis, connectivity, reporting and opt-in failover.

Implemented:

- Containerlab YAML/resolved simple endpoint schema, manual Docker/SSH/console
  inventory, and GNS3 project/live-API discovery. Exactly three switches and
  three distinct links are required; no assumed triangle or hardcoded root.
- Per-command target/argv/stdout/stderr/return-code/timeout/duration evidence.
  All switch collection is read-only; no setup/build/cleanup script is run.
- CONFIG_DB/STATE_DB/APPL_DB reachability, allowlisted network tables, ASIC_DB
  key inventory, process/supervisor/container/systemd checks and kernel state.
- Current 11-manager switchdev profile; expected-disabled orchagent, syncd and
  swssconfig. Actual stpd/stpmgrd/mstpd and optional sync daemons are inventoried.
- Lane-based topology-port -> CONFIG_DB SONiC port -> existing Linux netdevice
  mapping, with explicit override and ambiguity rejection.
- Both ends of each link, admin/oper/carrier/MTU, bridge membership, VLAN domain,
  address realization and duplicate addresses. Structured LLDP chassis/port IDs
  are compared bidirectionally against the intended peer (cached evidence).
- A health report persisted **before** STP or packet tests. Critical failures
  block subsequent tests rather than disappearing into a log.
- PVST, same-region SONiC MST and native Linux STP structured evidence adapters;
  unknown/missing/unsupported data fails closed. Per-VLAN kernel forwarding
  accounts for STP's removal of VLAN membership. Root agreement and port roles
  are checked, then a connected cycle-free forwarding graph is required.
- Existing same-VLAN host connectivity only after stable STP; no endpoint pair
  is SKIP/INCOMPLETE, not PASS. Three FDB observations flag dynamic MAC moves.
- Explicit `--stp-failover`, gated by successful baseline STP/host/FDB checks;
  records recovery information and restores the selected link in finally.
  Restoration on interruption has a mocked regression test; **not live-tested**.
- Human-readable tables and JSON/Markdown reports under `reports/`.

Existing work reused: the first-phase notebook's evidence/safety findings,
Containerlab topology/endpoint conventions, diagnostics in the ACL/Mirror/
Policer/QoS/NVGRE scripts, `doc/stp.md` and the actual stpsync table fields, and
the image's lane-based port-init contract. Existing shell helpers combine
inspection with mutation/cleanup or assume one lab; they are not imported into
the read-only collector. Build helpers were inspected but not invoked.

## Initial tests and evidence

[Live report](reports/three-switch-2026-09-19/report.md),
[raw evidence](reports/three-switch-2026-09-19/evidence.json),
[terminal tables](reports/three-switch-2026-09-19/terminal.txt), and
[unit-test output](reports/three-switch-2026-09-19/unit-tests.txt).

- 40 automated unit/fixture tests passed. Coverage includes topology rejection,
  lane mapping/ambiguity, critical health failures, LLDP mismatch, no STP/ping
  after failed health, subprocess timeouts/errors, native JSON field names,
  MST same-region schema, root disagreement, kernel-versus-DB discrepancy,
  disconnected forests/cycles, and failover restoration on interruption.
- Live collector connected to **all three** GNS3 SONiC switches and returned
  structured evidence. The normal default workflow exited **1** with
  **PRE-TEST FAIL**, **STP NOT RUN**, and **OVERALL FAIL**.
- Initial GNS3 API lookup returned HTTP 401. Subsequent runs explicitly used
  the project file and authenticated serial consoles. Earlier connection runs
  exposed idle auto-logout; the console reader also now drains GNS3 replayed
  history before judging the current prompt. Credentials were not stored in
  project code or reports.
- No SONiC source/configuration changes, daemon/container restarts, port
  shutdowns, packet probes or failover tests were performed for this job.
  The earlier interactive checks in this conversation are separate evidence.

## Actual topology and current health

GNS3 project: `my_switchdev_091926`. Node labels abbreviate the shared
`SONiCmy-switchdev-190926-` prefix below. The discovered adapter-to-port mappings
and both directions of LLDP agree with this topology:

| Link | Endpoint A | Endpoint B | Carrier/mapping/LLDP |
|---|---|---|---|
| 1–2 | node 1 Ethernet0 | node 2 Ethernet0 | PASS |
| 2–3 | node 2 Ethernet4 | node 3 Ethernet0 | PASS |
| 1–3 | node 1 Ethernet4 | node 3 Ethernet4 | PASS |

All nodes report build `feature_switchdev.0-dirty-20260917.213514` and kernel
`6.12.41+deb13-sonic-amd64`. This identifies the reported image; it is not an
independent binary hash comparison against every current working-tree source.

| Check | Node 1 | Node 2 | Node 3 |
|---|---|---|---|
| Reachable shell/SONiC identity | PASS | PASS | PASS |
| 11 required kernel managers | PASS | PASS | PASS |
| orchagent/syncd/swssconfig absent | PASS | PASS | PASS |
| CONFIG_DB/STATE_DB/APPL_DB reachable | PASS | PASS | PASS |
| Both topology ports mapped/up with runtime state | PASS | PASS | PASS |
| APPL_DB content | 3 LLDP keys | 3 LLDP keys | 3 LLDP keys |
| ASIC_DB | empty | empty | empty |
| SWSS process-exit listener | FATAL | FATAL | FATAL |
| system-health/watchdog-control | failed | failed | failed |
| Inter-switch Linux bridge membership | absent | absent | absent |
| Common configured L2 VLAN | absent | absent | absent |
| STP configuration and stpd/stpmgrd process | absent | absent | absent |

## Failures found: product issues versus test prerequisites

- [ ] **P1 — SWSS listener failure.** All three supervisors report
  `supervisor-proc-exit-listener FATAL`. The collected watchdog file contains
  `# SAI orchagent watchdog is disabled; kernel managers use critical_processes.`
  Earlier logs in this session explicitly identify this line as invalid to the
  listener parser. Repair the product template/parser contract in a separate
  implementation task; do not suppress this check to make the agent pass.
- [ ] **P1 — Host health services fail.** Captured journals on all three nodes
  identify missing `/etc/sonic/vs_chassis_metadata.json`. Fix the VS image/platform
  initialization contract; a running forwarding manager does not make these
  service failures disappear.
- [ ] **P1 test prerequisite — This is not yet an L2/STP domain.** All six
  inter-switch ports lack bridge membership. CONFIG_DB has no common VLAN or
  STP configuration; stpd and stpmgrd are absent. The physical triangle is real,
  but it is not currently a bridged triangle in the selected test model. Do not
  describe the lack of a blocking port as a failed STP election: no STP test ran.
- [ ] **P2 test prerequisite — Addressing is cloned/routed.** Each node still
  has `10.0.0.0/31` on Ethernet0 and `10.0.0.2/31` on Ethernet4. Node1–node2
  duplicate `.0`, node1–node3 duplicate `.2`, and node2 Ethernet4 versus node3
  Ethernet0 are on different /31 subnets. An IPv4 routed test needs per-link
  addressing; an STP test needs a separately agreed L2/VLAN/endpoint design.
- [ ] **P2 test prerequisite — No external traffic endpoints in this GNS3
  triangle.** Add/configure controlled host endpoints separately to validate
  bridged forwarding. Link-local switch ping is not a replacement.

LLDP is **not a bug solely because it writes APPL_DB**. In the final snapshots,
all three have `LLDP_LOC_CHASSIS` and two `LLDP_ENTRY_TABLE` keys, no forwarding
keys. These keys are useful peer evidence. No SAI process was found running.
Extra configured VS ports absent from the nine actual data adapters are warnings
outside the topology rather than fabricated failures for nonexistent links.

## STP observations and missing diagnostics

STP convergence, root election, blocked-port selection, host forwarding, MAC
movement and failover remain **NOT RUN** on the live environment because health
prerequisites failed. Fixture successes validate the agent logic, not SONiC STP.

Limitations remain visible in README/report:

- Saved GNS3 topology plus matching cached LLDP is not a fresh BPDU/cable trace;
  the API authentication adapter remains future work.
- Only the selected VLAN is validated. RSTP implementations without the known
  SONiC tables and cross-region MST MASTER roles need dedicated adapters.
- No hardware offload evidence; this job uses software SONiC-VS.
- Full STP tie-break/path-cost conformance, BPDU captures, long-duration FDB
  monitoring, remote/multi-ASIC Containerlab variants and a durable failover
  recovery watchdog are future work. Current failover finally cannot survive
  SIGKILL, controller power loss or unrecoverable management loss.
- Read-only reports do not replace feature-specific ACL/mirror/policer/QoS/NVGRE
  enforcement tests. Running manager processes alone proves no such enforcement.

## Next sequence

1. Review the evidence and fix the listener/platform-health defects separately.
2. Agree the L2 VLAN, endpoint attachment and STP mode/startup plan; do not
   bridge the triangle first with STP absent.
3. Configure the approved test environment, then rerun the same agent with an
   existing selected `--vlan`. Keep failures enabled.
4. Obtain stable root/port/kernel graph and host connectivity evidence.
5. Only then request `--stp-failover`; keep console access and recovery records.
6. Extend live adapter/hardware coverage without broadening fixture-only claims.
