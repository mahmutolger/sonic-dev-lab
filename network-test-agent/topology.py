"""Topology parsing: GNS3 live API + project, Containerlab YAML, manual JSON."""
import json
from pathlib import Path
from urllib.request import urlopen
from urllib.parse import urlparse


def load_file(path):
    path = Path(path)
    if path.suffix in ('.json', '.gns3'):
        return json.loads(path.read_text())
    try:
        import yaml
    except ImportError as e:
        raise ValueError('YAML requires PyYAML; supply JSON instead or install it explicitly') from e
    return yaml.safe_load(path.read_text())


def validate(t):
    names = [n['name'] for n in t['nodes']]
    if len(names) != 3 or len(set(names)) != 3:
        raise ValueError('Exactly three distinct SONiC switches are required; select with --switches')
    seen, pairs = set(), set()
    for link in t['links']:
        if len(link) != 2:
            raise ValueError('Every inter-switch link needs two endpoints')
        a, b = link
        if a['node'] not in names or b['node'] not in names or a['node'] == b['node']:
            raise ValueError('Invalid inter-switch endpoint')
        for ep in link:
            key = (ep['node'], ep['port'])
            if key in seen:
                raise ValueError('Port used by multiple links: ' + str(key))
            seen.add(key)
        pair = tuple(sorted([a['node'], b['node']]))
        if pair in pairs:
            raise ValueError('Parallel links are outside the three-link triangle scope')
        pairs.add(pair)
    if len(pairs) != 3:
        raise ValueError('Expected three distinct inter-switch links forming a triangle')
    return t


def discover(path, switches=None, api=None):
    d = load_file(path)
    source = str(Path(path).resolve())
    if 'project_id' in d and 'topology' in d:
        nodes, links = d['topology']['nodes'], d['topology']['links']
        live = False
        if api:
            parsed = urlparse(api)
            if parsed.scheme not in ('http', 'https') or parsed.username or parsed.password:
                raise ValueError('GNS3 API URL must be http(s) without embedded credentials')
            base = api.rstrip('/') + '/v2/projects/' + d['project_id']
            with urlopen(base + '/nodes', timeout=10) as response:
                nodes = json.load(response)
            with urlopen(base + '/links', timeout=10) as response:
                links = json.load(response)
            live = True
        chosen = [n for n in nodes if n['name'] in switches] if switches else [
            n for n in nodes if n.get('node_type') == 'qemu' and
            'sonic' in (n['name'] + n.get('properties', {}).get('hda_disk_image', '')).lower()]
        ids = {n['node_id']: n['name'] for n in chosen}
        result = {'source': source, 'kind': 'gns3', 'live_topology': live, 'nodes': [], 'links': [], 'endpoints': []}
        for n in chosen:
            host = n.get('console_host') or '127.0.0.1'
            if host in ('0.0.0.0', '::'):
                host = urlparse(api).hostname if api else '127.0.0.1'
            result['nodes'].append(dict(name=n['name'], transport='console', host=host,
                                       port=n['console'], node_id=n['node_id'],
                                       running=n.get('status', 'unknown'), sudo=True))
        for link in links:
            ends = link['nodes']
            if all(e['node_id'] in ids for e in ends):
                if link.get('suspend') or link.get('filters'):
                    raise ValueError('Inter-switch link is suspended or filtered; inspect GNS3: ' + link['link_id'])
                if any(e.get('port_number', 0) != 0 for e in ends):
                    raise ValueError('Non-QEMU adapter port requires explicit manual mapping')
                result['links'].append([dict(node=ids[e['node_id']], port='eth'+str(e['adapter_number']),
                                             adapter=e['adapter_number']) for e in ends])
    elif 'topology' in d:
        ns = d['topology']['nodes']
        chosen = switches or [k for k, v in ns.items() if v.get('kind') == 'sonic-vs' or
                              'sonic' in v.get('image', '').lower()]
        missing = set(chosen) - set(ns)
        if missing:
            raise ValueError('Unknown switch names: ' + str(missing))
        result = dict(source=source, kind='containerlab', live_topology=False,
                      nodes=[], links=[], endpoints=[], hosts=[])
        for name in chosen:
            props = ns[name]
            result['nodes'].append(dict(name=name, transport='docker',
                container=props.get('longname', 'clab-'+d['name']+'-'+name), sudo=False))
        for name, props in ns.items():
            if name not in chosen and props.get('kind') == 'linux':
                result['hosts'].append(dict(name=name, transport='docker', sudo=False,
                    container=props.get('longname', 'clab-'+d['name']+'-'+name)))
        for link in d['topology']['links']:
            ends = link.get('endpoints')
            if not isinstance(ends, list) or not all(isinstance(x, str) and ':' in x for x in ends):
                raise ValueError('Unsupported Containerlab link schema; use resolved/manual JSON')
            eps = [dict(zip(('node', 'port'), ep.rsplit(':', 1))) for ep in ends]
            if all(e['node'] in chosen for e in eps):
                result['links'].append(eps)
            else:
                result['endpoints'].append(eps)
    else:
        result = d
        result.update(source=source, kind='manual', live_topology=False)
        result.setdefault('endpoints', [])
    if switches and set(switches) != {n['name'] for n in result['nodes']}:
        raise ValueError('Not all requested switches were discovered')
    return validate(result)
