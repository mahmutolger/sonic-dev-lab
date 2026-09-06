# SONiC NVGRE Tunnel (nvgretunnelmgrd) Integration Test Lab

Communication-layer tests for `nvgretunnelmgrd`, modeled on the ACL/mirror/
QoS/policer labs. Read the caveat below before anything else -- it's the one
thing most likely to make every single case fail identically.

## The one thing to get right first: VSID <-> GRE key encoding

RFC 7637 packs NVGRE's 24-bit VSID into the high bits of the GRE header's
32-bit key field (low 8 bits are a FlowID). Linux's `ip link ... type
gretap ... key <K>` takes a raw 32-bit value with no NVGRE awareness --
whatever `nvgretunnelmgr.cpp` does internally to turn a configured VSID into
that 32-bit key has to match what the test harness's peer container puts in
its own `key` field, or the two sides simply never agree on a tunnel and
every case looks identical to the negative baseline (NVGRE-01).

`nvgre_lib.sh`'s `vsid_to_gre_key()` defaults to the RFC convention
(`vsid << 8`). If your implementation encodes it differently, that's the one
function to fix -- everything downstream of it doesn't care how the key was
built, only that both ends agree.

## Topology

```
  h1 10.0.0.1  h2 10.0.0.2        h3 10.1.0.3
       |            |                  |
  Ethernet0    Ethernet4          Ethernet8
   (VLAN 100 -- primary)          (VLAN 200 -- second segment,
       |            |              used only for the dual-VSID case)
       +------------+------+------------+
                    |      |
              +-------------+
              |   SONiC-VS  |
              +-------------+
                    |
              Ethernet12 (L3 underlay, 172.16.98.2/30)
                    |
                  peer (172.16.98.1/30)
           builds its own gretap devices here,
           one per VSID under test
```

`peer` is the actual protocol partner under test, not a traffic generator --
it constructs real NVGRE-encapsulated frames via its own `gretap` netdevs and
puts test-host IPs directly on them, so a successful ping from `h1` to a peer
gretap address is a genuine end-to-end decap+bridge round trip, and (since
Linux `gretap` devices are inherently bidirectional once up) implicitly
exercises encap back to the peer too.

## Run

```bash
containerlab deploy -t topology-nvgre.yml
./setup-nvgre.sh
./run_nvgre_tests.sh
```

## Coverage

01. Baseline -- no tunnel configured, peer's traffic is never decapped (negative control)
02. Basic decap -- VSID 5000 -> VLAN 100 map, h1 <-> peer reachable both directions
03. Unmapped VSID isolation -- a VSID with no tunnel-map entry never bridges in
04. Map removal/re-add -- forwarding stops/resumes without recreating the tunnel
05. Dual-VSID isolation -- two live, correctly-mapped VSIDs (100/5000, 200/6000)
    stay properly separated, cross-checked in both directions
06. Full tunnel teardown -- removing NVGRE_TUNNEL itself tears down the kernel
    gretap device, not just stops forwarding with a stale netdev left behind
07. Reconciliation -- kernel decap state survives `nvgretunnelmgrd` dying; a
    VSID remap made while it's down only converges after restart
08. MTU/fragmentation at ~1450-byte payload -- **informational only**, not
    asserted, since expected behavior depends on underlay MTU config this
    harness doesn't control

## Known assumptions to verify against your actual nvgretunnelmgrd

- **VSID-to-GRE-key encoding** (see above) -- the single biggest risk.
- `config nvgre-tunnel add/remove` and `config nvgre-tunnel-map add/remove`
  are assumed to still be the stock sonic-utilities CLI per the NVGRE
  tunnel HLD, with nvgretunnelmgrd only replacing the backend consumer.
- One gretap device per tunnel is assumed (case_02/case_06 check for its
  presence/absence directly via `ip -d link show type gretap`). If your
  implementation creates one device per VSID instead, or uses a different
  mechanism for multi-VSID demuxing on a single device, `gretap_device_exists()`
  and case_06's teardown check need adjusting to match.
- The peer container may need `privileged: true` in `topology-nvgre.yml` if
  `ip link add type gretap` fails with a permissions error -- containerlab's
  default linux-kind capabilities aren't guaranteed to include what's needed,
  depending on your containerlab version.
- `nvgretunnelmgrd` as the exact supervisor/process name in case_07 --
  adjust if yours differs.
