# Bring up only the loop-free tree

Run only after stpd is receiving the reviewed PVST configuration on all three nodes.
Confirm each node's identity by its GNS3 console (all hostnames are sonic).

SW1 (console 5000):
```sh
sudo config interface startup Ethernet0
sudo config interface startup Ethernet4
```
SW2 (console 5002):
```sh
sudo config interface startup Ethernet0
```
SW3 (console 5004):
```sh
sudo config interface startup Ethernet4
```
SW2 Ethernet4 and SW3 Ethernet0 stay DOWN. Wait at least 50 seconds, then collect
04-evidence.sh on each switch. SW1 should be root with priority 4096; SW2/SW3
should reach it directly, with cost 20000. Do not proceed unless daemon output
and actual kernel VLAN membership agree. Process presence alone is insufficient.
