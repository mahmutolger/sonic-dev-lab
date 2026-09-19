"""Persistent JSON evidence plus readable Markdown and terminal summary."""
import json
from pathlib import Path


def cell(x):
    if isinstance(x, (dict, list)):
        x = json.dumps(x, ensure_ascii=False)
    return str(x if x is not None else 'N/A').replace('|', '\\|').replace('\n', '<br>')


def table(headers, rows):
    return '\n'.join(['| '+' | '.join(headers)+' |', '| '+' | '.join(['---']*len(headers))+' |']+
                     ['| '+' | '.join(cell(x) for x in row)+' |' for row in rows])+'\n'


def render(data):
    text = ['# SONiC Three-Switch Network Test', '', 'Timestamp: '+data['timestamp'], '',
            '**PRE-TEST RESULT: '+data['pretest']+'**', '', '**OVERALL RESULT: '+data['overall']+'**', '',
            '## Topology', '', 'Source: '+data.get('topology', {}).get('source', 'unavailable'), '',
            table(['Endpoint A', 'Endpoint B', 'Result', 'Reason'],
                  [(l['a'], l['b'], l['status'], l['reason']) for l in data.get('link_rows', [])]),
            '## Readiness summary', '']
    checks = data.get('checks', [])
    names = [n['name'] for n in data.get('topology', {}).get('nodes', [])]
    text.append(table(['Switch', 'Health', 'Critical blockers'], [
        (n, 'FAIL' if any(c['critical'] and c['status']!='PASS' and c['node']==n for c in checks) else 'PASS',
         sum(c['critical'] and c['status']!='PASS' and c['node']==n for c in checks)) for n in names]))
    text += ['## Switch identities', '']
    text.append(table(['Switch', 'Connection', 'Hostname', 'Kernel', 'Version'], [
        (n['name'], {k:v for k,v in n.items() if k in ('transport','container','host','port')},
         data.get('snapshots', {}).get(n['name'], {}).get('hostname'),
         data.get('snapshots', {}).get(n['name'], {}).get('kernel'),
         data.get('snapshots', {}).get(n['name'], {}).get('version')) for n in data.get('topology', {}).get('nodes', [])]))
    for n, rows in data.get('daemons', {}).items():
        text += ['## '+n+' daemon health', '', table(
            ['Daemon', 'Expected', 'Actual', 'PID', 'Supervisor', 'Result', 'Reason / recent errors'],
            [(r['daemon'], r['expected'], r['actual'], r['pids'], r['supervisor'], r['status'],
              r['reason']+'; '+str(r['recent_errors'])) for r in rows]),
            'Daemon restart counts: unavailable through Supervisor; retained exit lines are observations, not cumulative counts. '
            'Container restart counts are in raw snapshots.', '']
    text += ['## Interfaces', '', table(
        ['Switch', 'Topology port', 'SONiC', 'Linux', 'Admin/oper/carrier', 'MTU/MAC', 'Master/VLANs', 'IPs', 'Peer'],
        [(r['node'],r['source'],r['sonic'],r['linux'], '/'.join([r['admin'],r['oper'],r['carrier']]),
          [r['mtu'],r['mac']], [r['master'],r['vlans']],r['addresses'],r['peer']) for r in data.get('interfaces', [])]),
        '## Checks and explanations', '', table(['Switch', 'Check', 'Result', 'Critical', 'Reason'],
            [(c['node'], c['check'], c['status'], c['critical'], c['reason']) for c in checks]),
        '## STP', '', 'Selected VLAN: '+str(data.get('vlan')), '',
        'STP TEST: '+data.get('stp', {}).get('status', 'NOT RUN'), '',
        str(data.get('stp', {}).get('reason', '')), '']
    stp = data.get('stp', {})
    text += ['Root bridge: '+cell(stp.get('root')), '',
             'Forwarding graph: '+cell(stp.get('graph')), '',
             table(['Switch','SONiC port','Role','STP state','Kernel state','VLAN member','Path cost','Priority'],
                   [(p['node'],p['sonic'],p['role'],p['state'],p['kernel_state'],p['vlan_member'],p['path_cost'],p['priority'])
                    for p in stp.get('ports', [])]),
             'STP errors: '+cell(stp.get('errors', [])), '',
             'STP configuration and bridge data: '+cell(stp.get('nodes', {})), '',
             '## Connectivity', '', cell(data.get('connectivity', {})), '',
             '## FDB observations', '', cell(data.get('fdb', {})), '',
             '## Optional failover', '', cell(data.get('failover', {})), '',
             '## Evidence and limits', '',
             'See `evidence.json` for command argv, target, stdout, stderr, return code, timeouts, durations, '
             'DB snapshots, kernel state, and convergence attempts. This run does not prove ASIC offload. '
             'A topology file plus two-sided carrier confirms configured links, not cable identity; '
             'live GNS3 data/LLDP diagnostics provide additional provenance. No configuration is repaired automatically.', '']
    return '\n'.join(text)


def write(directory, data):
    path = Path(directory)
    path.mkdir(parents=True, exist_ok=True)
    (path/'evidence.json').write_text(json.dumps(data, indent=2, ensure_ascii=False)+'\n')
    (path/'report.md').write_text(render(data))


def summary(data):
    print('\nSONiC THREE-SWITCH NETWORK TEST')
    print('PRE-TEST RESULT:', data['pretest'])
    for c in data.get('checks', []):
        if c['status'] in ('FAIL','WARN'):
            print(f"{c['status']:4} {c['node']} / {c['check']}: {c['reason']}")
    print('STP TEST:', data.get('stp', {}).get('status', 'NOT RUN'))
    if data.get('stp', {}).get('reason'):
        print('Reason:', data['stp']['reason'])
    for error in data.get('stp', {}).get('errors', []):
        print('FAIL:', error)
    print('Root:', data.get('stp', {}).get('root'))
    print('Connectivity:', data.get('connectivity', {}).get('status'), data.get('connectivity', {}).get('reason'))
    print('OVERALL RESULT:', data['overall'])
