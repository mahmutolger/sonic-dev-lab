"""Abort before mutation unless the scoped live baseline matches this review."""
import json, subprocess, sys

def table(name):
    raw = subprocess.check_output(['sonic-cfggen', '-d', '--var-json', name], text=True)
    return json.loads(raw) or {}

for name in ('STP','STP_VLAN','STP_PORT','STP_VLAN_PORT','STP_MST','STP_MST_INST','STP_MST_PORT'):
    if table(name):
        sys.exit(f'STOP: existing {name}; revise plan and rollback first')
for name in ('VLAN','VLAN_MEMBER','VLAN_INTERFACE'):
    if any(k.split('|')[0] == 'Vlan100' for k in table(name)):
        sys.exit(f'STOP: existing VLAN100 in {name}')
interfaces = table('INTERFACE')
for port, address in [('Ethernet0','10.0.0.0/31'),('Ethernet4','10.0.0.2/31')]:
    addresses = {k.split('|',1)[1] for k in interfaces if k.startswith(port+'|')}
    if addresses != {address}:
        sys.exit(f'STOP: {port} configured addresses changed: {addresses}')
    if table('PORT').get(port,{}).get('admin_status') != 'up':
        sys.exit(f'STOP: {port} is not initially admin up')
    link = json.loads(subprocess.check_output(['ip','-j','link','show',port], text=True))[0]
    if link.get('master'):
        sys.exit(f'STOP: {port} already enslaved')
    for key in table('VLAN_MEMBER'):
        if key.endswith('|'+port):
            sys.exit(f'STOP: existing VLAN membership {key}')
    for key in table('PORTCHANNEL_MEMBER'):
        if key.endswith('|'+port):
            sys.exit(f'STOP: existing LAG membership {key}')
print('Scoped baseline matches; review backups before continuing.')
