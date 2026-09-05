# SONiC-VS ACL Integration Test Lab

This lab is designed for the custom SONiC-VS switchdev `aclmgrd` work.

## Topology

```text
             h1 10.0.0.1
                  |
             Ethernet0
                  |
            +-------------+
            |   SONiC-VS  |
            |  switchdev  |
            +-------------+
             |           |
        Ethernet4     Ethernet8
             |           |
       h2 10.0.0.2   h3 10.0.0.3
```

The ACL table is bound to Ethernet0, Ethernet4 and Ethernet8 so that source/destination and reverse-direction tests can be exercised.

## Important

The topology currently uses `netreplica/docker-sonic-vs:latest` as the SONiC-VS image. If your locally built SONiC-VS image has another name, change `topology.yml` before deployment.

The first SONiC-VS port mapping assumes:

- eth1 -> Ethernet0
- eth2 -> Ethernet4
- eth3 -> Ethernet8

This is the mapping used by the existing SONiC-VS/containerlab work and must be checked with `show interfaces status` after deployment.

## Run

```bash
containerlab deploy -t topology.yml
./setup.sh
./run_acl_tests.sh
```

The test runner stops on the first failed test.

Every test collects:

- actual communication result
- ACL rule/table `show` output
- CONFIG_DB ACL state
- STATE_DB ACL state
- kernel `tc` state/statistics
- interface counters
- ACL counters when exposed by the implementation
- process state for the reconciliation test

## SONiC configuration model

ACL rules are loaded through the SONiC ACL configuration mechanism (`config acl update full`). The JSON uses the SONiC `ACL_TABLE` / `ACL_RULE_TABLE` schema.

SONiC's ACL HLD and test plan explicitly cover simple permit/deny, IP/port/ethertype matching, counters, port ranges and rule priority. This suite follows those areas and adds switchdev-specific CONFIG_DB/STATE_DB/tc/process reconciliation checks.

1. Create ACL
2. Verify CONFIG_DB
3. Verify STATE_DB
4. Verify show command
5. Verify tc
6. Generate traffic
7. Verify expected DROP/FORWARD
8. Verify ACL counters

9. Kill aclmgrd

10. Check process state
11. Check CONFIG_DB
12. Check STATE_DB
13. Check tc
14. Check show command
15. Generate traffic
16. Record actual behavior

17. Change ACL configuration while daemon is down

18. Restart aclmgrd

19. Wait for reconciliation

20. Verify CONFIG_DB
21. Verify STATE_DB
22. Verify show command
23. Verify tc
24. Generate traffic
25. Verify final expected behavior
26. Verify counters
