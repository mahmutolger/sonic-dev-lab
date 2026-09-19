"""Small ICMP probes only after a stable, loop-free STP graph is verified."""
import ipaddress
from transport import Runner
from interfaces import resolve, vlan_present, master_name
from database import table


def movement(before, after, loop_devs):
    def entries(rows):
        out = {}
        for row in rows or []:
            mac = row.get('mac', '').lower()
            if row.get('dev') not in loop_devs or not mac or int(mac[:2], 16) & 1:
                continue
            if row.get('state') in ('permanent', 'static') or 'self' in row.get('flags', []):
                continue
            out.setdefault((mac, row.get('vlan')), set()).add(row['dev'])
        return out
    old, new = entries(before), entries(after)
    return [dict(mac=k[0], vlan=k[1], before=sorted(old[k]), after=sorted(new[k]))
            for k in old.keys() & new.keys() if old[k] != new[k]]


def run_probes(topology, switches, vlan):
    """Auto use Containerlab hosts in a common IPv4 subnet on the selected VLAN.

    For manual/GNS3 inventories, 'hosts' + 'endpoints' declare access attachment.
    No arbitrary ping target is accepted as proof of the tested L2 domain.
    """
    candidates, commands, notes = [], [], []
    hosts = {h['name']: h for h in topology.get('hosts', [])}
    selected = set(switches)
    for link in topology.get('endpoints', []):
        if len(link) != 2:
            continue
        a, b = link
        if a['node'] not in selected:
            a, b = b, a
        if a['node'] not in selected or b['node'] in selected or b['node'] not in hosts:
            continue
        sw = switches[a['node']]
        try:
            m = resolve(sw.data, a)
        except (ValueError, TypeError):
            continue
        if not m.get('linux'):
            notes.append('Unresolved host access mapping: '+str(a)); continue
        memberships = table(sw.data, 'CONFIG_DB', 'VLAN_MEMBER')
        if 'Vlan'+str(vlan)+'|'+m['sonic'] not in memberships or not vlan_present(sw.data, m['linux'], vlan):
            notes.append('Endpoint is not in tested VLAN: '+str(a)); continue
        row = next((x for x in sw.data.get('links') or [] if x['ifname']==m['linux']), {})
        loop_masters = {master_name(x, sw.data['links']) for x in sw.data['links']
                        if x['ifname'] in {v['linux'] for v in sw.mappings.values()}}
        if master_name(row, sw.data['links']) not in loop_masters or 'LOWER_UP' not in row.get('flags', []):
            notes.append('Endpoint access port not on tested live bridge: '+str(a)); continue
        runner = Runner(hosts[b['node']])
        r = runner.run(['ip', '-j', 'addr', 'show', 'dev', b['port']])
        commands.extend(runner.records)
        try:
            import json
            addrs = json.loads(r.stdout) if r.returncode == 0 else []
            addresses = [ipaddress.ip_interface(str(x['local'])+'/'+str(x['prefixlen']))
                         for dev in addrs for x in dev.get('addr_info', [])
                         if x.get('family') == 'inet' and x.get('scope') == 'global']
        except (ValueError, KeyError):
            addresses = []
        for addr in addresses:
            candidates.append(dict(node=b['node'], port=b['port'], switch=a['node'], addr=addr))
        runner.close()
    tests = []
    for i, a in enumerate(candidates):
        for b in candidates[i+1:]:
            if a['switch'] == b['switch'] or a['node'] == b['node']:
                continue
            if a['addr'].network != b['addr'].network:
                continue
            if a['addr'].ip == b['addr'].ip:
                tests.append(dict(status='FAIL', reason='Duplicate endpoint IPv4 address', a=a['node'], b=b['node'])); continue
            for src, dst in ((a,b), (b,a)):
                runner = Runner(hosts[src['node']])
                r = runner.run(['ping', '-n', '-c', '3', '-W', '2', '-I', src['port'], str(dst['addr'].ip)], timeout=12)
                tests.append(dict(status='PASS' if r.returncode == 0 else 'FAIL', source=src['node'],
                                  target=dst['node'], address=str(dst['addr'].ip), reason=r.stdout or r.stderr))
                runner.run(['ip', '-j', 'neigh', 'show', 'dev', src['port']])
                commands.extend(runner.records)
                runner.close()
    return dict(status=('FAIL' if any(x['status']=='FAIL' for x in tests) else 'PASS') if tests else 'SKIP',
                reason='Bidirectional host probes in selected VLAN' if tests else
                'No usable host pair on different switches in the tested VLAN/subnet; link-local switch ping is not host-forwarding proof',
                probes=tests, commands=commands, notes=notes)
