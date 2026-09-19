# SONiC Three-Switch Network Test

Timestamp: 2026-09-19T19:10:44.970718+00:00

**PRE-TEST RESULT: FAIL**

**OVERALL RESULT: FAIL**

## Topology

Source: /home/mahmut/GNS3/projects/my_switchdev_091926/my_switchdev_091926.gns3

| Endpoint A | Endpoint B | Result | Reason |
| --- | --- | --- | --- |
| {"node": "SONiCmy-switchdev-190926_2-1", "port": "eth1", "adapter": 1} | {"node": "SONiCmy-switchdev-190926_2-3", "port": "eth1", "adapter": 1} | FAIL | One or both endpoints missing/down/unresolved |
| {"node": "SONiCmy-switchdev-190926_2-1", "port": "eth2", "adapter": 2} | {"node": "SONiCmy-switchdev-190926_2-2", "port": "eth2", "adapter": 2} | FAIL | One or both endpoints missing/down/unresolved |
| {"node": "SONiCmy-switchdev-190926_2-3", "port": "eth2", "adapter": 2} | {"node": "SONiCmy-switchdev-190926_2-2", "port": "eth1", "adapter": 1} | FAIL | One or both endpoints missing/down/unresolved |

## Readiness summary

| Switch | Health | Critical blockers |
| --- | --- | --- |
| SONiCmy-switchdev-190926_2-1 | FAIL | 4 |
| SONiCmy-switchdev-190926_2-2 | FAIL | 4 |
| SONiCmy-switchdev-190926_2-3 | FAIL | 4 |

## Switch identities

| Switch | Connection | Hostname | Kernel | Version |
| --- | --- | --- | --- | --- |
| SONiCmy-switchdev-190926_2-1 | {"transport": "console", "host": "127.0.0.1", "port": 5006} | sonic | 6.12.41+deb13-sonic-amd64 | ---<br>build_version: 'feature_switchdev.0-dirty-20260919.193818'<br>debian_version: '13.7'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Sat Sep 19 16:48:05 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926_2-2 | {"transport": "console", "host": "127.0.0.1", "port": 5000} | sonic | 6.12.41+deb13-sonic-amd64 | ---<br>build_version: 'feature_switchdev.0-dirty-20260919.193818'<br>debian_version: '13.7'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Sat Sep 19 16:48:05 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926_2-3 | {"transport": "console", "host": "127.0.0.1", "port": 5002} | sonic | 6.12.41+deb13-sonic-amd64 | ---<br>build_version: 'feature_switchdev.0-dirty-20260919.193818'<br>debian_version: '13.7'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Sat Sep 19 16:48:05 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |

## SONiCmy-switchdev-190926_2-1 daemon health

| Daemon | Expected | Actual | PID | Supervisor | Result | Reason / recent errors |
| --- | --- | --- | --- | --- | --- | --- |
| aclmgrd | RUNNING | RUNNING | [2816] | [["swss", "RUNNING", "pid 70, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| bgpcfgd | DISCOVERED/OPTIONAL | RUNNING | [3699] | [["bgp", "RUNNING", "pid 62, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| bgpd | DISCOVERED/OPTIONAL | RUNNING | [3697] | [["bgp", "RUNNING", "pid 60, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| bgpmon | DISCOVERED/OPTIONAL | RUNNING | [3700] | [["bgp", "RUNNING", "pid 63, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| caclmgrd | DISCOVERED/OPTIONAL | RUNNING | [1268] | [] | PASS | Process/supervisor observed; [] |
| chassis_db_init | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["pmon", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dependent-startup | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 06:23 PM"], ["mgmt-framework", "EXITED", "Sep 19 06:23 PM"], ["lldp", "EXITED", "Sep 19 06:24 PM"], ["eventd", "EXITED", "Sep 19 06:19 PM"], ["gbsyncd", "EXITED", "Sep 19 06:19 PM"], ["bgp", "EXITED", "Sep 19 06:19 PM"], ["radv", "EXITED", "Sep 19 06:19 PM"], ["gnmi", "EXITED", "Sep 19 06:19 PM"], ["syncd", "EXITED", "Sep 19 06:19 PM"], ["teamd", "EXITED", "Sep 19 06:19 PM"], ["sysmgr", "EXITED", "Sep 19 06:19 PM"], ["swss", "EXITED", "Sep 19 06:19 PM"], ["pmon", "EXITED", "Sep 19 06:19 PM"], ["database", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dialout | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3535, uptime 0:50:57"]] | PASS | Process/supervisor observed; [] |
| eventd | DISCOVERED/OPTIONAL | RUNNING | [3681] | [["eventd", "RUNNING", "pid 29, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| eventdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["eventd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| flushdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["database", "EXITED", "Sep 19 06:24 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| fpmsyncd | DISCOVERED/OPTIONAL | RUNNING | [3701] | [["bgp", "RUNNING", "pid 64, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| gbsyncdmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["gbsyncd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| gnmi-native | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3343, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| intfmgrd | RUNNING | RUNNING | [2817] | [["swss", "RUNNING", "pid 71, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| intfsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | No intfsyncd required here; intfmgrd handles kernel interface configuration; [] |
| lldp-syncd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 37, uptime 0:46:49"]] | PASS | Process/supervisor observed; [] |
| lldpd | DISCOVERED/OPTIONAL | RUNNING | [7381, 7383] | [["lldp", "RUNNING", "pid 31, uptime 0:46:51"]] | PASS | Process/supervisor observed; [] |
| lldpmgrd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 41, uptime 0:46:47"]] | PASS | Process/supervisor observed; [] |
| mgmtd | DISCOVERED/OPTIONAL | RUNNING | [3660] | [["bgp", "RUNNING", "pid 43, uptime 0:50:53"]] | PASS | Process/supervisor observed; [] |
| mirrormgrd | RUNNING | RUNNING | [2820] | [["swss", "RUNNING", "pid 72, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| mstpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| nbrmgrd | RUNNING | RUNNING | [2822] | [["swss", "RUNNING", "pid 74, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| neighsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Omitted from current kernel-manager profile; nbrmgrd is required; [] |
| nvgretunnelmgrd | RUNNING | RUNNING | [2827] | [["swss", "RUNNING", "pid 75, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| orchagent | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| policermgrd | RUNNING | RUNNING | [2832] | [["swss", "RUNNING", "pid 79, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| portmgrd | RUNNING | RUNNING | [2837] | [["swss", "RUNNING", "pid 84, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| portsyncd | RUNNING | RUNNING | [2753] | [["swss", "RUNNING", "pid 67, uptime 0:51:06"]] | PASS | Process/supervisor observed; [] |
| qosmgrd | RUNNING | RUNNING | [2846] | [["swss", "RUNNING", "pid 89, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| rebootbackend | DISCOVERED/OPTIONAL | RUNNING | [2723] | [["sysmgr", "RUNNING", "pid 18, uptime 0:51:08"]] | PASS | Process/supervisor observed; [] |
| redis | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 45, uptime 0:51:23"]] | PASS | Process/supervisor observed; [] |
| redis_bmp | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 46, uptime 0:51:23"]] | PASS | Process/supervisor observed; [] |
| rest-server | DISCOVERED/OPTIONAL | RUNNING | [] | [["mgmt-framework", "RUNNING", "pid 21, uptime 0:46:55"]] | PASS | Process/supervisor observed; [] |
| rsyslogd | DISCOVERED/OPTIONAL | RUNNING | [1226, 2715, 2716, 2739, 2773, 2778, 2779, 2810, 3501, 3633, 3646, 3651, 7321, 7334, 7375, 9844] | [["stp", "RUNNING", "pid 19, uptime 0:33:20"], ["snmp", "RUNNING", "pid 26, uptime 0:46:52"], ["mgmt-framework", "RUNNING", "pid 16, uptime 0:46:55"], ["lldp", "RUNNING", "pid 21, uptime 0:46:56"], ["eventd", "RUNNING", "pid 23, uptime 0:50:53"], ["gbsyncd", "RUNNING", "pid 16, uptime 0:50:54"], ["bgp", "RUNNING", "pid 38, uptime 0:50:53"], ["radv", "RUNNING", "pid 21, uptime 0:51:03"], ["gnmi", "RUNNING", "pid 2778, uptime 0:51:04"], ["syncd", "RUNNING", "pid 17, uptime 0:51:07"], ["teamd", "RUNNING", "pid 21, uptime 0:51:05"], ["sysmgr", "RUNNING", "pid 17, uptime 0:51:08"], ["swss", "RUNNING", "pid 61, uptime 0:51:08"], ["pmon", "RUNNING", "pid 26, uptime 0:51:05"], ["database", "RUNNING", "pid 96, uptime 0:51:22"]] | PASS | Process/supervisor observed; [] |
| snmp-subagent | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 32, uptime 0:46:50"]] | PASS | Process/supervisor observed; [] |
| snmpd | DISCOVERED/OPTIONAL | RUNNING | [7380] | [["snmp", "RUNNING", "pid 31, uptime 0:46:52"]] | PASS | Process/supervisor observed; [] |
| start | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 06:23 PM"], ["mgmt-framework", "EXITED", "Sep 19 06:23 PM"], ["lldp", "EXITED", "Sep 19 06:23 PM"], ["eventd", "EXITED", "Sep 19 06:19 PM"], ["gbsyncd", "EXITED", "Sep 19 06:19 PM"], ["radv", "EXITED", "Sep 19 06:19 PM"], ["gnmi", "EXITED", "Sep 19 06:19 PM"], ["teamd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; ['2026-09-19 18:19:47,308 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| start.sh | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["stp", "EXITED", "Sep 19 06:37 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| staticd | DISCOVERED/OPTIONAL | RUNNING | [3696] | [["bgp", "RUNNING", "pid 59, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| staticroutebfd | DISCOVERED/OPTIONAL | RUNNING | [3702] | [["bgp", "RUNNING", "pid 65, uptime 0:50:51"]] | PASS | Process/supervisor observed; [] |
| stormond | DISCOVERED/OPTIONAL | RUNNING | [3002] | [["pmon", "RUNNING", "pid 32, uptime 0:51:03"]] | PASS | Process/supervisor observed; [] |
| stpd | DISCOVERED/OPTIONAL | RUNNING | [9850] | [["stp", "RUNNING", "pid 25, uptime 0:33:19"]] | PASS | Process/supervisor observed; [] |
| stpmgrd | DISCOVERED/OPTIONAL | RUNNING | [13121] | [["stp", "RUNNING", "pid 197, uptime 0:20:13"]] | PASS | Process/supervisor observed; [] |
| supervisor-proc-exit-listener | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 17, uptime 0:46:54"], ["lldp", "RUNNING", "pid 18, uptime 0:46:57"], ["eventd", "RUNNING", "pid 20, uptime 0:50:54"], ["gbsyncd", "RUNNING", "pid 13, uptime 0:50:55"], ["bgp", "RUNNING", "pid 35, uptime 0:50:54"], ["radv", "RUNNING", "pid 16, uptime 0:51:05"], ["gnmi", "RUNNING", "pid 2756, uptime 0:51:05"], ["syncd", "RUNNING", "pid 14, uptime 0:51:08"], ["teamd", "RUNNING", "pid 15, uptime 0:51:06"], ["sysmgr", "RUNNING", "pid 14, uptime 0:51:09"], ["swss", "FATAL", "Exited too quickly (process log may have details)"], ["pmon", "RUNNING", "pid 23, uptime 0:51:07"], ["database", "RUNNING", "pid 95, uptime 0:51:22"]] | FAIL | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')]; ['2026-09-19 18:19:44,148 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 18:19:47,308 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 18:19:47,308 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| swssconfig | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| syncd | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| teammgrd | DISCOVERED/OPTIONAL | RUNNING | [2787] | [["teamd", "RUNNING", "pid 26, uptime 0:51:05"]] | PASS | Process/supervisor observed; [] |
| teamsyncd | DISCOVERED/OPTIONAL | RUNNING | [3069] | [["teamd", "RUNNING", "pid 30, uptime 0:51:03"]] | PASS | Process/supervisor observed; [] |
| tlm_teamd | DISCOVERED/OPTIONAL | RUNNING | [2788] | [["teamd", "RUNNING", "pid 27, uptime 0:51:05"]] | PASS | Process/supervisor observed; [] |
| vlanmgrd | RUNNING | RUNNING | [2865] | [["swss", "RUNNING", "pid 95, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| vrfmgrd | RUNNING | RUNNING | [2877] | [["swss", "RUNNING", "pid 99, uptime 0:51:04"]] | PASS | Process/supervisor observed; [] |
| waitfor_lldp_ready | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["lldp", "EXITED", "Sep 19 06:23 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| zebra | DISCOVERED/OPTIONAL | RUNNING | [3661] | [["bgp", "RUNNING", "pid 44, uptime 0:50:53"]] | PASS | Process/supervisor observed; [] |
| zsocket | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["bgp", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |

Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. Container restart counts are in raw snapshots.

## SONiCmy-switchdev-190926_2-2 daemon health

| Daemon | Expected | Actual | PID | Supervisor | Result | Reason / recent errors |
| --- | --- | --- | --- | --- | --- | --- |
| aclmgrd | RUNNING | RUNNING | [3007] | [["swss", "RUNNING", "pid 70, uptime 0:51:01"]] | PASS | Process/supervisor observed; [] |
| bgpcfgd | DISCOVERED/OPTIONAL | RUNNING | [3724] | [["bgp", "RUNNING", "pid 61, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| bgpd | DISCOVERED/OPTIONAL | RUNNING | [3722] | [["bgp", "RUNNING", "pid 59, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| bgpmon | DISCOVERED/OPTIONAL | RUNNING | [3725] | [["bgp", "RUNNING", "pid 62, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| caclmgrd | DISCOVERED/OPTIONAL | RUNNING | [1269] | [] | PASS | Process/supervisor observed; [] |
| chassis_db_init | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["pmon", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dependent-startup | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 06:24 PM"], ["mgmt-framework", "EXITED", "Sep 19 06:24 PM"], ["lldp", "EXITED", "Sep 19 06:24 PM"], ["eventd", "EXITED", "Sep 19 06:20 PM"], ["gbsyncd", "EXITED", "Sep 19 06:19 PM"], ["bgp", "EXITED", "Sep 19 06:19 PM"], ["gnmi", "EXITED", "Sep 19 06:19 PM"], ["radv", "EXITED", "Sep 19 06:19 PM"], ["syncd", "EXITED", "Sep 19 06:19 PM"], ["teamd", "EXITED", "Sep 19 06:19 PM"], ["sysmgr", "EXITED", "Sep 19 06:19 PM"], ["swss", "EXITED", "Sep 19 06:19 PM"], ["pmon", "EXITED", "Sep 19 06:20 PM"], ["database", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dialout | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3513, uptime 0:50:55"]] | PASS | Process/supervisor observed; [] |
| eventd | DISCOVERED/OPTIONAL | RUNNING | [3708] | [["eventd", "RUNNING", "pid 30, uptime 0:50:48"]] | PASS | Process/supervisor observed; [] |
| eventdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["eventd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| flushdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["database", "EXITED", "Sep 19 06:24 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| fpmsyncd | DISCOVERED/OPTIONAL | RUNNING | [3726] | [["bgp", "RUNNING", "pid 63, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| gbsyncdmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["gbsyncd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| gnmi-native | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3282, uptime 0:50:57"]] | PASS | Process/supervisor observed; [] |
| intfmgrd | RUNNING | RUNNING | [3008] | [["swss", "RUNNING", "pid 71, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| intfsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | No intfsyncd required here; intfmgrd handles kernel interface configuration; [] |
| lldp-syncd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 35, uptime 0:46:37"]] | PASS | Process/supervisor observed; [] |
| lldpd | DISCOVERED/OPTIONAL | RUNNING | [7337, 7339] | [["lldp", "RUNNING", "pid 29, uptime 0:46:39"]] | PASS | Process/supervisor observed; [] |
| lldpmgrd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 39, uptime 0:46:35"]] | PASS | Process/supervisor observed; [] |
| mgmtd | DISCOVERED/OPTIONAL | RUNNING | [3687] | [["bgp", "RUNNING", "pid 42, uptime 0:50:50"]] | PASS | Process/supervisor observed; [] |
| mirrormgrd | RUNNING | RUNNING | [3009] | [["swss", "RUNNING", "pid 72, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| mstpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| nbrmgrd | RUNNING | RUNNING | [3010] | [["swss", "RUNNING", "pid 73, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| neighsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Omitted from current kernel-manager profile; nbrmgrd is required; [] |
| nvgretunnelmgrd | RUNNING | RUNNING | [3023] | [["swss", "RUNNING", "pid 75, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| orchagent | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| policermgrd | RUNNING | RUNNING | [3026] | [["swss", "RUNNING", "pid 77, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| portmgrd | RUNNING | RUNNING | [3032] | [["swss", "RUNNING", "pid 79, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| portsyncd | RUNNING | RUNNING | [2795] | [["swss", "RUNNING", "pid 68, uptime 0:51:03"]] | PASS | Process/supervisor observed; [] |
| qosmgrd | RUNNING | RUNNING | [3044] | [["swss", "RUNNING", "pid 81, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| rebootbackend | DISCOVERED/OPTIONAL | RUNNING | [2729] | [["sysmgr", "RUNNING", "pid 18, uptime 0:51:05"]] | PASS | Process/supervisor observed; [] |
| redis | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 44, uptime 0:51:20"]] | PASS | Process/supervisor observed; [] |
| redis_bmp | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 45, uptime 0:51:20"]] | PASS | Process/supervisor observed; [] |
| rest-server | DISCOVERED/OPTIONAL | RUNNING | [] | [["mgmt-framework", "RUNNING", "pid 21, uptime 0:46:43"]] | PASS | Process/supervisor observed; [] |
| rsyslogd | DISCOVERED/OPTIONAL | RUNNING | [1226, 2727, 2738, 2753, 2788, 2816, 2821, 2892, 3525, 3656, 3669, 3678, 7288, 7293, 7331, 9677] | [["stp", "RUNNING", "pid 18, uptime 0:32:23"], ["snmp", "RUNNING", "pid 25, uptime 0:46:40"], ["mgmt-framework", "RUNNING", "pid 16, uptime 0:46:43"], ["lldp", "RUNNING", "pid 19, uptime 0:46:44"], ["eventd", "RUNNING", "pid 24, uptime 0:50:50"], ["gbsyncd", "RUNNING", "pid 18, uptime 0:50:51"], ["bgp", "RUNNING", "pid 37, uptime 0:50:50"], ["gnmi", "RUNNING", "pid 2816, uptime 0:51:01"], ["radv", "RUNNING", "pid 22, uptime 0:51:00"], ["syncd", "RUNNING", "pid 17, uptime 0:51:04"], ["teamd", "RUNNING", "pid 21, uptime 0:51:01"], ["sysmgr", "RUNNING", "pid 17, uptime 0:51:06"], ["swss", "RUNNING", "pid 61, uptime 0:51:05"], ["pmon", "RUNNING", "pid 27, uptime 0:51:03"], ["database", "RUNNING", "pid 95, uptime 0:51:19"]] | PASS | Process/supervisor observed; [] |
| snmp-subagent | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 31, uptime 0:46:38"]] | PASS | Process/supervisor observed; [] |
| snmpd | DISCOVERED/OPTIONAL | RUNNING | [7336] | [["snmp", "RUNNING", "pid 30, uptime 0:46:40"]] | PASS | Process/supervisor observed; [] |
| start | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 06:24 PM"], ["mgmt-framework", "EXITED", "Sep 19 06:24 PM"], ["lldp", "EXITED", "Sep 19 06:24 PM"], ["eventd", "EXITED", "Sep 19 06:19 PM"], ["gbsyncd", "EXITED", "Sep 19 06:19 PM"], ["gnmi", "EXITED", "Sep 19 06:19 PM"], ["radv", "EXITED", "Sep 19 06:19 PM"], ["teamd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; ['2026-09-19 18:19:49,255 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| start.sh | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["stp", "EXITED", "Sep 19 06:38 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| staticd | DISCOVERED/OPTIONAL | RUNNING | [3721] | [["bgp", "RUNNING", "pid 58, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| staticroutebfd | DISCOVERED/OPTIONAL | RUNNING | [3727] | [["bgp", "RUNNING", "pid 64, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| stormond | DISCOVERED/OPTIONAL | RUNNING | [2967] | [["pmon", "RUNNING", "pid 33, uptime 0:51:01"]] | PASS | Process/supervisor observed; [] |
| stpd | DISCOVERED/OPTIONAL | RUNNING | [9692] | [["stp", "RUNNING", "pid 24, uptime 0:32:22"]] | PASS | Process/supervisor observed; [] |
| stpmgrd | DISCOVERED/OPTIONAL | RUNNING | [9701] | [["stp", "RUNNING", "pid 26, uptime 0:32:21"]] | PASS | Process/supervisor observed; [] |
| supervisor-proc-exit-listener | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 16, uptime 0:46:41"], ["lldp", "RUNNING", "pid 16, uptime 0:46:45"], ["eventd", "RUNNING", "pid 21, uptime 0:50:51"], ["gbsyncd", "RUNNING", "pid 15, uptime 0:50:52"], ["bgp", "RUNNING", "pid 34, uptime 0:50:51"], ["gnmi", "RUNNING", "pid 2769, uptime 0:51:03"], ["radv", "RUNNING", "pid 17, uptime 0:51:02"], ["syncd", "RUNNING", "pid 14, uptime 0:51:05"], ["teamd", "RUNNING", "pid 15, uptime 0:51:03"], ["sysmgr", "RUNNING", "pid 14, uptime 0:51:07"], ["swss", "FATAL", "Exited too quickly (process log may have details)"], ["pmon", "RUNNING", "pid 24, uptime 0:51:04"], ["database", "RUNNING", "pid 94, uptime 0:51:19"]] | FAIL | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')]; ['2026-09-19 18:19:45,802 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 18:19:49,244 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 18:19:49,255 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| swssconfig | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| syncd | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| teammgrd | DISCOVERED/OPTIONAL | RUNNING | [2828] | [["teamd", "RUNNING", "pid 26, uptime 0:51:01"]] | PASS | Process/supervisor observed; [] |
| teamsyncd | DISCOVERED/OPTIONAL | RUNNING | [3036] | [["teamd", "RUNNING", "pid 30, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| tlm_teamd | DISCOVERED/OPTIONAL | RUNNING | [2829] | [["teamd", "RUNNING", "pid 27, uptime 0:51:01"]] | PASS | Process/supervisor observed; [] |
| vlanmgrd | RUNNING | RUNNING | [3053] | [["swss", "RUNNING", "pid 82, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| vrfmgrd | RUNNING | RUNNING | [3076] | [["swss", "RUNNING", "pid 86, uptime 0:51:00"]] | PASS | Process/supervisor observed; [] |
| waitfor_lldp_ready | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["lldp", "EXITED", "Sep 19 06:24 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| zebra | DISCOVERED/OPTIONAL | RUNNING | [3688] | [["bgp", "RUNNING", "pid 43, uptime 0:50:50"]] | PASS | Process/supervisor observed; [] |
| zsocket | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["bgp", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |

Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. Container restart counts are in raw snapshots.

## SONiCmy-switchdev-190926_2-3 daemon health

| Daemon | Expected | Actual | PID | Supervisor | Result | Reason / recent errors |
| --- | --- | --- | --- | --- | --- | --- |
| aclmgrd | RUNNING | RUNNING | [2886] | [["swss", "RUNNING", "pid 70, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| bgpcfgd | DISCOVERED/OPTIONAL | RUNNING | [3702] | [["bgp", "RUNNING", "pid 63, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| bgpd | DISCOVERED/OPTIONAL | RUNNING | [3700] | [["bgp", "RUNNING", "pid 61, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| bgpmon | DISCOVERED/OPTIONAL | RUNNING | [3703] | [["bgp", "RUNNING", "pid 64, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| caclmgrd | DISCOVERED/OPTIONAL | RUNNING | [1262] | [] | PASS | Process/supervisor observed; [] |
| chassis_db_init | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["pmon", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dependent-startup | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 06:24 PM"], ["mgmt-framework", "EXITED", "Sep 19 06:24 PM"], ["lldp", "EXITED", "Sep 19 06:24 PM"], ["eventd", "EXITED", "Sep 19 06:20 PM"], ["gbsyncd", "EXITED", "Sep 19 06:20 PM"], ["bgp", "EXITED", "Sep 19 06:20 PM"], ["radv", "EXITED", "Sep 19 06:19 PM"], ["gnmi", "EXITED", "Sep 19 06:19 PM"], ["syncd", "EXITED", "Sep 19 06:19 PM"], ["teamd", "EXITED", "Sep 19 06:19 PM"], ["sysmgr", "EXITED", "Sep 19 06:19 PM"], ["swss", "EXITED", "Sep 19 06:19 PM"], ["pmon", "EXITED", "Sep 19 06:20 PM"], ["database", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dialout | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3537, uptime 0:50:52"]] | PASS | Process/supervisor observed; [] |
| eventd | DISCOVERED/OPTIONAL | RUNNING | [3706] | [["eventd", "RUNNING", "pid 29, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| eventdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["eventd", "EXITED", "Sep 19 06:20 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| flushdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["database", "EXITED", "Sep 19 06:24 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| fpmsyncd | DISCOVERED/OPTIONAL | RUNNING | [3705] | [["bgp", "RUNNING", "pid 65, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| gbsyncdmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["gbsyncd", "EXITED", "Sep 19 06:20 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| gnmi-native | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3350, uptime 0:50:54"]] | PASS | Process/supervisor observed; [] |
| intfmgrd | RUNNING | RUNNING | [2887] | [["swss", "RUNNING", "pid 71, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| intfsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | No intfsyncd required here; intfmgrd handles kernel interface configuration; [] |
| lldp-syncd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 35, uptime 0:46:16"]] | PASS | Process/supervisor observed; [] |
| lldpd | DISCOVERED/OPTIONAL | RUNNING | [7486, 7488] | [["lldp", "RUNNING", "pid 29, uptime 0:46:18"]] | PASS | Process/supervisor observed; [] |
| lldpmgrd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 39, uptime 0:46:14"]] | PASS | Process/supervisor observed; [] |
| mgmtd | DISCOVERED/OPTIONAL | RUNNING | [3680] | [["bgp", "RUNNING", "pid 44, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| mirrormgrd | RUNNING | RUNNING | [2890] | [["swss", "RUNNING", "pid 72, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| mstpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| nbrmgrd | RUNNING | RUNNING | [2900] | [["swss", "RUNNING", "pid 73, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| neighsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Omitted from current kernel-manager profile; nbrmgrd is required; [] |
| nvgretunnelmgrd | RUNNING | RUNNING | [2926] | [["swss", "RUNNING", "pid 75, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| orchagent | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| policermgrd | RUNNING | RUNNING | [2937] | [["swss", "RUNNING", "pid 78, uptime 0:50:59"]] | PASS | Process/supervisor observed; [] |
| portmgrd | RUNNING | RUNNING | [2943] | [["swss", "RUNNING", "pid 79, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| portsyncd | RUNNING | RUNNING | [2765] | [["swss", "RUNNING", "pid 67, uptime 0:51:01"]] | PASS | Process/supervisor observed; [] |
| qosmgrd | RUNNING | RUNNING | [2948] | [["swss", "RUNNING", "pid 81, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| rebootbackend | DISCOVERED/OPTIONAL | RUNNING | [2731] | [["sysmgr", "RUNNING", "pid 18, uptime 0:51:02"]] | PASS | Process/supervisor observed; [] |
| redis | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 44, uptime 0:51:18"]] | PASS | Process/supervisor observed; [] |
| redis_bmp | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 45, uptime 0:51:18"]] | PASS | Process/supervisor observed; [] |
| rest-server | DISCOVERED/OPTIONAL | RUNNING | [] | [["mgmt-framework", "RUNNING", "pid 21, uptime 0:46:20"]] | PASS | Process/supervisor observed; [] |
| rsyslogd | DISCOVERED/OPTIONAL | RUNNING | [1222, 2724, 2732, 2748, 2820, 2869, 2870, 2898, 3517, 3653, 3666, 3671, 7294, 7299, 7386, 9764] | [["stp", "RUNNING", "pid 19, uptime 0:31:57"], ["snmp", "RUNNING", "pid 26, uptime 0:46:18"], ["mgmt-framework", "RUNNING", "pid 16, uptime 0:46:20"], ["lldp", "RUNNING", "pid 19, uptime 0:46:22"], ["eventd", "RUNNING", "pid 23, uptime 0:50:48"], ["gbsyncd", "RUNNING", "pid 17, uptime 0:50:49"], ["bgp", "RUNNING", "pid 39, uptime 0:50:47"], ["radv", "RUNNING", "pid 22, uptime 0:50:58"], ["gnmi", "RUNNING", "pid 2869, uptime 0:50:59"], ["syncd", "RUNNING", "pid 17, uptime 0:51:02"], ["teamd", "RUNNING", "pid 22, uptime 0:50:59"], ["sysmgr", "RUNNING", "pid 17, uptime 0:51:02"], ["swss", "RUNNING", "pid 61, uptime 0:51:03"], ["pmon", "RUNNING", "pid 25, uptime 0:51:00"], ["database", "RUNNING", "pid 95, uptime 0:51:17"]] | PASS | Process/supervisor observed; [] |
| snmp-subagent | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 32, uptime 0:46:16"]] | PASS | Process/supervisor observed; [] |
| snmpd | DISCOVERED/OPTIONAL | RUNNING | [7411] | [["snmp", "RUNNING", "pid 31, uptime 0:46:18"]] | PASS | Process/supervisor observed; [] |
| start | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 06:24 PM"], ["mgmt-framework", "EXITED", "Sep 19 06:24 PM"], ["lldp", "EXITED", "Sep 19 06:24 PM"], ["eventd", "EXITED", "Sep 19 06:20 PM"], ["gbsyncd", "EXITED", "Sep 19 06:20 PM"], ["radv", "EXITED", "Sep 19 06:19 PM"], ["gnmi", "EXITED", "Sep 19 06:19 PM"], ["teamd", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; ['2026-09-19 18:19:52,903 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| start.sh | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["stp", "EXITED", "Sep 19 06:38 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| staticd | DISCOVERED/OPTIONAL | RUNNING | [3699] | [["bgp", "RUNNING", "pid 60, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| staticroutebfd | DISCOVERED/OPTIONAL | RUNNING | [3707] | [["bgp", "RUNNING", "pid 66, uptime 0:50:46"]] | PASS | Process/supervisor observed; [] |
| stormond | DISCOVERED/OPTIONAL | RUNNING | [3033] | [["pmon", "RUNNING", "pid 31, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| stpd | DISCOVERED/OPTIONAL | RUNNING | [9770] | [["stp", "RUNNING", "pid 25, uptime 0:31:56"]] | PASS | Process/supervisor observed; [] |
| stpmgrd | DISCOVERED/OPTIONAL | RUNNING | [9772] | [["stp", "RUNNING", "pid 27, uptime 0:31:55"]] | PASS | Process/supervisor observed; [] |
| supervisor-proc-exit-listener | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 17, uptime 0:46:20"], ["lldp", "RUNNING", "pid 16, uptime 0:46:23"], ["eventd", "RUNNING", "pid 20, uptime 0:50:49"], ["gbsyncd", "RUNNING", "pid 14, uptime 0:50:50"], ["bgp", "RUNNING", "pid 36, uptime 0:50:49"], ["radv", "RUNNING", "pid 17, uptime 0:50:59"], ["gnmi", "RUNNING", "pid 2768, uptime 0:51:00"], ["syncd", "RUNNING", "pid 14, uptime 0:51:03"], ["teamd", "RUNNING", "pid 16, uptime 0:51:00"], ["sysmgr", "RUNNING", "pid 14, uptime 0:51:03"], ["swss", "FATAL", "Exited too quickly (process log may have details)"], ["pmon", "RUNNING", "pid 22, uptime 0:51:01"], ["database", "RUNNING", "pid 94, uptime 0:51:17"]] | FAIL | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')]; ['2026-09-19 18:19:49,631 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 18:19:52,882 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 18:19:52,903 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| swssconfig | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| syncd | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| teammgrd | DISCOVERED/OPTIONAL | RUNNING | [2881] | [["teamd", "RUNNING", "pid 27, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| teamsyncd | DISCOVERED/OPTIONAL | RUNNING | [3171] | [["teamd", "RUNNING", "pid 31, uptime 0:50:56"]] | PASS | Process/supervisor observed; [] |
| tlm_teamd | DISCOVERED/OPTIONAL | RUNNING | [2882] | [["teamd", "RUNNING", "pid 28, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| vlanmgrd | RUNNING | RUNNING | [2959] | [["swss", "RUNNING", "pid 82, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| vrfmgrd | RUNNING | RUNNING | [2967] | [["swss", "RUNNING", "pid 86, uptime 0:50:58"]] | PASS | Process/supervisor observed; [] |
| waitfor_lldp_ready | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["lldp", "EXITED", "Sep 19 06:24 PM"]] | N/A | Not running; not required by this switchdev profile; [] |
| zebra | DISCOVERED/OPTIONAL | RUNNING | [3681] | [["bgp", "RUNNING", "pid 45, uptime 0:50:47"]] | PASS | Process/supervisor observed; [] |
| zsocket | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["bgp", "EXITED", "Sep 19 06:19 PM"]] | N/A | Not running; not required by this switchdev profile; [] |

Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. Container restart counts are in raw snapshots.

## Interfaces

| Switch | Topology port | SONiC | Linux | Admin/oper/carrier | MTU/MAC | Master/VLANs | IPs | Peer |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SONiCmy-switchdev-190926_2-1 | eth1 | Ethernet0 | Ethernet0 | down/down/unknown | [9100, "0c:29:1d:2b:00:01"] | ["Bridge", [{"vlan": 100}]] | [] | SONiCmy-switchdev-190926_2-3:eth1 |
| SONiCmy-switchdev-190926_2-1 | eth2 | Ethernet4 | Ethernet4 | down/down/unknown | [9100, "0c:29:1d:2b:00:02"] | ["Bridge", [{"vlan": 100}]] | [] | SONiCmy-switchdev-190926_2-2:eth2 |
| SONiCmy-switchdev-190926_2-2 | eth2 | Ethernet4 | Ethernet4 | down/down/unknown | [9100, "0c:87:4e:1e:00:02"] | ["Bridge", [{"vlan": 100}]] | [] | SONiCmy-switchdev-190926_2-1:eth2 |
| SONiCmy-switchdev-190926_2-2 | eth1 | Ethernet0 | Ethernet0 | down/down/unknown | [9100, "0c:87:4e:1e:00:01"] | ["Bridge", [{"vlan": 100}]] | [] | SONiCmy-switchdev-190926_2-3:eth2 |
| SONiCmy-switchdev-190926_2-3 | eth1 | Ethernet0 | Ethernet0 | down/down/unknown | [9100, "0c:d3:27:ff:00:01"] | ["Bridge", [{"vlan": 100}]] | [] | SONiCmy-switchdev-190926_2-1:eth1 |
| SONiCmy-switchdev-190926_2-3 | eth2 | Ethernet4 | Ethernet4 | down/down/unknown | [9100, "0c:d3:27:ff:00:02"] | ["Bridge", [{"vlan": 100}]] | [] | SONiCmy-switchdev-190926_2-2:eth1 |

## Checks and explanations

| Switch | Check | Result | Critical | Reason |
| --- | --- | --- | --- | --- |
| topology | Topology provenance | WARN | False | Using saved/operator topology; confirm current cabling. Two-sided carrier alone does not prove peer identity |
| SONiCmy-switchdev-190926_2-1 | Connection | PASS | True | Read-only SONiC probe returned hostname sonic |
| SONiCmy-switchdev-190926_2-1 | Node running | PASS | True | Confirmed reachable execution |
| SONiCmy-switchdev-190926_2-1 | SONiC identity | PASS | True | ---<br>build_version: 'feature_switchdev.0-dirty-20260919.193818'<br>debian_version: '13.7'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Sat Sep 19 16:48:05 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926_2-1 | Tool ip | PASS | True | /usr/sbin/ip |
| SONiCmy-switchdev-190926_2-1 | Tool bridge | PASS | True | /usr/sbin/bridge |
| SONiCmy-switchdev-190926_2-1 | Tool tc | PASS | True | /usr/sbin/tc |
| SONiCmy-switchdev-190926_2-1 | CONFIG_DB | PASS | True | reachable; size=234 |
| SONiCmy-switchdev-190926_2-1 | STATE_DB | PASS | True | reachable; size=800 |
| SONiCmy-switchdev-190926_2-1 | APPL_DB | PASS | True | reachable; size=1 |
| SONiCmy-switchdev-190926_2-1 | APPL_DB use | PASS | False | {'stp_telemetry': [], 'lldp_metadata': ['LLDP_LOC_CHASSIS'], 'forwarding': [], 'other': []}; LLDP/STP telemetry is not automatically a bypass failure |
| SONiCmy-switchdev-190926_2-1 | ASIC_DB | N/A | False | Size=0; static entries alone cannot prove active syncd |
| SONiCmy-switchdev-190926_2-1 | Daemon aclmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon bgpcfgd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon bgpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon bgpmon | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon caclmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon chassis_db_init | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon dependent-startup | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon dialout | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon eventd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon eventdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon flushdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon fpmsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon gbsyncdmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon gnmi-native | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon intfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon intfsyncd | N/A | False | No intfsyncd required here; intfmgrd handles kernel interface configuration |
| SONiCmy-switchdev-190926_2-1 | Daemon lldp-syncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon lldpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon lldpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon mgmtd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon mirrormgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon mstpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon nbrmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon neighsyncd | N/A | False | Omitted from current kernel-manager profile; nbrmgrd is required |
| SONiCmy-switchdev-190926_2-1 | Daemon nvgretunnelmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon orchagent | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-1 | Daemon policermgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon portmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon portsyncd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon qosmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon rebootbackend | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon redis | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon redis_bmp | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon rest-server | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon rsyslogd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon snmp-subagent | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon snmpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon start | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon start.sh | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon staticd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon staticroutebfd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon stormond | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon stpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon stpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon supervisor-proc-exit-listener | FAIL | True | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')] |
| SONiCmy-switchdev-190926_2-1 | Daemon swssconfig | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-1 | Daemon syncd | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-1 | Daemon teammgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon teamsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon tlm_teamd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon vlanmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon vrfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon waitfor_lldp_ready | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Daemon zebra | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-1 | Daemon zsocket | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-1 | Container syncd | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 2225, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:34.466791039Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-1 | Container swss | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 1638, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:31.177259493Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-1 | Container database | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 877, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:24.335884991Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-1 | Host services | FAIL | True | system-health.service    loaded failed failed SONiC system health monitor<br>watchdog-control.service loaded failed failed watchdog control service |
| SONiCmy-switchdev-190926_2-1 | Diagnostic show_interfaces | PASS | False | Command output retained |
| SONiCmy-switchdev-190926_2-1 | Diagnostic lldp | PASS | False | Command output retained |
| SONiCmy-switchdev-190926_2-1 | Kernel links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-1 | Kernel addresses | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-1 | Kernel bridge_links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-1 | Kernel vlans | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-1 | Kernel fdb | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-1 | Kernel qdiscs | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-1 | Mapping eth1 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926_2-1 | Link eth1 | FAIL | True | admin=down oper=down carrier=unknown |
| SONiCmy-switchdev-190926_2-1 | CONFIG/kernel eth1 | PASS | True | CONFIG admin/MTU=('down', '9100'); kernel=('down', 9100) |
| SONiCmy-switchdev-190926_2-1 | PORT_TABLE eth1 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'down', 'admin_status': 'down', 'mtu': '9100'} |
| SONiCmy-switchdev-190926_2-1 | Bridge membership eth1 | PASS | True | Master=Bridge; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926_2-1 | L2 port addressing eth1 | PASS | True | No global L3 address on loop-facing port |
| SONiCmy-switchdev-190926_2-1 | IP intent eth1 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926_2-1 | Mapping eth2 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926_2-1 | Link eth2 | FAIL | True | admin=down oper=down carrier=unknown |
| SONiCmy-switchdev-190926_2-1 | CONFIG/kernel eth2 | PASS | True | CONFIG admin/MTU=('down', '9100'); kernel=('down', 9100) |
| SONiCmy-switchdev-190926_2-1 | PORT_TABLE eth2 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'down', 'admin_status': 'down', 'mtu': '9100'} |
| SONiCmy-switchdev-190926_2-1 | Bridge membership eth2 | PASS | True | Master=Bridge; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926_2-1 | L2 port addressing eth2 | PASS | True | No global L3 address on loop-facing port |
| SONiCmy-switchdev-190926_2-1 | IP intent eth2 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926_2-1 | Unpopulated configured ports | WARN | False | ['Ethernet100', 'Ethernet104', 'Ethernet108', 'Ethernet112', 'Ethernet116', 'Ethernet120', 'Ethernet124', 'Ethernet36', 'Ethernet40', 'Ethernet44', 'Ethernet48', 'Ethernet52', 'Ethernet56', 'Ethernet60', 'Ethernet64', 'Ethernet68', 'Ethernet72', 'Ethernet76', 'Ethernet80', 'Ethernet84', 'Ethernet88', 'Ethernet92', 'Ethernet96']; outside discovered links |
| SONiCmy-switchdev-190926_2-2 | Connection | PASS | True | Read-only SONiC probe returned hostname sonic |
| SONiCmy-switchdev-190926_2-2 | Node running | PASS | True | Confirmed reachable execution |
| SONiCmy-switchdev-190926_2-2 | SONiC identity | PASS | True | ---<br>build_version: 'feature_switchdev.0-dirty-20260919.193818'<br>debian_version: '13.7'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Sat Sep 19 16:48:05 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926_2-2 | Tool ip | PASS | True | /usr/sbin/ip |
| SONiCmy-switchdev-190926_2-2 | Tool bridge | PASS | True | /usr/sbin/bridge |
| SONiCmy-switchdev-190926_2-2 | Tool tc | PASS | True | /usr/sbin/tc |
| SONiCmy-switchdev-190926_2-2 | CONFIG_DB | PASS | True | reachable; size=234 |
| SONiCmy-switchdev-190926_2-2 | STATE_DB | PASS | True | reachable; size=787 |
| SONiCmy-switchdev-190926_2-2 | APPL_DB | PASS | True | reachable; size=1 |
| SONiCmy-switchdev-190926_2-2 | APPL_DB use | PASS | False | {'stp_telemetry': [], 'lldp_metadata': ['LLDP_LOC_CHASSIS'], 'forwarding': [], 'other': []}; LLDP/STP telemetry is not automatically a bypass failure |
| SONiCmy-switchdev-190926_2-2 | ASIC_DB | N/A | False | Size=0; static entries alone cannot prove active syncd |
| SONiCmy-switchdev-190926_2-2 | Daemon aclmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon bgpcfgd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon bgpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon bgpmon | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon caclmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon chassis_db_init | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon dependent-startup | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon dialout | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon eventd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon eventdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon flushdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon fpmsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon gbsyncdmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon gnmi-native | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon intfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon intfsyncd | N/A | False | No intfsyncd required here; intfmgrd handles kernel interface configuration |
| SONiCmy-switchdev-190926_2-2 | Daemon lldp-syncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon lldpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon lldpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon mgmtd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon mirrormgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon mstpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon nbrmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon neighsyncd | N/A | False | Omitted from current kernel-manager profile; nbrmgrd is required |
| SONiCmy-switchdev-190926_2-2 | Daemon nvgretunnelmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon orchagent | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-2 | Daemon policermgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon portmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon portsyncd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon qosmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon rebootbackend | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon redis | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon redis_bmp | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon rest-server | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon rsyslogd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon snmp-subagent | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon snmpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon start | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon start.sh | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon staticd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon staticroutebfd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon stormond | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon stpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon stpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon supervisor-proc-exit-listener | FAIL | True | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')] |
| SONiCmy-switchdev-190926_2-2 | Daemon swssconfig | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-2 | Daemon syncd | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-2 | Daemon teammgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon teamsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon tlm_teamd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon vlanmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon vrfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon waitfor_lldp_ready | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Daemon zebra | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-2 | Daemon zsocket | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-2 | Container syncd | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 2232, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:36.43708412Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-2 | Container swss | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 1642, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:33.13190561Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-2 | Container database | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 883, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:26.310429404Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-2 | Host services | FAIL | True | system-health.service    loaded failed failed SONiC system health monitor<br>watchdog-control.service loaded failed failed watchdog control service |
| SONiCmy-switchdev-190926_2-2 | Diagnostic show_interfaces | PASS | False | Command output retained |
| SONiCmy-switchdev-190926_2-2 | Diagnostic lldp | PASS | False | Command output retained |
| SONiCmy-switchdev-190926_2-2 | Kernel links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-2 | Kernel addresses | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-2 | Kernel bridge_links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-2 | Kernel vlans | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-2 | Kernel fdb | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-2 | Kernel qdiscs | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-2 | Mapping eth2 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926_2-2 | Link eth2 | FAIL | True | admin=down oper=down carrier=unknown |
| SONiCmy-switchdev-190926_2-2 | CONFIG/kernel eth2 | PASS | True | CONFIG admin/MTU=('down', '9100'); kernel=('down', 9100) |
| SONiCmy-switchdev-190926_2-2 | PORT_TABLE eth2 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'down', 'admin_status': 'down', 'mtu': '9100'} |
| SONiCmy-switchdev-190926_2-2 | Bridge membership eth2 | PASS | True | Master=Bridge; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926_2-2 | L2 port addressing eth2 | PASS | True | No global L3 address on loop-facing port |
| SONiCmy-switchdev-190926_2-2 | IP intent eth2 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926_2-2 | Mapping eth1 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926_2-2 | Link eth1 | FAIL | True | admin=down oper=down carrier=unknown |
| SONiCmy-switchdev-190926_2-2 | CONFIG/kernel eth1 | PASS | True | CONFIG admin/MTU=('down', '9100'); kernel=('down', 9100) |
| SONiCmy-switchdev-190926_2-2 | PORT_TABLE eth1 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'down', 'admin_status': 'down', 'mtu': '9100'} |
| SONiCmy-switchdev-190926_2-2 | Bridge membership eth1 | PASS | True | Master=Bridge; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926_2-2 | L2 port addressing eth1 | PASS | True | No global L3 address on loop-facing port |
| SONiCmy-switchdev-190926_2-2 | IP intent eth1 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926_2-2 | Unpopulated configured ports | WARN | False | ['Ethernet100', 'Ethernet104', 'Ethernet108', 'Ethernet112', 'Ethernet116', 'Ethernet120', 'Ethernet124', 'Ethernet36', 'Ethernet40', 'Ethernet44', 'Ethernet48', 'Ethernet52', 'Ethernet56', 'Ethernet60', 'Ethernet64', 'Ethernet68', 'Ethernet72', 'Ethernet76', 'Ethernet80', 'Ethernet84', 'Ethernet88', 'Ethernet92', 'Ethernet96']; outside discovered links |
| SONiCmy-switchdev-190926_2-3 | Connection | PASS | True | Read-only SONiC probe returned hostname sonic |
| SONiCmy-switchdev-190926_2-3 | Node running | PASS | True | Confirmed reachable execution |
| SONiCmy-switchdev-190926_2-3 | SONiC identity | PASS | True | ---<br>build_version: 'feature_switchdev.0-dirty-20260919.193818'<br>debian_version: '13.7'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Sat Sep 19 16:48:05 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926_2-3 | Tool ip | PASS | True | /usr/sbin/ip |
| SONiCmy-switchdev-190926_2-3 | Tool bridge | PASS | True | /usr/sbin/bridge |
| SONiCmy-switchdev-190926_2-3 | Tool tc | PASS | True | /usr/sbin/tc |
| SONiCmy-switchdev-190926_2-3 | CONFIG_DB | PASS | True | reachable; size=234 |
| SONiCmy-switchdev-190926_2-3 | STATE_DB | PASS | True | reachable; size=796 |
| SONiCmy-switchdev-190926_2-3 | APPL_DB | PASS | True | reachable; size=1 |
| SONiCmy-switchdev-190926_2-3 | APPL_DB use | PASS | False | {'stp_telemetry': [], 'lldp_metadata': ['LLDP_LOC_CHASSIS'], 'forwarding': [], 'other': []}; LLDP/STP telemetry is not automatically a bypass failure |
| SONiCmy-switchdev-190926_2-3 | ASIC_DB | N/A | False | Size=0; static entries alone cannot prove active syncd |
| SONiCmy-switchdev-190926_2-3 | Daemon aclmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon bgpcfgd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon bgpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon bgpmon | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon caclmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon chassis_db_init | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon dependent-startup | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon dialout | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon eventd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon eventdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon flushdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon fpmsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon gbsyncdmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon gnmi-native | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon intfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon intfsyncd | N/A | False | No intfsyncd required here; intfmgrd handles kernel interface configuration |
| SONiCmy-switchdev-190926_2-3 | Daemon lldp-syncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon lldpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon lldpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon mgmtd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon mirrormgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon mstpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon nbrmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon neighsyncd | N/A | False | Omitted from current kernel-manager profile; nbrmgrd is required |
| SONiCmy-switchdev-190926_2-3 | Daemon nvgretunnelmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon orchagent | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-3 | Daemon policermgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon portmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon portsyncd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon qosmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon rebootbackend | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon redis | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon redis_bmp | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon rest-server | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon rsyslogd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon snmp-subagent | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon snmpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon start | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon start.sh | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon staticd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon staticroutebfd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon stormond | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon stpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon stpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon supervisor-proc-exit-listener | FAIL | True | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')] |
| SONiCmy-switchdev-190926_2-3 | Daemon swssconfig | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-3 | Daemon syncd | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926_2-3 | Daemon teammgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon teamsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon tlm_teamd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon vlanmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon vrfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon waitfor_lldp_ready | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Daemon zebra | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926_2-3 | Daemon zsocket | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926_2-3 | Container syncd | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 2231, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:38.545431035Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-3 | Container swss | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 1638, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:35.143360482Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-3 | Container database | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 879, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T18:19:28.361378281Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926_2-3 | Host services | FAIL | True | system-health.service    loaded failed failed SONiC system health monitor<br>watchdog-control.service loaded failed failed watchdog control service |
| SONiCmy-switchdev-190926_2-3 | Diagnostic show_interfaces | PASS | False | Command output retained |
| SONiCmy-switchdev-190926_2-3 | Diagnostic lldp | PASS | False | Command output retained |
| SONiCmy-switchdev-190926_2-3 | Kernel links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-3 | Kernel addresses | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-3 | Kernel bridge_links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-3 | Kernel vlans | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-3 | Kernel fdb | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-3 | Kernel qdiscs | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926_2-3 | Mapping eth1 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926_2-3 | Link eth1 | FAIL | True | admin=down oper=down carrier=unknown |
| SONiCmy-switchdev-190926_2-3 | CONFIG/kernel eth1 | PASS | True | CONFIG admin/MTU=('down', '9100'); kernel=('down', 9100) |
| SONiCmy-switchdev-190926_2-3 | PORT_TABLE eth1 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'down', 'admin_status': 'down', 'mtu': '9100'} |
| SONiCmy-switchdev-190926_2-3 | Bridge membership eth1 | PASS | True | Master=Bridge; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926_2-3 | L2 port addressing eth1 | PASS | True | No global L3 address on loop-facing port |
| SONiCmy-switchdev-190926_2-3 | IP intent eth1 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926_2-3 | Mapping eth2 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926_2-3 | Link eth2 | FAIL | True | admin=down oper=down carrier=unknown |
| SONiCmy-switchdev-190926_2-3 | CONFIG/kernel eth2 | PASS | True | CONFIG admin/MTU=('down', '9100'); kernel=('down', 9100) |
| SONiCmy-switchdev-190926_2-3 | PORT_TABLE eth2 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'down', 'admin_status': 'down', 'mtu': '9100'} |
| SONiCmy-switchdev-190926_2-3 | Bridge membership eth2 | PASS | True | Master=Bridge; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926_2-3 | L2 port addressing eth2 | PASS | True | No global L3 address on loop-facing port |
| SONiCmy-switchdev-190926_2-3 | IP intent eth2 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926_2-3 | Unpopulated configured ports | WARN | False | ['Ethernet100', 'Ethernet104', 'Ethernet108', 'Ethernet112', 'Ethernet116', 'Ethernet120', 'Ethernet124', 'Ethernet36', 'Ethernet40', 'Ethernet44', 'Ethernet48', 'Ethernet52', 'Ethernet56', 'Ethernet60', 'Ethernet64', 'Ethernet68', 'Ethernet72', 'Ethernet76', 'Ethernet80', 'Ethernet84', 'Ethernet88', 'Ethernet92', 'Ethernet96']; outside discovered links |
| topology | {'node': 'SONiCmy-switchdev-190926_2-1', 'port': 'eth1', 'adapter': 1} <-> {'node': 'SONiCmy-switchdev-190926_2-3', 'port': 'eth1', 'adapter': 1} | FAIL | True | One or both endpoints missing/down/unresolved |
| SONiCmy-switchdev-190926_2-1 | LLDP peer eth1 | WARN | False | Chassis/port evidence missing; carrier does not independently establish peer identity |
| SONiCmy-switchdev-190926_2-3 | LLDP peer eth1 | WARN | False | Chassis/port evidence missing; carrier does not independently establish peer identity |
| topology | {'node': 'SONiCmy-switchdev-190926_2-1', 'port': 'eth2', 'adapter': 2} <-> {'node': 'SONiCmy-switchdev-190926_2-2', 'port': 'eth2', 'adapter': 2} | FAIL | True | One or both endpoints missing/down/unresolved |
| SONiCmy-switchdev-190926_2-1 | LLDP peer eth2 | WARN | False | Chassis/port evidence missing; carrier does not independently establish peer identity |
| SONiCmy-switchdev-190926_2-2 | LLDP peer eth2 | WARN | False | Chassis/port evidence missing; carrier does not independently establish peer identity |
| topology | {'node': 'SONiCmy-switchdev-190926_2-3', 'port': 'eth2', 'adapter': 2} <-> {'node': 'SONiCmy-switchdev-190926_2-2', 'port': 'eth1', 'adapter': 1} | FAIL | True | One or both endpoints missing/down/unresolved |
| SONiCmy-switchdev-190926_2-3 | LLDP peer eth2 | WARN | False | Chassis/port evidence missing; carrier does not independently establish peer identity |
| SONiCmy-switchdev-190926_2-2 | LLDP peer eth1 | WARN | False | Chassis/port evidence missing; carrier does not independently establish peer identity |
| topology | STP VLAN scope | PASS | True | Common configured VLANs=[100]; selected=100; specify --vlan when more than one domain exists |
| topology | Link VLAN tagging {'node': 'SONiCmy-switchdev-190926_2-1', 'port': 'eth1', 'adapter': 1} | PASS | True | Endpoint tagging modes=['tagged', 'tagged'] |
| topology | Link VLAN tagging {'node': 'SONiCmy-switchdev-190926_2-1', 'port': 'eth2', 'adapter': 2} | PASS | True | Endpoint tagging modes=['tagged', 'tagged'] |
| topology | Link VLAN tagging {'node': 'SONiCmy-switchdev-190926_2-3', 'port': 'eth2', 'adapter': 2} | PASS | True | Endpoint tagging modes=['tagged', 'tagged'] |
| SONiCmy-switchdev-190926_2-1 | Bridge kind Bridge | PASS | True | Loop-facing master must be a Linux bridge |
| SONiCmy-switchdev-190926_2-1 | Single L2 domain | PASS | True | Loop-facing bridge masters={'Bridge'} |
| SONiCmy-switchdev-190926_2-2 | Bridge kind Bridge | PASS | True | Loop-facing master must be a Linux bridge |
| SONiCmy-switchdev-190926_2-2 | Single L2 domain | PASS | True | Loop-facing bridge masters={'Bridge'} |
| SONiCmy-switchdev-190926_2-3 | Bridge kind Bridge | PASS | True | Loop-facing master must be a Linux bridge |
| SONiCmy-switchdev-190926_2-3 | Single L2 domain | PASS | True | Loop-facing bridge masters={'Bridge'} |
| SONiCmy-switchdev-190926_2-1 | tc Ethernet0 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-1 | tc Ethernet0 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-1 | tc Ethernet4 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-1 | tc Ethernet4 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-2 | tc Ethernet0 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-2 | tc Ethernet0 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-2 | tc Ethernet4 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-2 | tc Ethernet4 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-3 | tc Ethernet0 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-3 | tc Ethernet0 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-3 | tc Ethernet4 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926_2-3 | tc Ethernet4 egress | PASS | True | Kernel filters collected |

## STP

Selected VLAN: 100

STP TEST: NOT RUN

Critical prerequisites failed: SONiCmy-switchdev-190926_2-1/Daemon supervisor-proc-exit-listener; SONiCmy-switchdev-190926_2-1/Host services; SONiCmy-switchdev-190926_2-1/Link eth1; SONiCmy-switchdev-190926_2-1/Link eth2; SONiCmy-switchdev-190926_2-2/Daemon supervisor-proc-exit-listener; SONiCmy-switchdev-190926_2-2/Host services; SONiCmy-switchdev-190926_2-2/Link eth2; SONiCmy-switchdev-190926_2-2/Link eth1; SONiCmy-switchdev-190926_2-3/Daemon supervisor-proc-exit-listener; SONiCmy-switchdev-190926_2-3/Host services; SONiCmy-switchdev-190926_2-3/Link eth1; SONiCmy-switchdev-190926_2-3/Link eth2; topology/{'node': 'SONiCmy-switchdev-190926_2-1', 'port': 'eth1', 'adapter': 1} <-> {'node': 'SONiCmy-switchdev-190926_2-3', 'port': 'eth1', 'adapter': 1}; topology/{'node': 'SONiCmy-switchdev-190926_2-1', 'port': 'eth2', 'adapter': 2} <-> {'node': 'SONiCmy-switchdev-190926_2-2', 'port': 'eth2', 'adapter': 2}; topology/{'node': 'SONiCmy-switchdev-190926_2-3', 'port': 'eth2', 'adapter': 2} <-> {'node': 'SONiCmy-switchdev-190926_2-2', 'port': 'eth1', 'adapter': 1}

Root bridge: N/A

Forwarding graph: N/A

| Switch | SONiC port | Role | STP state | Kernel state | VLAN member | Path cost | Priority |
| --- | --- | --- | --- | --- | --- | --- | --- |

STP errors: []

STP configuration and bridge data: {}

## Connectivity

{"status": "SKIP", "reason": "STP safety gate not passed"}

## FDB observations

{}

## Optional failover

{"status": "SKIP", "reason": "Requested but blocked by health gate"}

## Evidence and limits

See `evidence.json` for command argv, target, stdout, stderr, return code, timeouts, durations, DB snapshots, kernel state, and convergence attempts. This run does not prove ASIC offload. A topology file plus two-sided carrier confirms configured links, not cable identity; live GNS3 data/LLDP diagnostics provide additional provenance. No configuration is repaired automatically.
