# Triangle, reachability, and failover acceptance procedure

BLOCKED on the current image. Do not close the triangle just because the processes run.
First satisfy PREREQUISITES.md, prove the tree converges, and verify the deployed
stpd actually removes VLAN100 membership for non-forwarding ports. Capture BPDUs
on both ends and compare stpctl state with kernel membership. Native bridge
`stp_state=0` is expected for PVST; do not enable native Linux STP alongside stpd.

Once that implementation is verified, a supervised maintenance test can close the
redundant SW2 Ethernet4 — SW3 Ethernet0 link:
```sh
# SW2
sudo config interface startup Ethernet4
# SW3; keep its console ready for emergency shutdown
sudo config interface startup Ethernet0
```
Allow up to 60 seconds. Expected stable state with equal configured path costs:

| Node | Ethernet0 | Ethernet4 |
|---|---|---|
| SW1 | designated / forwarding | designated / forwarding |
| SW2 | root / forwarding | designated / forwarding |
| SW3 | alternate / blocking | root / forwarding |

SW1 root priority is 4096, SW2 8192, SW3 12288. Both non-roots must report SW1's
bridge ID. Exactly two links carry VLAN100 end to end. On SW3 Ethernet0 the PVST
implementation should remove VLAN100 from the kernel while blocking. Record
stpctl roles and kernel membership together; APP_DB alone is not adequate.

If all three links forward VLAN100, immediately run on SW3:
```sh
sudo config interface shutdown Ethernet0
```
Record FAIL and do not send test traffic into an unprotected loop.

From SW1 after stable convergence:
```sh
ping -I Vlan100 -c 10 -W 1 192.0.2.12
ping -I Vlan100 -c 10 -W 1 192.0.2.13
```
Repeat pairwise from SW2 (.12) and SW3 (.13). These are switch SVI reachability
tests, not independent end-host bridging tests. External hosts are not present
in this GNS3 topology; host-to-host validation remains NOT RUN.

Failover: continuously ping .13 from SW2 and record timestamps; shut SW1
Ethernet4 (the root-to-SW3 link). Allow up to 60 seconds for classic PVST.
SW3 Ethernet0 should become root/forwarding via SW2. Verify recovery, not just a
successful final ping. Restore SW1 Ethernet4 in a finally/cleanup step even if
the test fails, then verify original topology returns. Repeat 04-evidence.sh
before failure, during failure, and after recovery. Do not run automatic failover
until baseline triangle validation is successful.

Do not claim a full system PASS while the previously reported SWSS listener,
system-health, or watchdog failures remain. Report STP and system health separately.
