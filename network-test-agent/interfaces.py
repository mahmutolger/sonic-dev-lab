"""Evidence-based name resolution and interface/VLAN comparison."""
import re
from database import table


def lane_key(text):
    return tuple(sorted(int(x.strip()) for x in text.split(',')))


def resolve(data, endpoint, override=None):
    links = {x['ifname']: x for x in data.get('links') or []}
    ports = table(data, 'CONFIG_DB', 'PORT')
    source = endpoint['port']
    if override:
        logical, linux = override.get('sonic'), override.get('linux')
        reason = 'Explicit operator mapping; checked against CONFIG_DB and netdevices'
    else:
        lane_ports = {}
        for name, fields in ports.items():
            if 'lanes' in fields:
                lane_ports.setdefault(lane_key(fields['lanes']), []).append(name)
        lanemap = data.get('files', {}).get('/usr/share/sonic/hwsku/lanemap.ini') or ''
        candidates = []
        for raw in lanemap.splitlines():
            raw = raw.split('#')[0].strip()
            if not raw or ':' not in raw:
                continue
            src, lanes = raw.split(':', 1)
            if src.strip() == source:
                candidates.extend(lane_ports.get(lane_key(lanes), []))
        if source in ports:
            candidates.append(source)
        candidates = sorted(set(candidates))
        if len(candidates) != 1:
            return dict(source=source, sonic=None, linux=None,
                        reason='Mapping unresolved/ambiguous: need lanemap lanes or explicit --mapping')
        logical = candidates[0]
        existing = [x for x in {source, logical} if x in links]
        if len(existing) != 1:
            return dict(source=source, sonic=logical, linux=None,
                        reason='Source/target missing or both exist; refusing ambiguous rename assumption')
        linux = existing[0]
        reason = 'CONFIG_DB PORT lanes matched live lanemap; existing netdevice verified'
    if logical not in ports or linux not in links:
        return dict(source=source, sonic=logical, linux=None, reason='Mapping references absent PORT/netdevice')
    return dict(source=source, sonic=logical, linux=linux, reason=reason)


def master_name(link, links):
    master = link.get('master')
    return next((x['ifname'] for x in links if x.get('ifindex') == master), master)


def vlan_entries(data, dev):
    return next((x.get('vlans', []) for x in data.get('vlans') or [] if x.get('ifname') == dev), [])


def vlan_present(data, dev, vid):
    return any(int(x.get('vlan', -1)) <= vid <= int(x.get('vlanEnd', x.get('vlan', -1)))
               for x in vlan_entries(data, dev))


def configured_vlans(data, logical):
    return {int(k.split('|')[0][4:]) for k in table(data, 'CONFIG_DB', 'VLAN_MEMBER')
            if re.fullmatch(r'Vlan\d+\|'+re.escape(logical or ''), k)}


def interface_rows(switch, endpoints, overrides):
    data, rows = switch.data, []
    links = data.get('links') or []
    for ep, peer in endpoints:
        try:
            m = resolve(data, ep, overrides.get(switch.node['name']+':'+ep['port']))
        except (ValueError, TypeError) as e:
            m = dict(source=ep['port'], sonic=None, linux=None, reason='Mapping parse failed: '+str(e))
        switch.mappings[ep['port']] = m
        lnk = next((x for x in links if x['ifname'] == m['linux']), {})
        addr = next((x.get('addr_info', []) for x in data.get('addresses') or []
                     if x['ifname'] == m['linux']), [])
        cfg = table(data, 'CONFIG_DB', 'PORT').get(m['sonic'], {})
        state = table(data, 'STATE_DB', 'PORT_TABLE').get(m['sonic'], {})
        sysfs = data.get('netdev_sysfs', {}).get(m['linux'], {})
        carrier = (sysfs.get('carrier') or '').strip()
        if carrier not in ('0', '1'):
            carrier = '1' if 'LOWER_UP' in lnk.get('flags', []) else 'unknown'
        rows.append(dict(**m, node=switch.node['name'], peer=peer['node']+':'+peer['port'],
                         admin='up' if 'UP' in lnk.get('flags', []) else 'down',
                         oper=lnk.get('operstate', 'unknown').lower(), carrier=carrier,
                         mtu=lnk.get('mtu'), mac=lnk.get('address'),
                         master=master_name(lnk, links), config=cfg, state=state, addresses=addr,
                         vlans=vlan_entries(data, m['linux'])))
    return rows
