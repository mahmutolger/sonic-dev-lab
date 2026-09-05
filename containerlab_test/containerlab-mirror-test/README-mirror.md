# SONiC Mirror (SPAN/ERSPAN) Integration Test Lab

Communication-layer tests for `mirrormgrd`, modeled on the ACL lab's structure.

## Topology

```
   h1 10.0.0.1        h3 10.0.0.3
        |                   |
   Ethernet0           Ethernet8
        |                   |
       +---------------------+
       |      SONiC-VS       |
       |     switchdev       |
       +---------------------+
        |         |         |
   Ethernet4  Ethernet12 Ethernet16
        |         |         |
  h2 10.0.0.2    mon    collector
                (SPAN)   172.16.99.1/30
                        (ERSPAN, switch side
                         Ethernet16 = 172.16.99.2/30)
```

- `h1`/`h2`/`h3` are bridged together (VLAN 100), same as the ACL lab.
- `mon` is a dedicated SPAN destination port -- deliberately **not** a VLAN
  member, so mirrored frames don't loop back into the bridge domain.
- `collector` is an L3-only ERSPAN endpoint on a /30 directly attached to the
  switch, so GRE-encapsulated mirror traffic routes to it without needing
  any extra routing config.

Port mapping (same caveat as the ACL lab -- **verify with `show interfaces
status`**, don't trust this blindly):
- eth1 -> Ethernet0 (h1), eth2 -> Ethernet4 (h2), eth3 -> Ethernet8 (h3)
- eth4 -> Ethernet12 (mon), eth5 -> Ethernet16 (collector)

## Run

```bash
containerlab deploy -t topology-mirror.yml
./setup-mirror.sh
./run_mirror_tests.sh
```

## How assertions work

Rather than trying to fully decode SPAN/ERSPAN frames (tcpdump's ERSPAN
support is build-dependent), each test sends a UDP packet whose payload is a
unique per-case marker string, then greps the raw ASCII capture on the
monitor/collector host for that marker. This survives GRE/ERSPAN
encapsulation untouched since nothing is encrypted, and avoids depending on
tcpdump's protocol decoder being ERSPAN-aware. Outer-header field checks
(TTL/DSCP) are provided as a best-effort helper (`capture_outer_ip_fields`)
since that part IS decoder-dependent and more likely to need adjustment to
your environment.

## Coverage

01. Baseline -- no mirror configured, nothing captured anywhere (negative control)
02. SPAN, direction=RX -- data path unaffected, copy lands on `mon`
03. SPAN direction enforcement -- RX-only session does NOT capture the return path
04. SPAN direction=BOTH -- return path now captured
05. Selective mirroring by ACL match (ICMP-only rule) vs. non-matching traffic
06. Negative scope -- traffic from an unbound port (h3) is never mirrored
07. Teardown -- removing the MIRROR rule/session stops mirroring, data path unaffected
08. ERSPAN basic -- GRE-tunneled copy reaches the L3 collector, data path unaffected
09. ERSPAN session STATE_DB resolution status (best-effort -- schema may differ)
10. Reconciliation -- kernel-level mirror state survives `mirrormgrd` being killed;
    config changes made while it's down apply only after restart

## Known assumptions to verify against your actual mirrormgrd

- `config mirror_session span/erspan add|remove` is assumed to still be the
  stock sonic-utilities CLI, just with mirrormgrd replacing the backend
  consumer. If mirrormgrd expects a different session-creation path, swap
  `create_span_session`/`create_erspan_session`/`delete_mirror_session` in
  `mirror_lib.sh`.
- The `MIRROR_ACTION` field name on the ACL rule -- some SONiC versions
  differentiate `MIRROR_INGRESS_ACTION`/`MIRROR_EGRESS_ACTION` instead. Check
  which your `aclmgrd` actually looks for.
- Same `ACL_TABLE:name` / `ACL_RULE_TABLE:table:rule` colon-delimited
  CONFIG_DB key format as your existing `acl_lib.sh`, for consistency --
  carries the same unresolved schema-verification flag noted for that lab.
- `mirrormgrd` as the exact supervisor/process name in case_10 -- adjust if
  yours differs.
