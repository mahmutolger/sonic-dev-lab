# SONiC three-switch network test agent

A Python CLI that first determines whether three switchdev switches are ready
for a Layer-2/STP test. It collects evidence, prints tables, saves a health
report, and **does not send test traffic when the readiness or STP gate fails**.
It never repairs SONiC configuration or modifies SONiC source.

## Quick start for the current GNS3 project

Log in to all three consoles and leave each at an idle shell prompt. Keep other
console clients idle during a run. SONiC's idle logout can expire a session;
the agent will report that failure instead of guessing credentials.

From `sonic-dev-lab`:

```bash
python3 network-test-agent/sonic_test_agent.py \
  --topology /home/mahmut/GNS3/projects/my_switchdev_091926/my_switchdev_091926.gns3
```

The project file supplies the actual node names, console ports and triangle
links. GNS3 adapter `N` identifies its original `ethN`; matching **live lanemap
lanes to CONFIG_DB PORT lanes** resolves that to a SONiC name and an existing
Linux device. No Ethernet-number arithmetic is used. The filename above is an
example invocation, not a path embedded in the implementation.

For a read-only health report without subsequent STP/connectivity validation:

```bash
python3 network-test-agent/sonic_test_agent.py --topology /path/to/lab.gns3 --health-only
```

To prefer live GNS3 topology, add `--gns3-api http://127.0.0.1:3080` when the API
is accessible. HTTP errors, including authentication failures, stop discovery
and are recorded. The agent does not read GNS3 credentials from local files or
silently fall back after an API failure. An authenticated API adapter is future
work. Omitting `--gns3-api` explicitly uses the saved project and warns that
current cabling has not been independently confirmed. Both endpoints' runtime
carrier is still checked. Structured APPL_DB LLDP chassis/port IDs are checked against the peer's local
chassis and mapped port; mismatches fail. Missing LLDP warns. LLDP is cached
evidence, not a fresh packet capture; free-form show output is diagnostic only.

## Containerlab and explicit inventories

```bash
python3 network-test-agent/sonic_test_agent.py \
  --topology /path/to/triangle.clab.yml --switches sw1 sw2 sw3 --vlan 100

python3 network-test-agent/sonic_test_agent.py \
  --topology network-test-agent/inventory.example.json --vlan 100
```

Edit the example inventory before use; its SSH hosts are documentation
addresses. Inventory `nodes` can use `docker`, `ssh`, or `console` transports.
SSH uses BatchMode and strict known-host verification, never password prompts.
`sudo -n` is used for SSH/console by default; use `"sudo": false` for root
sessions. Docker commands run directly in the named container.

Containerlab YAML (including its resolved state YAML when it uses ordinary
`endpoints: ["node:port", ...]` links) is accepted. Exactly three SONiC nodes
and three unique inter-switch links are required. `--switches` resolves
ambiguous inventories. Docker names follow Containerlab's default
`clab-<lab>-<node>` convention unless a resolved `longname` is provided; use a
manual inventory for custom prefixes or other naming. Nonstandard link schemas,
LAG triangle links, multi-ASIC namespaces, and remote Containerlab controllers
need explicit adapters and are not silently inferred.

Optional mapping JSON has this shape:

```json
{
  "sw1:eth1": {"sonic": "Ethernet0", "linux": "Ethernet0"},
  "sw1:eth2": {"sonic": "Ethernet4", "linux": "Ethernet4"}
}
```

Pass it with `--mapping /path/to/mapping.json`. Explicit mappings are still
checked against live CONFIG_DB and existing netdevices. They identify an
operator assertion, not automatically proven physical peer identity.

## Requirements and command boundaries

- Controller: Python 3.9+; PyYAML only for YAML input (JSON/GNS3 use the standard
  library). Docker CLI for Containerlab, OpenSSH client for SSH.
- Switch: Python 3, SONiC's Python `redis` module and database configuration at
  `/var/run/redis/sonic-db/database_config.json`; `ip`, `bridge`, `tc`, `ps`.
- Sufficient read privileges through root or noninteractive sudo.
- GNS3 console transport is unencrypted and intended for trusted local lab
  networks. It executes in an **already authenticated** shell, without storing
  passwords. Login prompts and busy shells fail explicitly. GNS3 replays old
  output; the reader drains history before examining the current prompt.
- No packages are installed, build scripts invoked, configurations flushed,
  daemons restarted, or interfaces renamed by a normal run.

All subprocesses use argv, without shell pipelines or unchecked interpolation.
SSH and console shell transport use quoted/encoded arguments; the actual
commands run with `subprocess.run(..., shell=False)`. The remote collector
passes a fixed Python program in memory, leaving no script files on switches.
Only allowlisted networking DB tables are read; user/SNMP/credential tables
are excluded. Reports contain internal addresses and logs and should be
reviewed before sharing.

Each recorded command includes target, argv, stdout, stderr, return code,
timeout flag and elapsed time. Probe subcommands are bounded to 8 seconds;
remote snapshots to 180 seconds. Redis has connection/read timeouts and a
2,000-key/8-second scan cap. Incomplete critical evidence fails readiness.
Convergence has a configurable deadline (default 60 seconds), checked between
bounded snapshots; an in-flight snapshot can finish after that deadline and
causes a timeout result. `--interval` controls sampling, not an unbounded wait.

## Health policy

Each check is PASS, FAIL, WARN, SKIP or N/A with a reason and a critical flag.
A critical check must be PASS before STP starts. In particular an unresolved
mapping is shown as WARN **and blocks testing** because it is critical.

Critical prerequisites:

- All three nodes reachable and identifiable as SONiC; required tools and
  structured kernel diagnostics work.
- CONFIG_DB, STATE_DB and APPL_DB reachable with complete, parseable evidence.
- All 11 current kernel managers run; `orchagent`, `syncd` and `swssconfig` do
  not. A syncd **container** is compatible with a disabled syncd **daemon**.
- No FATAL/BACKOFF Supervisor process, no failed host systemd units. Optional
  services absent on a single-container VS are distinguished from failed ones.
- Every loop-facing port has a reliable mapping, admin/oper/carrier UP, matching
  configured admin/MTU, and corresponding healthy PORT_TABLE state. Every
  present extra logical port must also have runtime state. Unpopulated VS ports
  outside the triangle are warnings, not fake link failures.
- Both endpoints of every link are up with matching MTUs.
- A common configured VLAN and one existing bridge per switch. Loop-facing
  routed IP addresses are not accepted as an L2 test domain. Duplicate IPv4
  link addresses are explicitly reported.

`intfsyncd` is not required by this source/profile; `intfmgrd` is. `neighsyncd`
and `fpmsyncd` are discovered/reported, not assumed mandatory for L2/STP.
`stpd`, `stpmgrd`, and `mstpd` are inventoried before the STP-specific gate.
Restart counts are reported when available for containers; Supervisor does not
provide a cumulative daemon restart count. Observed failure lines are not
mislabelled as that count.

APP_DB is **not required to be empty**. LLDP chassis metadata and STP telemetry
are classified separately from forwarding tables. Remaining forwarding/unknown
keys are warnings requiring investigation; they do not prove a SAI process is
active. ASIC_DB content similarly cannot establish activity by itself.

All failures and warnings are visible in terminal output and the report. A
missing optional `show` diagnostic does not override kernel/DB evidence.

## STP validation and scope

No VLAN, bridge, root priority or STP mode is configured by this agent. Configure
an appropriate test domain separately. `--vlan` selects an existing common VLAN;
without it, exactly one common VLAN across all six endpoints is required.
Validation is explicitly **for that VLAN**, not a claim about every domain.

Supported structured evidence adapters:

- SONiC PVST: CONFIG_DB STP and STP_VLAN; APPL_DB STP_VLAN_TABLE and
  STP_VLAN_PORT_TABLE. Root/designated roles are derived from root_port and
  designated bridge, rather than hardcoding which node should win.
- SONiC MST: CONFIG_DB region and VLAN-instance mapping, APPL_DB
  STP_MST_INST_TABLE and STP_MST_PORT_TABLE. Same-region triangle only;
  mismatched region/mapping and boundary MASTER roles fail closed.
- Native Linux 802.1D: live bridge stp_state=1 and structured kernel bridge/port
  information. Userspace RSTP variants without these SONiC tables require a
  version-specific adapter; they are identified as unsupported, never passed
  by guessing roles. Live validation of these adapters remains necessary.

The agent checks all three bridge IDs, a common valid elected root, one root
port on each non-root switch, designated/root pairing on active links,
converged roles/states and actual kernel forwarding. It rejects cycles **and
partitioned forests**: the three-node forwarding graph must be a connected
tree. Two successive matching successful observations are required.

Kernel state is evaluated per selected VLAN. Our SONiC STP source can block
by **removing a VLAN membership**, even while the whole bridge port says
forwarding. This counts as blocked only with VLAN filtering enabled. Conversely,
a DB port marked blocking while the kernel can forward is a failure. Missing
APPL_DB telemetry under bypass cannot be replaced with a liveness-only PASS.
CONFIG untagged membership must have the kernel PVID/egress-untagged flags when
forwarding. Path cost/priority and raw bridge timers/root data are reported;
this is not a full reimplementation of every IEEE STP election tie-break.

After the graph passes, existing host pairs on different switches in the tested
VLAN and IPv4 subnet receive three unicast pings each way. Containerlab Linux
hosts and their access links are discovered from topology. For other providers,
use inventory `hosts` and `endpoints` as shown in the example. Access-port VLAN,
bridge and link state are verified before selecting a pair. No hosts are
created or configured. No usable pair means SKIP and overall INCOMPLETE, not a
forwarding success inferred from a switch link-local ping.

Three FDB snapshots bound a short movement observation window. Repeated moves
of a dynamic unicast MAC between loop-facing ports fail; a single move or
collection gap warns. Static, local/self and multicast entries are excluded.
Absence of movement in that window is not proof of long-term stability.

## Optional failover

```bash
python3 network-test-agent/sonic_test_agent.py \
  --topology /path/to/triangle.clab.yml --vlan 100 --stp-failover
```

This flag explicitly permits disruption **only after** health, stable STP,
host connectivity and FDB stability pass. It chooses a currently forwarding
link from the observed graph, records a recovery command, administratively
lowers one endpoint, confirms it is down, observes a different connected tree,
and repeats host connectivity. A `finally` block restores the original UP
state and verifies STP/connectivity again, including on Ctrl-C. A second
interrupt, SIGKILL, controller crash or lost management connectivity cannot be
handled by a Python finally block: use the saved `failover-recovery.json` on
the indicated switch. Out-of-band console/management access is essential.
No disruptive failover was run during initial deployment of this agent.

## Output and exit codes

A unique `reports/network-test-<UTC timestamp>/` directory contains:

- `report.md`: human-readable topology, per-switch daemon and interface tables,
  database/kernel checks, pre-test decision, STP/root/graph, connectivity/FDB,
  failures, warnings and final status.
- `evidence.json`: original snapshots, commands and detailed outcomes.
- Failover mode additionally writes recovery/result JSON before/after disruption.

`--report-dir` chooses a new directory; an existing directory is never
silently overwritten. Exit 0 means all requested applicable checks passed
(or an explicitly labelled HEALTH ONLY pass), 1 means failure, 3 means
incomplete validation, such as no host endpoints. STP NOT RUN is printed with
its gate reason. Reported WARNs remain visible even if they are noncritical.

## Reuse of existing lab work

The existing lab has five **single-switch** Containerlab topologies, not the
current three-switch GNS3 project. The new runner reads their schema and rejects
a one-switch topology for this job rather than silently fabricating a triangle.

- `todo_list.md`: evidence hierarchy, known startup/mapping issues, weak test
  assertion pitfalls and restart scope. Earlier findings remain intact.
- `doc/stp.md` plus source `sonic-stp/stpsync/stp_sync.cpp`: actual STP tables,
  mode names and per-VLAN kernel enforcement.
- Containerlab topology YAML and setup/IP scripts: topology and endpoint model.
- `acl_lib.sh`, `mirror_lib.sh`, `policer_lib.sh`, `qos_lib.sh`, `nvgre_lib.sh`
  and runners: networking diagnostics and packet-test knowledge. Their mutating
  setup/cleanup, direct shell interpolation and error-flag mechanisms are not
  imported into a read-only health runner.
- `scripts/lib/container-detect.sh` and build helpers: clarify build versus
  runtime containers. No build/deploy helper is invoked for inspection.
- Buildimage `switchdev-port-init.py`: lane-based mapping contract, reimplemented
  read-only here without importing or invoking the mutating initializer.

## Developer checks

```bash
python3 -m unittest discover -s network-test-agent/tests -v
```

Tests exercise topology rejection, mapping ambiguity, database/daemon failures,
strict traffic gating, connected-tree versus cycle/partition detection, root
agreement, kernel-versus-STP disagreement, MST schema, subprocess timeouts and
failover restoration on interruption. Fixture tests do not establish live STP
or LAN969x hardware correctness. Consult the dated notebook/report for actual
runtime evidence.
