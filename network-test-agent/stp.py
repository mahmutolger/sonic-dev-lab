"""Per-VLAN STP evidence, root/role validation and kernel forwarding graphs.

SONiC PVST and MST table adapters use this checkout's stpsync schema. Native
Linux 802.1D uses ip -d bridge attributes. Unknown modes/values fail closed.
"""
import re
import time
from concurrent.futures import ThreadPoolExecutor
from database import table
from daemons import process_map
from interfaces import master_name, vlan_present


def bridge_id(value):
    text = str(value or '').lower().strip()
    if text in ('', 'na', 'n/a', 'none'):
        return None
    text = re.sub(r'[.:-]', '', text)
    return text if re.fullmatch(r'[0-9a-f]{16}', text) and int(text, 16) else None


def normalized_state(value):
    s = str(value or '').lower().replace(' ', '')
    return {'forwarding': 'forwarding', 'forward': 'forwarding', 'fwd': 'forwarding',
            'blocking': 'discarding', 'block': 'discarding', 'discarding': 'discarding',
            'discard': 'discarding', 'disabled': 'disabled', 'disable': 'disabled',
            'learning': 'learning', 'listening': 'listening'}.get(s)


def kernel_state(value):
    # Linux bridge enum differs from SONiC's own STP numeric enum.
    return {0: 'disabled', 1: 'listening', 2: 'learning', 3: 'forwarding', 4: 'discarding'}.get(
        value, normalized_state(value))


def graph(nodes, edges):
    parent = {n: n for n in nodes}
    def find(n):
        while parent[n] != n:
            n = parent[n]
        return n
    cycle = False
    for a, b in edges:
        pa, pb = find(a), find(b)
        if pa == pb:
            cycle = True
        else:
            parent[pa] = pb
    connected = len({find(n) for n in nodes}) == 1
    return dict(cycle=cycle, connected=connected, edges=edges, tree=connected and not cycle)


def mst_instance(data, vlan):
    matches = []
    for key, fields in table(data, 'CONFIG_DB', 'STP_MST_INST').items():
        for group in str(fields.get('vlan_list', '')).split(','):
            if not group:
                continue
            bounds = group.split('-')
            if int(bounds[0]) <= vlan <= int(bounds[-1]):
                matches.append(key.split('|')[-1])
    if len(set(matches)) > 1:
        raise ValueError('VLAN belongs to multiple MST instances')
    return matches[0] if matches else '0'


def observations(sw, vlan):
    d = sw.data
    conf = table(d, 'CONFIG_DB', 'STP').get('GLOBAL', {})
    mode = str(conf.get('mode', '')).lower()
    ports, bridges, errors = {}, [], []
    procs = process_map(d)
    loop_devs = {m['linux'] for m in sw.mappings.values() if m.get('linux')}
    masters = {master_name(x, d.get('links') or []) for x in d.get('links') or [] if x['ifname'] in loop_devs}
    if len(masters) != 1 or None in masters:
        return dict(errors=['Loop ports do not share one bridge'], ports={}, bridge=None, root=None, mode=mode)
    master = next(iter(masters))
    br = next((x for x in d.get('links') or [] if x['ifname'] == master), {})
    info = br.get('linkinfo', {}).get('info_data', {})
    if mode == '' and info.get('stp_state') == 1:
        mode = 'linux-stp'
    if mode in ('pvst', 'mst'):
        if 'stpd' not in procs or 'stpmgrd' not in procs:
            errors.append('SONiC '+mode+' needs running stpd and stpmgrd')
        enabled = table(d, 'CONFIG_DB', 'STP_VLAN').get('Vlan'+str(vlan), {}).get('enabled')
        if mode == 'pvst' and enabled != 'true':
            errors.append('Selected VLAN STP is not explicitly enabled')
        if mode == 'pvst':
            bridge = table(d, 'APPL_DB', 'STP_VLAN_TABLE').get('Vlan'+str(vlan), {})
            prefix = 'Vlan'+str(vlan)+':'
            ports = {k[len(prefix):]: v for k, v in table(d, 'APPL_DB', 'STP_VLAN_PORT_TABLE').items() if k.startswith(prefix)}
        else:
            instance = mst_instance(d, vlan)
            bridge = table(d, 'APPL_DB', 'STP_MST_INST_TABLE').get(instance, {})
            prefix = instance+':'
            ports = {k[len(prefix):]: v for k, v in table(d, 'APPL_DB', 'STP_MST_PORT_TABLE').items() if k.startswith(prefix)}
        bid = bridge_id(bridge.get('bridge_id', bridge.get('bridge_address')))
        root = bridge_id(bridge.get('regional_root_address') if mode == 'mst' and instance != '0' else bridge.get('root_bridge_id', bridge.get('root_address')))
        root_port = bridge.get('root_port')
    elif mode == 'linux-stp':
        if info.get('stp_state') != 1:
            errors.append('Native Linux STP not enabled')
        bridge = info
        bid, root = bridge_id(info.get('bridge_id')), bridge_id(info.get('root_id'))
        root_port = info.get('root_port')
    else:
        return dict(errors=['STP disabled or unsupported mode: '+repr(mode)+
                            '; no role/root inference from process liveness'], ports={}, bridge=None, root=None, mode=mode)
    if not bid or not root:
        errors.append('Missing/malformed bridge or root ID; STP telemetry may be bypassed')
    bydev = {x['ifname']: x for x in d.get('bridge_links') or []}
    rows = []
    for mapping in sw.mappings.values():
        dev, logical = mapping.get('linux'), mapping.get('sonic')
        p = dict(ports.get(logical, {}))
        k = bydev.get(dev, {})
        # ip -d bridge_slave contains extra role data for native STP.
        detail = next((x.get('linkinfo', {}).get('info_slave_data', {})
                       for x in d.get('links') or [] if x['ifname'] == dev), {})
        state = kernel_state(k.get('state', detail.get('state')))
        if mode == 'linux-stp':
            p.update(port_state=state, path_cost=detail.get('cost'), priority=detail.get('priority'))
            desig = bridge_id(detail.get('bridge_id'))
            port_number = detail.get('no')
            try:
                port_number = int(str(port_number), 0)
                is_root_port = port_number == int(root_port)
            except (ValueError, TypeError):
                is_root_port = False
        else:
            desig = bridge_id(p.get('desig_bridge'))
            is_root_port = root_port in (logical, dev)
        observed = normalized_state(p.get('port_state'))
        role = str(p.get('role', '')).lower()
        if not role:
            if bid and root and bid == root:
                role = 'designated'
            elif is_root_port:
                role = 'root'
            elif desig and desig == bid:
                role = 'designated'
            elif observed == 'discarding':
                role = 'alternate'
            else:
                role = 'unknown'
        if observed == 'disabled':
            role = 'disabled'
        role = {'rootport': 'root', 'designatedport': 'designated', 'alternateport': 'alternate',
                'disabledport': 'disabled'}.get(role.replace(' ', ''), role)
        # vlan_filtering=0 cannot enforce STP through per-VLAN membership deletion.
        filtering = info.get('vlan_filtering') == 1
        member = vlan_present(d, dev, vlan)
        flags = next((x.get('flags', []) for x in d.get('links') or [] if x['ifname'] == dev), [])
        enabled = 'UP' in flags and 'LOWER_UP' in flags
        kforward = enabled and state == 'forwarding' and (member or not filtering)
        if observed is None or state is None:
            errors.append(str(logical)+': missing/unknown control-plane or kernel port state')
        if observed in ('learning', 'listening'):
            errors.append(str(logical)+': STP has not converged ('+observed+')')
        if observed == 'forwarding' and not kforward:
            errors.append(str(logical)+': STP forwarding but kernel cannot forward selected VLAN')
        if observed in ('discarding', 'disabled') and kforward:
            errors.append(str(logical)+': STP blocks but kernel still forwards selected VLAN')
        if member and filtering:
            expected = table(d, 'CONFIG_DB', 'VLAN_MEMBER').get('Vlan'+str(vlan)+'|'+str(logical), {})
            entries = next((x.get('vlans', []) for x in d.get('vlans') or [] if x.get('ifname') == dev), [])
            flags_vlan = [f.lower() for x in entries if int(x.get('vlan', -1)) == vlan for f in x.get('flags', [])]
            if expected.get('tagging_mode') == 'untagged' and not ('pvid' in flags_vlan and 'egress untagged' in flags_vlan):
                errors.append(str(logical)+': untagged CONFIG member lacks kernel PVID/egress-untagged')
        if role not in ('root', 'designated', 'alternate', 'backup', 'disabled'):
            errors.append(str(logical)+': unknown STP port role '+role)
        if role in ('root', 'designated') and observed != 'forwarding':
            errors.append(str(logical)+': root/designated port is not forwarding')
        if role in ('alternate', 'backup') and observed != 'discarding':
            errors.append(str(logical)+': alternate/backup port is not discarding')
        rows.append(dict(node=sw.node['name'], source=mapping['source'], sonic=logical, linux=dev,
                         role=role, state=observed, kernel_state=state, vlan_member=member,
                         kernel_forwarding=kforward, path_cost=p.get('path_cost'), priority=p.get('priority'),
                         raw=p))
    return dict(mode=mode, bridge=bid, root=root, master=master, root_port=root_port,
                bridge_data=bridge, ports=rows, errors=errors, config=conf,
                mst_region=table(d, 'CONFIG_DB', 'STP_MST'), mst_mapping=table(d, 'CONFIG_DB', 'STP_MST_INST'))


def evaluate(topology, switches, vlan):
    out = dict(status='FAIL', nodes={}, ports=[], errors=[], root=None, graph={})
    for name, sw in switches.items():
        try:
            obs = observations(sw, vlan)
        except (ValueError, TypeError, KeyError) as e:
            obs = dict(errors=['STP parse error: '+str(e)], ports=[], root=None, bridge=None, mode='unknown')
        out['nodes'][name] = obs
        out['ports'].extend(obs['ports'] if isinstance(obs['ports'], list) else [])
        out['errors'].extend(name+': '+e for e in obs['errors'])
    modes = {x['mode'] for x in out['nodes'].values()}
    if len(modes) != 1:
        out['errors'].append('Mixed STP modes need an explicit interoperability test; refusing a generic pass')
    if modes == {'mst'}:
        # Bridge priorities/timers may differ deliberately; region identity is
        # name, revision, and VLAN-to-instance mapping, not the whole config.
        regions = []
        for x in out['nodes'].values():
            global_cfg = x.get('mst_region', {}).get('GLOBAL', {})
            mapping = {k: v.get('vlan_list') for k,v in x.get('mst_mapping', {}).items()}
            regions.append((global_cfg.get('name'), global_cfg.get('revision'), mapping))
        if any(x != regions[0] for x in regions[1:]):
            out['errors'].append('MST region/mapping mismatch; cross-region MASTER roles are outside this validator')
    roots = {x['root'] for x in out['nodes'].values()}
    ids = [x['bridge'] for x in out['nodes'].values()]
    if len(roots) != 1 or None in roots:
        out['errors'].append('All three switches must agree on a valid root bridge: '+str(roots))
    elif len(set(ids)) != 3 or None in ids:
        out['errors'].append('Bridge IDs missing or duplicated: '+str(ids))
    else:
        root = next(iter(roots))
        elected = [n for n, o in out['nodes'].items() if o['bridge'] == root]
        if len(elected) != 1 or root != min(ids):
            out['errors'].append('Root must be exactly one participating bridge with lowest bridge ID')
        else:
            out['root'] = dict(node=elected[0], bridge_id=root, priority=int(root[:4], 16),
                               mac=':'.join(root[i:i+2] for i in range(4, 16, 2)))
            for n in switches:
                count = sum(p['node'] == n and p['role'] == 'root' for p in out['ports'])
                if count != (0 if n == elected[0] else 1):
                    out['errors'].append(n+': expected '+str(0 if n == elected[0] else 1)+' root ports; saw '+str(count))
    indexed = {(p['node'], p['source']): p for p in out['ports']}
    edges = []
    for a, b in topology['links']:
        pa, pb = indexed.get((a['node'], a['port'])), indexed.get((b['node'], b['port']))
        if pa and pb and pa['kernel_forwarding'] and pb['kernel_forwarding']:
            edges.append([a['node'], b['node']])
            if sorted([pa['role'], pb['role']]) != ['designated', 'root']:
                out['errors'].append('Active link must join designated and root ports: '+str([a, b]))
    out['graph'] = graph(list(switches), edges)
    if len(out['ports']) != 6:
        out['errors'].append('Missing one or more loop-facing port observations')
    if not out['graph']['tree']:
        out['errors'].append('Kernel forwarding graph is not a connected loop-free tree: '+str(out['graph']))
    if not any(p['state'] in ('discarding', 'disabled') for p in out['ports']):
        out['errors'].append('No non-forwarding redundant port observed')
    out['status'] = 'PASS' if not out['errors'] else 'FAIL'
    return out


def converge(topology, switches, vlan, timeout=45, interval=3):
    """Require two equal successful observations; retain unsuccessful attempts."""
    deadline = time.monotonic()+timeout
    attempts, previous = [], None
    while True:
        result = evaluate(topology, switches, vlan)
        attempts.append(result)
        signature = (result.get('root'), [(p['node'], p['source'], p['state'], p['role']) for p in result['ports']])
        if result['status'] == 'PASS' and signature == previous:
            return result, attempts
        previous = signature if result['status'] == 'PASS' else None
        if time.monotonic()+interval >= deadline:
            result['status'] = 'FAIL'
            result['errors'].append('Stable convergence not observed before deadline')
            return result, attempts
        time.sleep(interval)
        with ThreadPoolExecutor(max_workers=3) as pool:
            list(pool.map(lambda sw: sw.snapshot(), switches.values()))
        # A probe has its own bounded timeout; stop after it if the deadline elapsed.
        if time.monotonic() >= deadline:
            result = evaluate(topology, switches, vlan)
            result['status'] = 'FAIL'
            result['errors'].append('Convergence deadline elapsed during evidence collection')
            attempts.append(result)
            return result, attempts
