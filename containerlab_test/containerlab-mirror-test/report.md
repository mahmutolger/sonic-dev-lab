# Containerlab Mirror Test — Review & Update Report

Date: 2026-08-29

## Summary

Reviewed the containerlab mirror integration test (`containerlab-mirror-test/`), fixed it
to deploy, rebuilt `docker-sonic-vs`, and ran the suite against a live lab (with the
switchdev daemons started manually, since they aren't registered in supervisord).

**Result:** the suite runs and reports "10/10 PASSED", but that summary is unreliable
(the `fail()`/`run()` design masks mid-case failures). The **SPAN dataplane and
direction enforcement are correct**; the **ACL-based mirroring (selective + ERSPAN) is
broken** by the acl-loader rejecting the test's JSON format — the same blocker as the
ACL lab.

---

## Changes applied (exactly)

### `topology-mirror.yml`

| Before                                            | After                                                                        |
| ------------------------------------------------- | ---------------------------------------------------------------------------- |
| flat `nodes:` / `links:` at top level             | nested under `topology:` (containerlab 0.78 format)                          |
| `mgmt: network: sonic-mirror-mgmt`                | removed (default `172.20.20.0/24` collides with the existing `clab` network) |
| `settings: license: false`                        | removed (not a valid containerlab field)                                     |
| `sonic: kind: linux`                              | `kind: sonic-vs`                                                             |
| `sonic: image: netreplica/docker-sonic-vs:latest` | `image: docker-sonic-vs:latest`                                              |

Node set unchanged: `sonic, h1, h2, h3, mon, collector`, with 5 links
(`sonic:eth1..5` → h1/h2/h3/mon/collector). Port mapping assumption kept:
`eth1→Ethernet0, eth2→Ethernet4, eth3→Ethernet8, eth4→Ethernet12 (mon), eth5→Ethernet16 (collector)`.

### `setup-mirror.sh`

1. **VLAN members now untagged** (`-u`):
   ```diff
   - config vlan member add 100 Ethernet0
   + config vlan member add -u 100 Ethernet0    # (also Ethernet4, Ethernet8)
   ```

2. **Added manual L2 wiring** (same workaround as the ACL lab, because
   `portsyncd` leaves STATE_DB `PORT_TABLE` empty so `portmgrd`/`vlanmgrd` never
   bring the veths up or enslave them to the Bridge):
   ```
   ip link set Ethernet0/4/8/12/16 up
   ip link set Ethernet0/4/8 master Bridge
   bridge vlan add dev Ethernet0/4/8 vid 100 pvid untagged
   ```
   `Ethernet12` (mon) and `Ethernet16` (collector) are brought up but **not** bridged.

3. **ERSPAN L3 endpoint fallback** — added `ip addr add 172.16.99.2/30 dev Ethernet16`
   after the `config interface ip add` (since `intfmgrd` is affected by the same
   STATE_DB gap and may no-op).

### `run_mirror_tests.sh` / `mirror_lib.sh` (found during the run)

4. **Direction case** — `create_span_session ... RX`/`BOTH` → `rx`/`both` (the
   `config mirror_session span add` CLI only accepts lowercase `rx`/`tx`/`both`).

5. **JSON dir** — `write_mirror_json()` now `mkdir -p` the JSON dir in the container
   before `docker cp` (the dir only existed on the host).

6. **Marker uniqueness** — `next_marker()` used `CASE_COUNTER=$((CASE_COUNTER+1))`
   inside `$(…)`, which runs in a subshell, so the counter never persisted and every
   case emitted the same marker. Replaced with a file-based counter.

7. **MIRROR-03 UDP-listener fix** — the direction-enforcement case sent UDP to a
   *closed* port, so h1 replied with ICMP "port unreachable" that (a) is legitimately
   mirrored (ingress) and (b) quotes the UDP payload, carrying the marker into the
   capture. Added a silent `nc -u -l -p 7000` listener on h1 so no reverse reply is
   generated and the assertion is meaningful.

---

## Test run result

| Case                         | Result         | Notes                                                          |
| ---------------------------- | -------------- | -------------------------------------------------------------- |
| 01 baseline                  | ✅ pass         | no mirror, nothing captured                                    |
| 02 SPAN RX                   | ✅ pass         | mirror on ingress; marker captured                             |
| 03 direction enforcement     | ✅ pass         | after UDP-listener fix; reverse traffic correctly NOT mirrored |
| 04 SPAN BOTH                 | ✅ pass         | ingress+egress mirror                                          |
| 05 selective (ICMP-only ACL) | ❌ masked       | acl-loader `AttributeError` — ACL never loaded                 |
| 06 negative scope            | ✅ pass         | unbound port (h3) not mirrored                                 |
| 07 teardown                  | ✅ pass         | mirror removed                                                 |
| 08 ERSPAN                    | ❌ masked       | acl-loader `AttributeError` — ERSPAN binding never loaded      |
| 09 STATE_DB resolution       | ⚠️ best-effort | no hard assertion                                              |
| 10 reconciliation            | ❌ masked       | depends on ERSPAN (broken by acl-loader)                       |

The suite printed "10/10 PASSED" but cases 05/08/10 are masked failures.

---

## Root causes / blockers

### 1. switchdev daemons not registered in supervisord (build-level)

`mirrormgrd`/`aclmgrd` are installed but absent from `supervisord.conf` and not started
by `start.sh`. They were started **manually** (`docker exec -d … /usr/bin/mirrormgrd`,
`/usr/bin/aclmgrd`) to run the suite. Proper fix: register them + rebuild the image.

### 2. switchdev port/vlan management (build-level)

`portsyncd` leaves STATE_DB `PORT_TABLE` empty → ports not auto-configured (hence the
manual L2 workaround in `setup-mirror.sh`).

### 3. acl-loader rejects the test's JSON (test-level, shared with ACL lab)

`config acl update full` (acl-loader) throws
`AttributeError: 'openconfig_acl' object has no attribute '_parent'` on the
colon-delimited `ACL_TABLE:name` / `ACL_RULE_TABLE:table:rule` format. acl-loader
expects OpenConfig-shaped input. This breaks the ACL-based mirror cases (05 selective,
08/10 ERSPAN).

### 4. `fail()`/`run()` masking bug (test-level)

`run()` calls each case via `if "$@"`, disabling `set -e`, so `fail()` (`return 1`)
doesn't stop the case; the case often returns 0 and is counted PASS. The summary is
therefore unreliable.

### 5. `show mirror_session` depends on `docker`

`show` shells out to `docker` and prints `sudo: docker: command not found` in
single-container mode.

---

## Next steps

- [ ] Register the switchdev daemons in supervisord (or start them in `start.sh`),
      rebuild `docker-sonic-vs`, and re-run without the manual daemon start.
- [ ] Fix the acl-loader path — load ACL rules directly into CONFIG_DB (pipe-delimited
      `ACL_TABLE|name` / `ACL_RULE|table|rule` via `config load` or `redis-cli`) instead
      of `config acl update full`, so cases 05/08/10 exercise real mirroring.
- [ ] Fix the `fail()`/`run()` masking bug so a mid-case failure stops the case.
- [ ] Fix/replace `show mirror_session` so it doesn't depend on `docker`.
