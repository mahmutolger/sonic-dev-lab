# SONiC Three-Switch Network Test

Timestamp: 2026-09-19T13:37:51.076850+00:00

**PRE-TEST RESULT: FAIL**

**OVERALL RESULT: FAIL**

## Topology

Source: /home/mahmut/GNS3/projects/my_switchdev_091926/my_switchdev_091926.gns3

| Endpoint A | Endpoint B | Result | Reason |
| --- | --- | --- | --- |
| {"node": "SONiCmy-switchdev-190926-1", "port": "eth1", "adapter": 1} | {"node": "SONiCmy-switchdev-190926-2", "port": "eth1", "adapter": 1} | PASS | Both endpoints mapped, admin/oper/carrier UP |
| {"node": "SONiCmy-switchdev-190926-3", "port": "eth1", "adapter": 1} | {"node": "SONiCmy-switchdev-190926-2", "port": "eth2", "adapter": 2} | PASS | Both endpoints mapped, admin/oper/carrier UP |
| {"node": "SONiCmy-switchdev-190926-1", "port": "eth2", "adapter": 2} | {"node": "SONiCmy-switchdev-190926-3", "port": "eth2", "adapter": 2} | PASS | Both endpoints mapped, admin/oper/carrier UP |

## Readiness summary

| Switch | Health | Critical blockers |
| --- | --- | --- |
| SONiCmy-switchdev-190926-1 | FAIL | 7 |
| SONiCmy-switchdev-190926-2 | FAIL | 7 |
| SONiCmy-switchdev-190926-3 | FAIL | 7 |

## Switch identities

| Switch | Connection | Hostname | Kernel | Version |
| --- | --- | --- | --- | --- |
| SONiCmy-switchdev-190926-1 | {"transport": "console", "host": "127.0.0.1", "port": 5000} | sonic | 6.12.41+deb13-sonic-amd64 | ---<br>build_version: 'feature_switchdev.0-dirty-20260917.213514'<br>debian_version: '13.6'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Thu Sep 17 19:21:48 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926-2 | {"transport": "console", "host": "127.0.0.1", "port": 5002} | sonic | 6.12.41+deb13-sonic-amd64 | ---<br>build_version: 'feature_switchdev.0-dirty-20260917.213514'<br>debian_version: '13.6'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Thu Sep 17 19:21:48 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926-3 | {"transport": "console", "host": "127.0.0.1", "port": 5004} | sonic | 6.12.41+deb13-sonic-amd64 | ---<br>build_version: 'feature_switchdev.0-dirty-20260917.213514'<br>debian_version: '13.6'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Thu Sep 17 19:21:48 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |

## SONiCmy-switchdev-190926-1 daemon health

| Daemon | Expected | Actual | PID | Supervisor | Result | Reason / recent errors |
| --- | --- | --- | --- | --- | --- | --- |
| aclmgrd | RUNNING | RUNNING | [2923] | [["swss", "RUNNING", "pid 70, uptime 4:53:19"]] | PASS | Process/supervisor observed; [] |
| bgpcfgd | DISCOVERED/OPTIONAL | RUNNING | [3716] | [["bgp", "RUNNING", "pid 62, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| bgpd | DISCOVERED/OPTIONAL | RUNNING | [3714] | [["bgp", "RUNNING", "pid 60, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| bgpmon | DISCOVERED/OPTIONAL | RUNNING | [3717] | [["bgp", "RUNNING", "pid 63, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| caclmgrd | DISCOVERED/OPTIONAL | RUNNING | [1261] | [] | PASS | Process/supervisor observed; [] |
| chassis_db_init | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["pmon", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dependent-startup | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 08:49 AM"], ["mgmt-framework", "EXITED", "Sep 19 08:48 AM"], ["lldp", "EXITED", "Sep 19 08:49 AM"], ["eventd", "EXITED", "Sep 19 08:44 AM"], ["gbsyncd", "EXITED", "Sep 19 08:44 AM"], ["bgp", "EXITED", "Sep 19 08:44 AM"], ["gnmi", "EXITED", "Sep 19 08:44 AM"], ["radv", "EXITED", "Sep 19 08:44 AM"], ["syncd", "EXITED", "Sep 19 08:44 AM"], ["teamd", "EXITED", "Sep 19 08:44 AM"], ["sysmgr", "EXITED", "Sep 19 08:44 AM"], ["swss", "EXITED", "Sep 19 08:44 AM"], ["pmon", "EXITED", "Sep 19 08:44 AM"], ["database", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dialout | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3478, uptime 4:53:15"]] | PASS | Process/supervisor observed; [] |
| eventd | DISCOVERED/OPTIONAL | RUNNING | [3698] | [["eventd", "RUNNING", "pid 29, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| eventdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["eventd", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| flushdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["database", "EXITED", "Sep 19 08:49 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| fpmsyncd | DISCOVERED/OPTIONAL | RUNNING | [3718] | [["bgp", "RUNNING", "pid 64, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| gbsyncdmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["gbsyncd", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| gnmi-native | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3225, uptime 4:53:17"]] | PASS | Process/supervisor observed; [] |
| intfmgrd | RUNNING | RUNNING | [2929] | [["swss", "RUNNING", "pid 71, uptime 4:53:19"]] | PASS | Process/supervisor observed; [] |
| intfsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | No intfsyncd required here; intfmgrd handles kernel interface configuration; [] |
| lldp-syncd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 36, uptime 4:48:52"]] | PASS | Process/supervisor observed; [] |
| lldpd | DISCOVERED/OPTIONAL | RUNNING | [7618, 7620] | [["lldp", "RUNNING", "pid 30, uptime 4:48:54"]] | PASS | Process/supervisor observed; [] |
| lldpmgrd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 40, uptime 4:48:50"]] | PASS | Process/supervisor observed; [] |
| mgmtd | DISCOVERED/OPTIONAL | RUNNING | [3678] | [["bgp", "RUNNING", "pid 43, uptime 4:53:11"]] | PASS | Process/supervisor observed; [] |
| mirrormgrd | RUNNING | RUNNING | [2933] | [["swss", "RUNNING", "pid 72, uptime 4:53:19"]] | PASS | Process/supervisor observed; [] |
| mstpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| nbrmgrd | RUNNING | RUNNING | [2944] | [["swss", "RUNNING", "pid 73, uptime 4:53:19"]] | PASS | Process/supervisor observed; [] |
| neighsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Omitted from current kernel-manager profile; nbrmgrd is required; [] |
| nvgretunnelmgrd | RUNNING | RUNNING | [2951] | [["swss", "RUNNING", "pid 76, uptime 4:53:19"]] | PASS | Process/supervisor observed; [] |
| orchagent | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| policermgrd | RUNNING | RUNNING | [2954] | [["swss", "RUNNING", "pid 78, uptime 4:53:18"]] | PASS | Process/supervisor observed; [] |
| portmgrd | RUNNING | RUNNING | [2958] | [["swss", "RUNNING", "pid 80, uptime 4:53:18"]] | PASS | Process/supervisor observed; [] |
| portsyncd | RUNNING | RUNNING | [7754] | [["swss", "RUNNING", "pid 244, uptime 4:48:40"]] | PASS | Process/supervisor observed; [] |
| qosmgrd | RUNNING | RUNNING | [2967] | [["swss", "RUNNING", "pid 81, uptime 4:53:18"]] | PASS | Process/supervisor observed; [] |
| rebootbackend | DISCOVERED/OPTIONAL | RUNNING | [2731] | [["sysmgr", "RUNNING", "pid 18, uptime 4:53:23"]] | PASS | Process/supervisor observed; [] |
| redis | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 44, uptime 4:53:38"]] | PASS | Process/supervisor observed; [] |
| redis_bmp | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 45, uptime 4:53:38"]] | PASS | Process/supervisor observed; [] |
| rest-server | DISCOVERED/OPTIONAL | RUNNING | [] | [["mgmt-framework", "RUNNING", "pid 21, uptime 4:48:57"]] | PASS | Process/supervisor observed; [] |
| rsyslogd | DISCOVERED/OPTIONAL | RUNNING | [1219, 2730, 2742, 2743, 2770, 2776, 2778, 2789, 3498, 3651, 3664, 3669, 7567, 7572, 7612] | [["snmp", "RUNNING", "pid 25, uptime 4:48:55"], ["mgmt-framework", "RUNNING", "pid 16, uptime 4:48:57"], ["lldp", "RUNNING", "pid 20, uptime 4:48:57"], ["eventd", "RUNNING", "pid 23, uptime 4:53:11"], ["gbsyncd", "RUNNING", "pid 17, uptime 4:53:12"], ["bgp", "RUNNING", "pid 38, uptime 4:53:12"], ["gnmi", "RUNNING", "pid 2776, uptime 4:53:22"], ["radv", "RUNNING", "pid 22, uptime 4:53:21"], ["syncd", "RUNNING", "pid 17, uptime 4:53:23"], ["teamd", "RUNNING", "pid 22, uptime 4:53:22"], ["sysmgr", "RUNNING", "pid 17, uptime 4:53:23"], ["swss", "RUNNING", "pid 62, uptime 4:53:23"], ["pmon", "RUNNING", "pid 25, uptime 4:53:23"], ["database", "RUNNING", "pid 95, uptime 4:53:36"]] | PASS | Process/supervisor observed; [] |
| snmp-subagent | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 31, uptime 4:48:52"]] | PASS | Process/supervisor observed; [] |
| snmpd | DISCOVERED/OPTIONAL | RUNNING | [7617] | [["snmp", "RUNNING", "pid 30, uptime 4:48:54"]] | PASS | Process/supervisor observed; [] |
| start | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 08:48 AM"], ["mgmt-framework", "EXITED", "Sep 19 08:48 AM"], ["lldp", "EXITED", "Sep 19 08:48 AM"], ["eventd", "EXITED", "Sep 19 08:44 AM"], ["gbsyncd", "EXITED", "Sep 19 08:44 AM"], ["gnmi", "EXITED", "Sep 19 08:44 AM"], ["radv", "EXITED", "Sep 19 08:44 AM"], ["teamd", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; ['2026-09-19 08:44:34,936 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| staticd | DISCOVERED/OPTIONAL | RUNNING | [3713] | [["bgp", "RUNNING", "pid 59, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| staticroutebfd | DISCOVERED/OPTIONAL | RUNNING | [3719] | [["bgp", "RUNNING", "pid 65, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| stormond | DISCOVERED/OPTIONAL | RUNNING | [2815] | [["pmon", "RUNNING", "pid 31, uptime 4:53:21"]] | PASS | Process/supervisor observed; [] |
| stpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| stpmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| supervisor-proc-exit-listener | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 16, uptime 4:48:56"], ["lldp", "RUNNING", "pid 17, uptime 4:48:58"], ["eventd", "RUNNING", "pid 20, uptime 4:53:12"], ["gbsyncd", "RUNNING", "pid 14, uptime 4:53:13"], ["bgp", "RUNNING", "pid 35, uptime 4:53:13"], ["gnmi", "RUNNING", "pid 2753, uptime 4:53:23"], ["radv", "RUNNING", "pid 17, uptime 4:53:23"], ["syncd", "RUNNING", "pid 14, uptime 4:53:25"], ["teamd", "RUNNING", "pid 16, uptime 4:53:23"], ["sysmgr", "RUNNING", "pid 14, uptime 4:53:25"], ["swss", "FATAL", "Exited too quickly (process log may have details)"], ["pmon", "RUNNING", "pid 22, uptime 4:53:24"], ["database", "RUNNING", "pid 94, uptime 4:53:36"]] | FAIL | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')]; ['2026-09-19 08:44:31,644 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 08:44:34,935 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 08:44:34,936 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| swssconfig | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| syncd | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| teammgrd | DISCOVERED/OPTIONAL | RUNNING | [2785] | [["teamd", "RUNNING", "pid 27, uptime 4:53:22"]] | PASS | Process/supervisor observed; [] |
| teamsyncd | DISCOVERED/OPTIONAL | RUNNING | [2825] | [["teamd", "RUNNING", "pid 31, uptime 4:53:20"]] | PASS | Process/supervisor observed; [] |
| tlm_teamd | DISCOVERED/OPTIONAL | RUNNING | [2786] | [["teamd", "RUNNING", "pid 28, uptime 4:53:22"]] | PASS | Process/supervisor observed; [] |
| vlanmgrd | RUNNING | RUNNING | [2987] | [["swss", "RUNNING", "pid 84, uptime 4:53:18"]] | PASS | Process/supervisor observed; [] |
| vrfmgrd | RUNNING | RUNNING | [2997] | [["swss", "RUNNING", "pid 85, uptime 4:53:18"]] | PASS | Process/supervisor observed; [] |
| waitfor_lldp_ready | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["lldp", "EXITED", "Sep 19 08:48 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| zebra | DISCOVERED/OPTIONAL | RUNNING | [3679] | [["bgp", "RUNNING", "pid 44, uptime 4:53:11"]] | PASS | Process/supervisor observed; [] |
| zsocket | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["bgp", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |

Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. Container restart counts are in raw snapshots.

## SONiCmy-switchdev-190926-2 daemon health

| Daemon | Expected | Actual | PID | Supervisor | Result | Reason / recent errors |
| --- | --- | --- | --- | --- | --- | --- |
| aclmgrd | RUNNING | RUNNING | [2949] | [["swss", "RUNNING", "pid 70, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| bgpcfgd | DISCOVERED/OPTIONAL | RUNNING | [3707] | [["bgp", "RUNNING", "pid 62, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| bgpd | DISCOVERED/OPTIONAL | RUNNING | [3705] | [["bgp", "RUNNING", "pid 60, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| bgpmon | DISCOVERED/OPTIONAL | RUNNING | [3708] | [["bgp", "RUNNING", "pid 63, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| caclmgrd | DISCOVERED/OPTIONAL | RUNNING | [1273] | [] | PASS | Process/supervisor observed; [] |
| chassis_db_init | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["pmon", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dependent-startup | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 08:49 AM"], ["mgmt-framework", "EXITED", "Sep 19 08:49 AM"], ["lldp", "EXITED", "Sep 19 08:49 AM"], ["eventd", "EXITED", "Sep 19 08:44 AM"], ["gbsyncd", "EXITED", "Sep 19 08:44 AM"], ["bgp", "EXITED", "Sep 19 08:44 AM"], ["radv", "EXITED", "Sep 19 08:44 AM"], ["gnmi", "EXITED", "Sep 19 08:44 AM"], ["syncd", "EXITED", "Sep 19 08:44 AM"], ["teamd", "EXITED", "Sep 19 08:44 AM"], ["sysmgr", "EXITED", "Sep 19 08:44 AM"], ["swss", "EXITED", "Sep 19 08:44 AM"], ["pmon", "EXITED", "Sep 19 08:44 AM"], ["database", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dialout | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3435, uptime 4:53:06"]] | PASS | Process/supervisor observed; [] |
| eventd | DISCOVERED/OPTIONAL | RUNNING | [3687] | [["eventd", "RUNNING", "pid 31, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| eventdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["eventd", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| flushdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["database", "EXITED", "Sep 19 08:49 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| fpmsyncd | DISCOVERED/OPTIONAL | RUNNING | [3709] | [["bgp", "RUNNING", "pid 64, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| gbsyncdmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["gbsyncd", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| gnmi-native | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3037, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| intfmgrd | RUNNING | RUNNING | [2953] | [["swss", "RUNNING", "pid 71, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| intfsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | No intfsyncd required here; intfmgrd handles kernel interface configuration; [] |
| lldp-syncd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 35, uptime 4:48:11"]] | PASS | Process/supervisor observed; [] |
| lldpd | DISCOVERED/OPTIONAL | RUNNING | [7567, 7569] | [["lldp", "RUNNING", "pid 29, uptime 4:48:13"]] | PASS | Process/supervisor observed; [] |
| lldpmgrd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 39, uptime 4:48:09"]] | PASS | Process/supervisor observed; [] |
| mgmtd | DISCOVERED/OPTIONAL | RUNNING | [3665] | [["bgp", "RUNNING", "pid 43, uptime 4:53:02"]] | PASS | Process/supervisor observed; [] |
| mirrormgrd | RUNNING | RUNNING | [2958] | [["swss", "RUNNING", "pid 72, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| mstpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| nbrmgrd | RUNNING | RUNNING | [2959] | [["swss", "RUNNING", "pid 73, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| neighsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Omitted from current kernel-manager profile; nbrmgrd is required; [] |
| nvgretunnelmgrd | RUNNING | RUNNING | [2961] | [["swss", "RUNNING", "pid 74, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| orchagent | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| policermgrd | RUNNING | RUNNING | [2970] | [["swss", "RUNNING", "pid 77, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| portmgrd | RUNNING | RUNNING | [2998] | [["swss", "RUNNING", "pid 79, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| portsyncd | RUNNING | RUNNING | [2808] | [["swss", "RUNNING", "pid 68, uptime 4:53:10"]] | PASS | Process/supervisor observed; [] |
| qosmgrd | RUNNING | RUNNING | [3013] | [["swss", "RUNNING", "pid 82, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| rebootbackend | DISCOVERED/OPTIONAL | RUNNING | [2747] | [["sysmgr", "RUNNING", "pid 18, uptime 4:53:13"]] | PASS | Process/supervisor observed; [] |
| redis | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 44, uptime 4:53:27"]] | PASS | Process/supervisor observed; [] |
| redis_bmp | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 45, uptime 4:53:27"]] | PASS | Process/supervisor observed; [] |
| rest-server | DISCOVERED/OPTIONAL | RUNNING | [] | [["mgmt-framework", "RUNNING", "pid 21, uptime 4:48:17"]] | PASS | Process/supervisor observed; [] |
| rsyslogd | DISCOVERED/OPTIONAL | RUNNING | [1230, 2746, 2754, 2759, 2782, 2788, 2793, 2802, 3536, 3642, 3651, 3656, 7516, 7521, 7560] | [["snmp", "RUNNING", "pid 25, uptime 4:48:15"], ["mgmt-framework", "RUNNING", "pid 16, uptime 4:48:17"], ["lldp", "RUNNING", "pid 19, uptime 4:48:17"], ["eventd", "RUNNING", "pid 24, uptime 4:53:01"], ["gbsyncd", "RUNNING", "pid 17, uptime 4:53:02"], ["bgp", "RUNNING", "pid 38, uptime 4:53:02"], ["radv", "RUNNING", "pid 23, uptime 4:53:11"], ["gnmi", "RUNNING", "pid 2788, uptime 4:53:11"], ["syncd", "RUNNING", "pid 17, uptime 4:53:12"], ["teamd", "RUNNING", "pid 21, uptime 4:53:11"], ["sysmgr", "RUNNING", "pid 17, uptime 4:53:13"], ["swss", "RUNNING", "pid 62, uptime 4:53:13"], ["pmon", "RUNNING", "pid 25, uptime 4:53:13"], ["database", "RUNNING", "pid 95, uptime 4:53:26"]] | PASS | Process/supervisor observed; [] |
| snmp-subagent | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 31, uptime 4:48:13"]] | PASS | Process/supervisor observed; [] |
| snmpd | DISCOVERED/OPTIONAL | RUNNING | [7565] | [["snmp", "RUNNING", "pid 30, uptime 4:48:15"]] | PASS | Process/supervisor observed; [] |
| start | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 08:49 AM"], ["mgmt-framework", "EXITED", "Sep 19 08:49 AM"], ["lldp", "EXITED", "Sep 19 08:49 AM"], ["eventd", "EXITED", "Sep 19 08:44 AM"], ["gbsyncd", "EXITED", "Sep 19 08:44 AM"], ["radv", "EXITED", "Sep 19 08:44 AM"], ["gnmi", "EXITED", "Sep 19 08:44 AM"], ["teamd", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; ['2026-09-19 08:44:45,333 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| staticd | DISCOVERED/OPTIONAL | RUNNING | [3704] | [["bgp", "RUNNING", "pid 59, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| staticroutebfd | DISCOVERED/OPTIONAL | RUNNING | [3710] | [["bgp", "RUNNING", "pid 65, uptime 4:52:59"]] | PASS | Process/supervisor observed; [] |
| stormond | DISCOVERED/OPTIONAL | RUNNING | [2812] | [["pmon", "RUNNING", "pid 31, uptime 4:53:10"]] | PASS | Process/supervisor observed; [] |
| stpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| stpmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| supervisor-proc-exit-listener | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 16, uptime 4:48:16"], ["lldp", "RUNNING", "pid 16, uptime 4:48:18"], ["eventd", "RUNNING", "pid 21, uptime 4:53:02"], ["gbsyncd", "RUNNING", "pid 14, uptime 4:53:03"], ["bgp", "RUNNING", "pid 35, uptime 4:53:03"], ["radv", "RUNNING", "pid 18, uptime 4:53:12"], ["gnmi", "RUNNING", "pid 2765, uptime 4:53:12"], ["syncd", "RUNNING", "pid 14, uptime 4:53:14"], ["teamd", "RUNNING", "pid 15, uptime 4:53:12"], ["sysmgr", "RUNNING", "pid 14, uptime 4:53:14"], ["swss", "FATAL", "Exited too quickly (process log may have details)"], ["pmon", "RUNNING", "pid 22, uptime 4:53:14"], ["database", "RUNNING", "pid 94, uptime 4:53:26"]] | FAIL | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')]; ['2026-09-19 08:44:42,057 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 08:44:45,332 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 08:44:45,333 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| swssconfig | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| syncd | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| teammgrd | DISCOVERED/OPTIONAL | RUNNING | [2798] | [["teamd", "RUNNING", "pid 26, uptime 4:53:11"]] | PASS | Process/supervisor observed; [] |
| teamsyncd | DISCOVERED/OPTIONAL | RUNNING | [2838] | [["teamd", "RUNNING", "pid 30, uptime 4:53:09"]] | PASS | Process/supervisor observed; [] |
| tlm_teamd | DISCOVERED/OPTIONAL | RUNNING | [2799] | [["teamd", "RUNNING", "pid 27, uptime 4:53:11"]] | PASS | Process/supervisor observed; [] |
| vlanmgrd | RUNNING | RUNNING | [3016] | [["swss", "RUNNING", "pid 84, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| vrfmgrd | RUNNING | RUNNING | [3018] | [["swss", "RUNNING", "pid 86, uptime 4:53:08"]] | PASS | Process/supervisor observed; [] |
| waitfor_lldp_ready | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["lldp", "EXITED", "Sep 19 08:49 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| zebra | DISCOVERED/OPTIONAL | RUNNING | [3666] | [["bgp", "RUNNING", "pid 44, uptime 4:53:02"]] | PASS | Process/supervisor observed; [] |
| zsocket | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["bgp", "EXITED", "Sep 19 08:44 AM"]] | N/A | Not running; not required by this switchdev profile; [] |

Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. Container restart counts are in raw snapshots.

## SONiCmy-switchdev-190926-3 daemon health

| Daemon | Expected | Actual | PID | Supervisor | Result | Reason / recent errors |
| --- | --- | --- | --- | --- | --- | --- |
| aclmgrd | RUNNING | RUNNING | [2928] | [["swss", "RUNNING", "pid 70, uptime 4:29:47"]] | PASS | Process/supervisor observed; [] |
| bgpcfgd | DISCOVERED/OPTIONAL | RUNNING | [3744] | [["bgp", "RUNNING", "pid 62, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| bgpd | DISCOVERED/OPTIONAL | RUNNING | [3742] | [["bgp", "RUNNING", "pid 60, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| bgpmon | DISCOVERED/OPTIONAL | RUNNING | [3745] | [["bgp", "RUNNING", "pid 63, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| caclmgrd | DISCOVERED/OPTIONAL | RUNNING | [1280] | [] | PASS | Process/supervisor observed; [] |
| chassis_db_init | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["pmon", "EXITED", "Sep 19 09:08 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dependent-startup | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 09:12 AM"], ["mgmt-framework", "EXITED", "Sep 19 09:12 AM"], ["lldp", "EXITED", "Sep 19 09:12 AM"], ["eventd", "EXITED", "Sep 19 09:08 AM"], ["gbsyncd", "EXITED", "Sep 19 09:08 AM"], ["bgp", "EXITED", "Sep 19 09:08 AM"], ["gnmi", "EXITED", "Sep 19 09:08 AM"], ["radv", "EXITED", "Sep 19 09:08 AM"], ["syncd", "EXITED", "Sep 19 09:08 AM"], ["teamd", "EXITED", "Sep 19 09:08 AM"], ["sysmgr", "EXITED", "Sep 19 09:08 AM"], ["swss", "EXITED", "Sep 19 09:08 AM"], ["pmon", "EXITED", "Sep 19 09:08 AM"], ["database", "EXITED", "Sep 19 09:07 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| dialout | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3508, uptime 4:29:42"]] | PASS | Process/supervisor observed; [] |
| eventd | DISCOVERED/OPTIONAL | RUNNING | [3726] | [["eventd", "RUNNING", "pid 30, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| eventdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["eventd", "EXITED", "Sep 19 09:08 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| flushdb | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["database", "EXITED", "Sep 19 09:12 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| fpmsyncd | DISCOVERED/OPTIONAL | RUNNING | [3746] | [["bgp", "RUNNING", "pid 64, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| gbsyncdmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["gbsyncd", "EXITED", "Sep 19 09:08 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| gnmi-native | DISCOVERED/OPTIONAL | RUNNING | [] | [["gnmi", "RUNNING", "pid 3291, uptime 4:29:44"]] | PASS | Process/supervisor observed; [] |
| intfmgrd | RUNNING | RUNNING | [2933] | [["swss", "RUNNING", "pid 71, uptime 4:29:47"]] | PASS | Process/supervisor observed; [] |
| intfsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | No intfsyncd required here; intfmgrd handles kernel interface configuration; [] |
| lldp-syncd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 35, uptime 4:25:30"]] | PASS | Process/supervisor observed; [] |
| lldpd | DISCOVERED/OPTIONAL | RUNNING | [7408, 7410] | [["lldp", "RUNNING", "pid 29, uptime 4:25:32"]] | PASS | Process/supervisor observed; [] |
| lldpmgrd | DISCOVERED/OPTIONAL | RUNNING | [] | [["lldp", "RUNNING", "pid 39, uptime 4:25:28"]] | PASS | Process/supervisor observed; [] |
| mgmtd | DISCOVERED/OPTIONAL | RUNNING | [3678] | [["bgp", "RUNNING", "pid 43, uptime 4:29:38"]] | PASS | Process/supervisor observed; [] |
| mirrormgrd | RUNNING | RUNNING | [2937] | [["swss", "RUNNING", "pid 72, uptime 4:29:47"]] | PASS | Process/supervisor observed; [] |
| mstpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| nbrmgrd | RUNNING | RUNNING | [2947] | [["swss", "RUNNING", "pid 74, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| neighsyncd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Omitted from current kernel-manager profile; nbrmgrd is required; [] |
| nvgretunnelmgrd | RUNNING | RUNNING | [2955] | [["swss", "RUNNING", "pid 75, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| orchagent | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| policermgrd | RUNNING | RUNNING | [2958] | [["swss", "RUNNING", "pid 77, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| portmgrd | RUNNING | RUNNING | [2965] | [["swss", "RUNNING", "pid 79, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| portsyncd | RUNNING | RUNNING | [2800] | [["swss", "RUNNING", "pid 68, uptime 4:29:49"]] | PASS | Process/supervisor observed; [] |
| qosmgrd | RUNNING | RUNNING | [2975] | [["swss", "RUNNING", "pid 81, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| rebootbackend | DISCOVERED/OPTIONAL | RUNNING | [2736] | [["sysmgr", "RUNNING", "pid 18, uptime 4:29:51"]] | PASS | Process/supervisor observed; [] |
| redis | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 45, uptime 4:30:05"]] | PASS | Process/supervisor observed; [] |
| redis_bmp | DISCOVERED/OPTIONAL | RUNNING | [] | [["database", "RUNNING", "pid 46, uptime 4:30:05"]] | PASS | Process/supervisor observed; [] |
| rest-server | DISCOVERED/OPTIONAL | RUNNING | [] | [["mgmt-framework", "RUNNING", "pid 17, uptime 4:25:36"]] | PASS | Process/supervisor observed; [] |
| rsyslogd | DISCOVERED/OPTIONAL | RUNNING | [1237, 2735, 2743, 2752, 2775, 2781, 2782, 2794, 3507, 3650, 3660, 3669, 7358, 7363, 7402] | [["snmp", "RUNNING", "pid 25, uptime 4:25:34"], ["mgmt-framework", "RUNNING", "pid 15, uptime 4:25:36"], ["lldp", "RUNNING", "pid 19, uptime 4:25:37"], ["eventd", "RUNNING", "pid 24, uptime 4:29:38"], ["gbsyncd", "RUNNING", "pid 17, uptime 4:29:39"], ["bgp", "RUNNING", "pid 38, uptime 4:29:38"], ["gnmi", "RUNNING", "pid 2781, uptime 4:29:48"], ["radv", "RUNNING", "pid 23, uptime 4:29:48"], ["syncd", "RUNNING", "pid 17, uptime 4:29:50"], ["teamd", "RUNNING", "pid 21, uptime 4:29:49"], ["sysmgr", "RUNNING", "pid 17, uptime 4:29:51"], ["swss", "RUNNING", "pid 62, uptime 4:29:51"], ["pmon", "RUNNING", "pid 25, uptime 4:29:51"], ["database", "RUNNING", "pid 96, uptime 4:30:04"]] | PASS | Process/supervisor observed; [] |
| snmp-subagent | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 31, uptime 4:25:32"]] | PASS | Process/supervisor observed; [] |
| snmpd | DISCOVERED/OPTIONAL | RUNNING | [7407] | [["snmp", "RUNNING", "pid 30, uptime 4:25:34"]] | PASS | Process/supervisor observed; [] |
| start | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["snmp", "EXITED", "Sep 19 09:12 AM"], ["mgmt-framework", "EXITED", "Sep 19 09:12 AM"], ["lldp", "EXITED", "Sep 19 09:12 AM"], ["eventd", "EXITED", "Sep 19 09:08 AM"], ["gbsyncd", "EXITED", "Sep 19 09:08 AM"], ["gnmi", "EXITED", "Sep 19 09:08 AM"], ["radv", "EXITED", "Sep 19 09:08 AM"], ["teamd", "EXITED", "Sep 19 09:08 AM"]] | N/A | Not running; not required by this switchdev profile; ['2026-09-19 09:08:08,068 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| staticd | DISCOVERED/OPTIONAL | RUNNING | [3741] | [["bgp", "RUNNING", "pid 59, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| staticroutebfd | DISCOVERED/OPTIONAL | RUNNING | [3747] | [["bgp", "RUNNING", "pid 65, uptime 4:29:36"]] | PASS | Process/supervisor observed; [] |
| stormond | DISCOVERED/OPTIONAL | RUNNING | [2805] | [["pmon", "RUNNING", "pid 31, uptime 4:29:49"]] | PASS | Process/supervisor observed; [] |
| stpd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| stpmgrd | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [] | N/A | Not running; not required by this switchdev profile; [] |
| supervisor-proc-exit-listener | DISCOVERED/OPTIONAL | RUNNING | [] | [["snmp", "RUNNING", "pid 16, uptime 4:25:36"], ["lldp", "RUNNING", "pid 16, uptime 4:25:38"], ["eventd", "RUNNING", "pid 21, uptime 4:29:39"], ["gbsyncd", "RUNNING", "pid 14, uptime 4:29:40"], ["bgp", "RUNNING", "pid 35, uptime 4:29:39"], ["gnmi", "RUNNING", "pid 2758, uptime 4:29:50"], ["radv", "RUNNING", "pid 18, uptime 4:29:49"], ["syncd", "RUNNING", "pid 14, uptime 4:29:51"], ["teamd", "RUNNING", "pid 15, uptime 4:29:51"], ["sysmgr", "RUNNING", "pid 14, uptime 4:29:53"], ["swss", "FATAL", "Exited too quickly (process log may have details)"], ["pmon", "RUNNING", "pid 22, uptime 4:29:52"], ["database", "RUNNING", "pid 95, uptime 4:30:04"]] | FAIL | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')]; ['2026-09-19 09:08:04,885 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 09:08:08,061 WARN exited: supervisor-proc-exit-listener (exit status 5; not expected)', '2026-09-19 09:08:08,068 INFO gave up: supervisor-proc-exit-listener entered FATAL state, too many start retries too quickly'] |
| swssconfig | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| syncd | DISABLED | NOT RUNNING | [] | [] | PASS | Expected disabled in switchdev mode; [] |
| teammgrd | DISCOVERED/OPTIONAL | RUNNING | [2790] | [["teamd", "RUNNING", "pid 26, uptime 4:29:49"]] | PASS | Process/supervisor observed; [] |
| teamsyncd | DISCOVERED/OPTIONAL | RUNNING | [2829] | [["teamd", "RUNNING", "pid 30, uptime 4:29:47"]] | PASS | Process/supervisor observed; [] |
| tlm_teamd | DISCOVERED/OPTIONAL | RUNNING | [2791] | [["teamd", "RUNNING", "pid 27, uptime 4:29:49"]] | PASS | Process/supervisor observed; [] |
| vlanmgrd | RUNNING | RUNNING | [2996] | [["swss", "RUNNING", "pid 84, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| vrfmgrd | RUNNING | RUNNING | [3010] | [["swss", "RUNNING", "pid 86, uptime 4:29:46"]] | PASS | Process/supervisor observed; [] |
| waitfor_lldp_ready | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["lldp", "EXITED", "Sep 19 09:12 AM"]] | N/A | Not running; not required by this switchdev profile; [] |
| zebra | DISCOVERED/OPTIONAL | RUNNING | [3679] | [["bgp", "RUNNING", "pid 44, uptime 4:29:38"]] | PASS | Process/supervisor observed; [] |
| zsocket | DISCOVERED/OPTIONAL | NOT RUNNING | [] | [["bgp", "EXITED", "Sep 19 09:08 AM"]] | N/A | Not running; not required by this switchdev profile; [] |

Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. Container restart counts are in raw snapshots.

## Interfaces

| Switch | Topology port | SONiC | Linux | Admin/oper/carrier | MTU/MAC | Master/VLANs | IPs | Peer |
| --- | --- | --- | --- | --- | --- | --- | --- | --- |
| SONiCmy-switchdev-190926-1 | eth1 | Ethernet0 | Ethernet0 | up/up/1 | [9100, "0c:96:43:22:00:01"] | [null, []] | [{"family": "inet", "local": "10.0.0.0", "prefixlen": 31, "scope": "global", "label": "Ethernet0", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}, {"family": "inet6", "local": "fe80::e96:43ff:fe22:1", "prefixlen": 64, "scope": "link", "protocol": "kernel_ll", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}] | SONiCmy-switchdev-190926-2:eth1 |
| SONiCmy-switchdev-190926-1 | eth2 | Ethernet4 | Ethernet4 | up/up/1 | [9100, "0c:96:43:22:00:02"] | [null, []] | [{"family": "inet", "local": "10.0.0.2", "prefixlen": 31, "scope": "global", "label": "Ethernet4", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}, {"family": "inet6", "local": "fe80::e96:43ff:fe22:2", "prefixlen": 64, "scope": "link", "protocol": "kernel_ll", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}] | SONiCmy-switchdev-190926-3:eth2 |
| SONiCmy-switchdev-190926-2 | eth1 | Ethernet0 | Ethernet0 | up/up/1 | [9100, "0c:08:41:9b:00:01"] | [null, []] | [{"family": "inet", "local": "10.0.0.0", "prefixlen": 31, "scope": "global", "label": "Ethernet0", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}, {"family": "inet6", "local": "fe80::e08:41ff:fe9b:1", "prefixlen": 64, "scope": "link", "protocol": "kernel_ll", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}] | SONiCmy-switchdev-190926-1:eth1 |
| SONiCmy-switchdev-190926-2 | eth2 | Ethernet4 | Ethernet4 | up/up/1 | [9100, "0c:08:41:9b:00:02"] | [null, []] | [{"family": "inet", "local": "10.0.0.2", "prefixlen": 31, "scope": "global", "label": "Ethernet4", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}, {"family": "inet6", "local": "fe80::e08:41ff:fe9b:2", "prefixlen": 64, "scope": "link", "protocol": "kernel_ll", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}] | SONiCmy-switchdev-190926-3:eth1 |
| SONiCmy-switchdev-190926-3 | eth1 | Ethernet0 | Ethernet0 | up/up/1 | [9100, "0c:8f:b4:9a:00:01"] | [null, []] | [{"family": "inet", "local": "10.0.0.0", "prefixlen": 31, "scope": "global", "label": "Ethernet0", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}, {"family": "inet6", "local": "fe80::e8f:b4ff:fe9a:1", "prefixlen": 64, "scope": "link", "protocol": "kernel_ll", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}] | SONiCmy-switchdev-190926-2:eth2 |
| SONiCmy-switchdev-190926-3 | eth2 | Ethernet4 | Ethernet4 | up/up/1 | [9100, "0c:8f:b4:9a:00:02"] | [null, []] | [{"family": "inet", "local": "10.0.0.2", "prefixlen": 31, "scope": "global", "label": "Ethernet4", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}, {"family": "inet6", "local": "fe80::e8f:b4ff:fe9a:2", "prefixlen": 64, "scope": "link", "protocol": "kernel_ll", "valid_life_time": 4294967295, "preferred_life_time": 4294967295}] | SONiCmy-switchdev-190926-1:eth2 |

## Checks and explanations

| Switch | Check | Result | Critical | Reason |
| --- | --- | --- | --- | --- |
| topology | Topology provenance | WARN | False | Using saved/operator topology; confirm current cabling. Two-sided carrier alone does not prove peer identity |
| SONiCmy-switchdev-190926-1 | Connection | PASS | True | Read-only SONiC probe returned hostname sonic |
| SONiCmy-switchdev-190926-1 | Node running | PASS | True | Confirmed reachable execution |
| SONiCmy-switchdev-190926-1 | SONiC identity | PASS | True | ---<br>build_version: 'feature_switchdev.0-dirty-20260917.213514'<br>debian_version: '13.6'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Thu Sep 17 19:21:48 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926-1 | Tool ip | PASS | True | /usr/sbin/ip |
| SONiCmy-switchdev-190926-1 | Tool bridge | PASS | True | /usr/sbin/bridge |
| SONiCmy-switchdev-190926-1 | Tool tc | PASS | True | /usr/sbin/tc |
| SONiCmy-switchdev-190926-1 | CONFIG_DB | PASS | True | reachable; size=228 |
| SONiCmy-switchdev-190926-1 | STATE_DB | PASS | True | reachable; size=770 |
| SONiCmy-switchdev-190926-1 | APPL_DB | PASS | True | reachable; size=3 |
| SONiCmy-switchdev-190926-1 | APPL_DB use | PASS | False | {'stp_telemetry': [], 'lldp_metadata': ['LLDP_LOC_CHASSIS', 'LLDP_ENTRY_TABLE:Ethernet0', 'LLDP_ENTRY_TABLE:Ethernet4'], 'forwarding': [], 'other': []}; LLDP/STP telemetry is not automatically a bypass failure |
| SONiCmy-switchdev-190926-1 | ASIC_DB | N/A | False | Size=0; static entries alone cannot prove active syncd |
| SONiCmy-switchdev-190926-1 | Daemon aclmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon bgpcfgd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon bgpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon bgpmon | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon caclmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon chassis_db_init | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon dependent-startup | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon dialout | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon eventd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon eventdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon flushdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon fpmsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon gbsyncdmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon gnmi-native | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon intfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon intfsyncd | N/A | False | No intfsyncd required here; intfmgrd handles kernel interface configuration |
| SONiCmy-switchdev-190926-1 | Daemon lldp-syncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon lldpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon lldpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon mgmtd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon mirrormgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon mstpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon nbrmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon neighsyncd | N/A | False | Omitted from current kernel-manager profile; nbrmgrd is required |
| SONiCmy-switchdev-190926-1 | Daemon nvgretunnelmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon orchagent | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-1 | Daemon policermgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon portmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon portsyncd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon qosmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon rebootbackend | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon redis | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon redis_bmp | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon rest-server | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon rsyslogd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon snmp-subagent | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon snmpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon start | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon staticd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon staticroutebfd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon stormond | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon stpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon stpmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon supervisor-proc-exit-listener | FAIL | True | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')] |
| SONiCmy-switchdev-190926-1 | Daemon swssconfig | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-1 | Daemon syncd | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-1 | Daemon teammgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon teamsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon tlm_teamd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon vlanmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon vrfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon waitfor_lldp_ready | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Daemon zebra | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-1 | Daemon zsocket | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-1 | Container syncd | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 2229, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T08:44:22.949205316Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-1 | Container swss | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 1630, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T08:44:19.875190268Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-1 | Container database | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 880, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T08:44:13.758012701Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-1 | Host services | FAIL | True | system-health.service    loaded failed failed SONiC system health monitor<br>watchdog-control.service loaded failed failed watchdog control service |
| SONiCmy-switchdev-190926-1 | Diagnostic show_interfaces | PASS | False | Command output retained |
| SONiCmy-switchdev-190926-1 | Diagnostic lldp | PASS | False | Command output retained |
| SONiCmy-switchdev-190926-1 | Kernel links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-1 | Kernel addresses | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-1 | Kernel bridge_links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-1 | Kernel vlans | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-1 | Kernel fdb | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-1 | Kernel qdiscs | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-1 | Mapping eth1 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926-1 | Link eth1 | PASS | True | admin=up oper=up carrier=1 |
| SONiCmy-switchdev-190926-1 | CONFIG/kernel eth1 | PASS | True | CONFIG admin/MTU=('up', '9100'); kernel=('up', 9100) |
| SONiCmy-switchdev-190926-1 | PORT_TABLE eth1 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'up', 'admin_status': 'up', 'mtu': '9100'} |
| SONiCmy-switchdev-190926-1 | Bridge membership eth1 | FAIL | True | Master=None; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926-1 | L2 port addressing eth1 | FAIL | True | Routed addresses on intended L2 port: [{'family': 'inet', 'local': '10.0.0.0', 'prefixlen': 31, 'scope': 'global', 'label': 'Ethernet0', 'valid_life_time': 4294967295, 'preferred_life_time': 4294967295}] |
| SONiCmy-switchdev-190926-1 | IP intent eth1 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926-1 | Mapping eth2 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926-1 | Link eth2 | PASS | True | admin=up oper=up carrier=1 |
| SONiCmy-switchdev-190926-1 | CONFIG/kernel eth2 | PASS | True | CONFIG admin/MTU=('up', '9100'); kernel=('up', 9100) |
| SONiCmy-switchdev-190926-1 | PORT_TABLE eth2 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'up', 'admin_status': 'up', 'mtu': '9100'} |
| SONiCmy-switchdev-190926-1 | Bridge membership eth2 | FAIL | True | Master=None; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926-1 | L2 port addressing eth2 | FAIL | True | Routed addresses on intended L2 port: [{'family': 'inet', 'local': '10.0.0.2', 'prefixlen': 31, 'scope': 'global', 'label': 'Ethernet4', 'valid_life_time': 4294967295, 'preferred_life_time': 4294967295}] |
| SONiCmy-switchdev-190926-1 | IP intent eth2 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926-1 | Unpopulated configured ports | WARN | False | ['Ethernet100', 'Ethernet104', 'Ethernet108', 'Ethernet112', 'Ethernet116', 'Ethernet120', 'Ethernet124', 'Ethernet36', 'Ethernet40', 'Ethernet44', 'Ethernet48', 'Ethernet52', 'Ethernet56', 'Ethernet60', 'Ethernet64', 'Ethernet68', 'Ethernet72', 'Ethernet76', 'Ethernet80', 'Ethernet84', 'Ethernet88', 'Ethernet92', 'Ethernet96']; outside discovered links |
| SONiCmy-switchdev-190926-2 | Connection | PASS | True | Read-only SONiC probe returned hostname sonic |
| SONiCmy-switchdev-190926-2 | Node running | PASS | True | Confirmed reachable execution |
| SONiCmy-switchdev-190926-2 | SONiC identity | PASS | True | ---<br>build_version: 'feature_switchdev.0-dirty-20260917.213514'<br>debian_version: '13.6'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Thu Sep 17 19:21:48 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926-2 | Tool ip | PASS | True | /usr/sbin/ip |
| SONiCmy-switchdev-190926-2 | Tool bridge | PASS | True | /usr/sbin/bridge |
| SONiCmy-switchdev-190926-2 | Tool tc | PASS | True | /usr/sbin/tc |
| SONiCmy-switchdev-190926-2 | CONFIG_DB | PASS | True | reachable; size=228 |
| SONiCmy-switchdev-190926-2 | STATE_DB | PASS | True | reachable; size=770 |
| SONiCmy-switchdev-190926-2 | APPL_DB | PASS | True | reachable; size=3 |
| SONiCmy-switchdev-190926-2 | APPL_DB use | PASS | False | {'stp_telemetry': [], 'lldp_metadata': ['LLDP_LOC_CHASSIS', 'LLDP_ENTRY_TABLE:Ethernet4', 'LLDP_ENTRY_TABLE:Ethernet0'], 'forwarding': [], 'other': []}; LLDP/STP telemetry is not automatically a bypass failure |
| SONiCmy-switchdev-190926-2 | ASIC_DB | N/A | False | Size=0; static entries alone cannot prove active syncd |
| SONiCmy-switchdev-190926-2 | Daemon aclmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon bgpcfgd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon bgpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon bgpmon | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon caclmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon chassis_db_init | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon dependent-startup | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon dialout | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon eventd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon eventdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon flushdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon fpmsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon gbsyncdmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon gnmi-native | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon intfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon intfsyncd | N/A | False | No intfsyncd required here; intfmgrd handles kernel interface configuration |
| SONiCmy-switchdev-190926-2 | Daemon lldp-syncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon lldpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon lldpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon mgmtd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon mirrormgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon mstpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon nbrmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon neighsyncd | N/A | False | Omitted from current kernel-manager profile; nbrmgrd is required |
| SONiCmy-switchdev-190926-2 | Daemon nvgretunnelmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon orchagent | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-2 | Daemon policermgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon portmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon portsyncd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon qosmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon rebootbackend | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon redis | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon redis_bmp | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon rest-server | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon rsyslogd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon snmp-subagent | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon snmpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon start | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon staticd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon staticroutebfd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon stormond | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon stpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon stpmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon supervisor-proc-exit-listener | FAIL | True | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')] |
| SONiCmy-switchdev-190926-2 | Daemon swssconfig | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-2 | Daemon syncd | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-2 | Daemon teammgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon teamsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon tlm_teamd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon vlanmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon vrfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon waitfor_lldp_ready | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Daemon zebra | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-2 | Daemon zsocket | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-2 | Container syncd | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 2234, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T08:44:33.60169785Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-2 | Container swss | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 1649, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T08:44:30.6199299Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-2 | Container database | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 887, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T08:44:24.174464154Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-2 | Host services | FAIL | True | system-health.service    loaded failed failed SONiC system health monitor<br>watchdog-control.service loaded failed failed watchdog control service |
| SONiCmy-switchdev-190926-2 | Diagnostic show_interfaces | PASS | False | Command output retained |
| SONiCmy-switchdev-190926-2 | Diagnostic lldp | PASS | False | Command output retained |
| SONiCmy-switchdev-190926-2 | Kernel links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-2 | Kernel addresses | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-2 | Kernel bridge_links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-2 | Kernel vlans | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-2 | Kernel fdb | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-2 | Kernel qdiscs | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-2 | Mapping eth1 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926-2 | Link eth1 | PASS | True | admin=up oper=up carrier=1 |
| SONiCmy-switchdev-190926-2 | CONFIG/kernel eth1 | PASS | True | CONFIG admin/MTU=('up', '9100'); kernel=('up', 9100) |
| SONiCmy-switchdev-190926-2 | PORT_TABLE eth1 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'up', 'admin_status': 'up', 'mtu': '9100'} |
| SONiCmy-switchdev-190926-2 | Bridge membership eth1 | FAIL | True | Master=None; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926-2 | L2 port addressing eth1 | FAIL | True | Routed addresses on intended L2 port: [{'family': 'inet', 'local': '10.0.0.0', 'prefixlen': 31, 'scope': 'global', 'label': 'Ethernet0', 'valid_life_time': 4294967295, 'preferred_life_time': 4294967295}] |
| SONiCmy-switchdev-190926-2 | IP intent eth1 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926-2 | Mapping eth2 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926-2 | Link eth2 | PASS | True | admin=up oper=up carrier=1 |
| SONiCmy-switchdev-190926-2 | CONFIG/kernel eth2 | PASS | True | CONFIG admin/MTU=('up', '9100'); kernel=('up', 9100) |
| SONiCmy-switchdev-190926-2 | PORT_TABLE eth2 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'up', 'admin_status': 'up', 'mtu': '9100'} |
| SONiCmy-switchdev-190926-2 | Bridge membership eth2 | FAIL | True | Master=None; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926-2 | L2 port addressing eth2 | FAIL | True | Routed addresses on intended L2 port: [{'family': 'inet', 'local': '10.0.0.2', 'prefixlen': 31, 'scope': 'global', 'label': 'Ethernet4', 'valid_life_time': 4294967295, 'preferred_life_time': 4294967295}] |
| SONiCmy-switchdev-190926-2 | IP intent eth2 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926-2 | Unpopulated configured ports | WARN | False | ['Ethernet100', 'Ethernet104', 'Ethernet108', 'Ethernet112', 'Ethernet116', 'Ethernet120', 'Ethernet124', 'Ethernet36', 'Ethernet40', 'Ethernet44', 'Ethernet48', 'Ethernet52', 'Ethernet56', 'Ethernet60', 'Ethernet64', 'Ethernet68', 'Ethernet72', 'Ethernet76', 'Ethernet80', 'Ethernet84', 'Ethernet88', 'Ethernet92', 'Ethernet96']; outside discovered links |
| SONiCmy-switchdev-190926-3 | Connection | PASS | True | Read-only SONiC probe returned hostname sonic |
| SONiCmy-switchdev-190926-3 | Node running | PASS | True | Confirmed reachable execution |
| SONiCmy-switchdev-190926-3 | SONiC identity | PASS | True | ---<br>build_version: 'feature_switchdev.0-dirty-20260917.213514'<br>debian_version: '13.6'<br>kernel_version: '6.12.41+deb13-sonic-amd64'<br>asic_type: vs<br>asic_subtype: 'vs'<br>commit_id: '2af129b13'<br>branch: 'feature/switchdev'<br>release: 'none'<br>build_date: Thu Sep 17 19:21:48 UTC 2026<br>build_number: 0<br>built_by: mahmut@mahmut-dr<br>libswsscommon: 1.0.0<br>sonic-ctrmgrd-rs: 1.0.0<br>sonic-host-services-rs: 1.0.0<br>sonic_utilities: 1.2<br>sonic_os_version: 13<br>secure_boot_image: 'no'<br> |
| SONiCmy-switchdev-190926-3 | Tool ip | PASS | True | /usr/sbin/ip |
| SONiCmy-switchdev-190926-3 | Tool bridge | PASS | True | /usr/sbin/bridge |
| SONiCmy-switchdev-190926-3 | Tool tc | PASS | True | /usr/sbin/tc |
| SONiCmy-switchdev-190926-3 | CONFIG_DB | PASS | True | reachable; size=228 |
| SONiCmy-switchdev-190926-3 | STATE_DB | PASS | True | reachable; size=771 |
| SONiCmy-switchdev-190926-3 | APPL_DB | PASS | True | reachable; size=3 |
| SONiCmy-switchdev-190926-3 | APPL_DB use | PASS | False | {'stp_telemetry': [], 'lldp_metadata': ['LLDP_LOC_CHASSIS', 'LLDP_ENTRY_TABLE:Ethernet4', 'LLDP_ENTRY_TABLE:Ethernet0'], 'forwarding': [], 'other': []}; LLDP/STP telemetry is not automatically a bypass failure |
| SONiCmy-switchdev-190926-3 | ASIC_DB | N/A | False | Size=0; static entries alone cannot prove active syncd |
| SONiCmy-switchdev-190926-3 | Daemon aclmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon bgpcfgd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon bgpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon bgpmon | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon caclmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon chassis_db_init | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon dependent-startup | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon dialout | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon eventd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon eventdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon flushdb | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon fpmsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon gbsyncdmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon gnmi-native | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon intfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon intfsyncd | N/A | False | No intfsyncd required here; intfmgrd handles kernel interface configuration |
| SONiCmy-switchdev-190926-3 | Daemon lldp-syncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon lldpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon lldpmgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon mgmtd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon mirrormgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon mstpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon nbrmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon neighsyncd | N/A | False | Omitted from current kernel-manager profile; nbrmgrd is required |
| SONiCmy-switchdev-190926-3 | Daemon nvgretunnelmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon orchagent | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-3 | Daemon policermgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon portmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon portsyncd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon qosmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon rebootbackend | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon redis | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon redis_bmp | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon rest-server | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon rsyslogd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon snmp-subagent | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon snmpd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon start | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon staticd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon staticroutebfd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon stormond | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon stpd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon stpmgrd | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon supervisor-proc-exit-listener | FAIL | True | Supervisor failure: [('swss', 'FATAL', 'Exited too quickly (process log may have details)')] |
| SONiCmy-switchdev-190926-3 | Daemon swssconfig | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-3 | Daemon syncd | PASS | True | Expected disabled in switchdev mode |
| SONiCmy-switchdev-190926-3 | Daemon teammgrd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon teamsyncd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon tlm_teamd | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon vlanmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon vrfmgrd | PASS | True | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon waitfor_lldp_ready | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Daemon zebra | PASS | False | Process/supervisor observed |
| SONiCmy-switchdev-190926-3 | Daemon zsocket | N/A | False | Not running; not required by this switchdev profile |
| SONiCmy-switchdev-190926-3 | Container syncd | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 2240, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T09:07:56.326037105Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-3 | Container swss | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 1643, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T09:07:53.338983102Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-3 | Container database | PASS | True | state={'Status': 'running', 'Running': True, 'Paused': False, 'Restarting': False, 'OOMKilled': False, 'Dead': False, 'Pid': 890, 'ExitCode': 0, 'Error': '', 'StartedAt': '2026-09-19T09:07:47.150960697Z', 'FinishedAt': '0001-01-01T00:00:00Z'}; restarts=0 |
| SONiCmy-switchdev-190926-3 | Host services | FAIL | True | system-health.service    loaded failed failed SONiC system health monitor<br>watchdog-control.service loaded failed failed watchdog control service |
| SONiCmy-switchdev-190926-3 | Diagnostic show_interfaces | PASS | False | Command output retained |
| SONiCmy-switchdev-190926-3 | Diagnostic lldp | PASS | False | Command output retained |
| SONiCmy-switchdev-190926-3 | Kernel links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-3 | Kernel addresses | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-3 | Kernel bridge_links | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-3 | Kernel vlans | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-3 | Kernel fdb | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-3 | Kernel qdiscs | PASS | True | Structured kernel evidence collected |
| SONiCmy-switchdev-190926-3 | Mapping eth1 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926-3 | Link eth1 | PASS | True | admin=up oper=up carrier=1 |
| SONiCmy-switchdev-190926-3 | CONFIG/kernel eth1 | PASS | True | CONFIG admin/MTU=('up', '9100'); kernel=('up', 9100) |
| SONiCmy-switchdev-190926-3 | PORT_TABLE eth1 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'up', 'admin_status': 'up', 'mtu': '9100'} |
| SONiCmy-switchdev-190926-3 | Bridge membership eth1 | FAIL | True | Master=None; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926-3 | L2 port addressing eth1 | FAIL | True | Routed addresses on intended L2 port: [{'family': 'inet', 'local': '10.0.0.0', 'prefixlen': 31, 'scope': 'global', 'label': 'Ethernet0', 'valid_life_time': 4294967295, 'preferred_life_time': 4294967295}] |
| SONiCmy-switchdev-190926-3 | IP intent eth1 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926-3 | Mapping eth2 | PASS | True | CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified |
| SONiCmy-switchdev-190926-3 | Link eth2 | PASS | True | admin=up oper=up carrier=1 |
| SONiCmy-switchdev-190926-3 | CONFIG/kernel eth2 | PASS | True | CONFIG admin/MTU=('up', '9100'); kernel=('up', 9100) |
| SONiCmy-switchdev-190926-3 | PORT_TABLE eth2 | PASS | True | {'state': 'ok', 'netdev_oper_status': 'up', 'admin_status': 'up', 'mtu': '9100'} |
| SONiCmy-switchdev-190926-3 | Bridge membership eth2 | FAIL | True | Master=None; triangle needs an existing L2 domain |
| SONiCmy-switchdev-190926-3 | L2 port addressing eth2 | FAIL | True | Routed addresses on intended L2 port: [{'family': 'inet', 'local': '10.0.0.2', 'prefixlen': 31, 'scope': 'global', 'label': 'Ethernet4', 'valid_life_time': 4294967295, 'preferred_life_time': 4294967295}] |
| SONiCmy-switchdev-190926-3 | IP intent eth2 | PASS | True | Missing kernel addresses: [] |
| SONiCmy-switchdev-190926-3 | Unpopulated configured ports | WARN | False | ['Ethernet100', 'Ethernet104', 'Ethernet108', 'Ethernet112', 'Ethernet116', 'Ethernet120', 'Ethernet124', 'Ethernet36', 'Ethernet40', 'Ethernet44', 'Ethernet48', 'Ethernet52', 'Ethernet56', 'Ethernet60', 'Ethernet64', 'Ethernet68', 'Ethernet72', 'Ethernet76', 'Ethernet80', 'Ethernet84', 'Ethernet88', 'Ethernet92', 'Ethernet96']; outside discovered links |
| topology | {'node': 'SONiCmy-switchdev-190926-1', 'port': 'eth1', 'adapter': 1} <-> {'node': 'SONiCmy-switchdev-190926-2', 'port': 'eth1', 'adapter': 1} | PASS | True | Both endpoints mapped, admin/oper/carrier UP |
| SONiCmy-switchdev-190926-1 | LLDP peer eth1 | PASS | True | Observed chassis/port=('0c:08:41:9b:00:00', 'Ethernet0'); expected=('0c:08:41:9b:00:00', 'Ethernet0'); cached LLDP evidence |
| SONiCmy-switchdev-190926-2 | LLDP peer eth1 | PASS | True | Observed chassis/port=('0c:96:43:22:00:00', 'Ethernet0'); expected=('0c:96:43:22:00:00', 'Ethernet0'); cached LLDP evidence |
| topology | IPv4 duplicate | FAIL | True | {'node': 'SONiCmy-switchdev-190926-1', 'port': 'eth1', 'adapter': 1} / {'node': 'SONiCmy-switchdev-190926-2', 'port': 'eth1', 'adapter': 1}: {'10.0.0.0'} |
| topology | {'node': 'SONiCmy-switchdev-190926-3', 'port': 'eth1', 'adapter': 1} <-> {'node': 'SONiCmy-switchdev-190926-2', 'port': 'eth2', 'adapter': 2} | PASS | True | Both endpoints mapped, admin/oper/carrier UP |
| SONiCmy-switchdev-190926-3 | LLDP peer eth1 | PASS | True | Observed chassis/port=('0c:08:41:9b:00:00', 'Ethernet4'); expected=('0c:08:41:9b:00:00', 'Ethernet4'); cached LLDP evidence |
| SONiCmy-switchdev-190926-2 | LLDP peer eth2 | PASS | True | Observed chassis/port=('0c:8f:b4:9a:00:00', 'Ethernet0'); expected=('0c:8f:b4:9a:00:00', 'Ethernet0'); cached LLDP evidence |
| topology | {'node': 'SONiCmy-switchdev-190926-1', 'port': 'eth2', 'adapter': 2} <-> {'node': 'SONiCmy-switchdev-190926-3', 'port': 'eth2', 'adapter': 2} | PASS | True | Both endpoints mapped, admin/oper/carrier UP |
| SONiCmy-switchdev-190926-1 | LLDP peer eth2 | PASS | True | Observed chassis/port=('0c:8f:b4:9a:00:00', 'Ethernet4'); expected=('0c:8f:b4:9a:00:00', 'Ethernet4'); cached LLDP evidence |
| SONiCmy-switchdev-190926-3 | LLDP peer eth2 | PASS | True | Observed chassis/port=('0c:96:43:22:00:00', 'Ethernet4'); expected=('0c:96:43:22:00:00', 'Ethernet4'); cached LLDP evidence |
| topology | IPv4 duplicate | FAIL | True | {'node': 'SONiCmy-switchdev-190926-1', 'port': 'eth2', 'adapter': 2} / {'node': 'SONiCmy-switchdev-190926-3', 'port': 'eth2', 'adapter': 2}: {'10.0.0.2'} |
| topology | STP VLAN scope | FAIL | True | Common configured VLANs=[]; selected=None; specify --vlan when more than one domain exists |
| SONiCmy-switchdev-190926-1 | Single L2 domain | FAIL | True | Loop-facing bridge masters={None} |
| SONiCmy-switchdev-190926-2 | Single L2 domain | FAIL | True | Loop-facing bridge masters={None} |
| SONiCmy-switchdev-190926-3 | Single L2 domain | FAIL | True | Loop-facing bridge masters={None} |
| SONiCmy-switchdev-190926-1 | tc Ethernet0 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-1 | tc Ethernet0 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-1 | tc Ethernet4 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-1 | tc Ethernet4 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-2 | tc Ethernet0 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-2 | tc Ethernet0 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-2 | tc Ethernet4 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-2 | tc Ethernet4 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-3 | tc Ethernet0 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-3 | tc Ethernet0 egress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-3 | tc Ethernet4 ingress | PASS | True | Kernel filters collected |
| SONiCmy-switchdev-190926-3 | tc Ethernet4 egress | PASS | True | Kernel filters collected |

## STP

Selected VLAN: None

STP TEST: NOT RUN

Critical prerequisites failed: SONiCmy-switchdev-190926-1/Daemon supervisor-proc-exit-listener; SONiCmy-switchdev-190926-1/Host services; SONiCmy-switchdev-190926-1/Bridge membership eth1; SONiCmy-switchdev-190926-1/L2 port addressing eth1; SONiCmy-switchdev-190926-1/Bridge membership eth2; SONiCmy-switchdev-190926-1/L2 port addressing eth2; SONiCmy-switchdev-190926-2/Daemon supervisor-proc-exit-listener; SONiCmy-switchdev-190926-2/Host services; SONiCmy-switchdev-190926-2/Bridge membership eth1; SONiCmy-switchdev-190926-2/L2 port addressing eth1; SONiCmy-switchdev-190926-2/Bridge membership eth2; SONiCmy-switchdev-190926-2/L2 port addressing eth2; SONiCmy-switchdev-190926-3/Daemon supervisor-proc-exit-listener; SONiCmy-switchdev-190926-3/Host services; SONiCmy-switchdev-190926-3/Bridge membership eth1; SONiCmy-switchdev-190926-3/L2 port addressing eth1; SONiCmy-switchdev-190926-3/Bridge membership eth2; SONiCmy-switchdev-190926-3/L2 port addressing eth2; topology/IPv4 duplicate; topology/IPv4 duplicate; topology/STP VLAN scope; SONiCmy-switchdev-190926-1/Single L2 domain; SONiCmy-switchdev-190926-2/Single L2 domain; SONiCmy-switchdev-190926-3/Single L2 domain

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

{"status": "SKIP", "reason": "Not explicitly requested"}

## Evidence and limits

See `evidence.json` for command argv, target, stdout, stderr, return code, timeouts, durations, DB snapshots, kernel state, and convergence attempts. This run does not prove ASIC offload. A topology file plus two-sided carrier confirms configured links, not cable identity; live GNS3 data/LLDP diagnostics provide additional provenance. No configuration is repaired automatically.
