"""Strict readiness gate. Unknown critical evidence is never a PASS."""
import ipaddress
from database import table, app_classification
from interfaces import interface_rows, configured_vlans
from daemons import daemon_rows


class Health:
    def __init__(self):
        self.checks, self.interfaces, self.daemons, self.link_rows = [], [], {}, []
        self.vlan = None

    def add(self, node, check, status, reason, critical=True):
        self.checks.append(dict(node=node, check=check, status=status, reason=reason, critical=critical))

    @property
    def passed(self):
        return not any(c['critical'] and c['status'] != 'PASS' for c in self.checks)

    def evaluate(self, topology, switches, overrides=None, vlan=None):
        overrides = overrides or {}
        if not topology.get('live_topology'):
            self.add('topology', 'Topology provenance', 'WARN',
                     'Using saved/operator topology; confirm current cabling. Two-sided carrier alone does not prove peer identity', False)
        for sw in switches.values():
            n, d = sw.node['name'], sw.data
            if d.get('error'):
                self.add(n, 'Connection', 'FAIL', d['error']); continue
            self.add(n, 'Connection', 'PASS', 'Read-only SONiC probe returned hostname '+d['hostname'])
            state = sw.node.get('running', 'unknown')
            self.add(n, 'Node running', 'FAIL' if state not in ('started', 'running', 'unknown') else 'PASS',
                     'GNS3 live state='+state if state != 'unknown' else 'Confirmed reachable execution')
            self.add(n, 'SONiC identity', 'PASS' if d.get('version') else 'FAIL',
                     d.get('version') or 'Missing /etc/sonic/sonic_version.yml')
            for tool in ('ip', 'bridge', 'tc'):
                self.add(n, 'Tool '+tool, 'PASS' if d['tools'].get(tool) else 'FAIL',
                         d['tools'].get(tool) or 'Required command unavailable')
            for db in ('CONFIG_DB', 'STATE_DB', 'APPL_DB'):
                entry = d.get('db', {}).get(db, {})
                ok = entry.get('ping') and not entry.get('error') and not entry.get('truncated') and not entry.get('wrong_types')
                self.add(n, db, 'PASS' if ok else 'FAIL',
                         'reachable; size='+str(entry.get('size')) if ok else str(entry or d.get('db')))
            classes = app_classification(d.get('db', {}).get('APPL_DB', {}).get('keys', []))
            self.add(n, 'APPL_DB use', 'WARN' if classes['forwarding'] or classes['other'] else 'PASS',
                     str(classes)+'; LLDP/STP telemetry is not automatically a bypass failure', False)
            asic = d.get('db', {}).get('ASIC_DB', {})
            self.add(n, 'ASIC_DB', 'WARN' if asic.get('size', 0) else 'N/A',
                     'Size='+str(asic.get('size'))+'; static entries alone cannot prove active syncd', False)
            self.daemons[n] = daemon_rows(d)
            for row in self.daemons[n]:
                # Optional absent is N/A. A configured failed Supervisor program is critical.
                critical = row['expected'] in ('RUNNING', 'DISABLED') or row['status'] == 'FAIL'
                self.add(n, 'Daemon '+row['daemon'], row['status'], row['reason'], critical)
            if not d.get('supervisors') or not any(r.get('stdout') for r in d['supervisors'].values()):
                self.add(n, 'Supervisor evidence', 'FAIL', 'No usable Supervisor status')
            for c in d.get('containers', []):
                if c['Names'] in ('swss', 'database', 'syncd'):
                    self.add(n, 'Container '+c['Names'], 'PASS' if c.get('state', {}).get('Running') else 'FAIL',
                             'state='+str(c.get('state'))+'; restarts='+str(c.get('restart_count')))
            svc = d.get('services', {})
            if svc.get('returncode') == 0:
                self.add(n, 'Host services', 'FAIL' if svc.get('stdout', '').strip() else 'PASS',
                         svc.get('stdout', '').strip() or 'No failed systemd units')
            else:
                self.add(n, 'Host services', 'WARN', 'systemd unavailable: '+svc.get('stderr', ''), False)
            for key in ('show_interfaces', 'lldp'):
                result = d.get(key, {})
                self.add(n, 'Diagnostic '+key, 'PASS' if result.get('returncode') == 0 else 'WARN',
                         'Command output retained' if result.get('returncode') == 0 else
                         result.get('stderr', 'Diagnostic unavailable') or result.get('stdout', 'Diagnostic unavailable'), False)
            for key in ('links', 'addresses', 'bridge_links', 'vlans', 'fdb', 'qdiscs'):
                self.add(n, 'Kernel '+key, 'PASS' if d.get(key) is not None else 'FAIL',
                         'Structured kernel evidence collected' if d.get(key) is not None else 'Command failed or invalid JSON')
            eps = [(ep, link[1-i]) for link in topology['links'] for i, ep in enumerate(link) if ep['node'] == n]
            rows = interface_rows(sw, eps, overrides)
            self.interfaces.extend(rows)
            for row in rows:
                label = row['source']
                self.add(n, 'Mapping '+label, 'PASS' if row['linux'] else 'WARN', row['reason'])
                if not row['linux']:
                    continue
                cfg, state = row['config'], row['state']
                up = row['admin'] == 'up' and row['oper'] == 'up' and row['carrier'] == '1'
                self.add(n, 'Link '+label, 'PASS' if up else 'FAIL',
                         'admin={admin} oper={oper} carrier={carrier}'.format(**row))
                ok = cfg.get('admin_status') == row['admin'] and str(cfg.get('mtu')) == str(row['mtu'])
                self.add(n, 'CONFIG/kernel '+label, 'PASS' if ok else 'FAIL',
                         'CONFIG admin/MTU='+str((cfg.get('admin_status'), cfg.get('mtu')))+
                         '; kernel='+str((row['admin'], row['mtu'])))
                ok = state.get('state') == 'ok' and state.get('netdev_oper_status') == row['oper']
                self.add(n, 'PORT_TABLE '+label, 'PASS' if ok else 'FAIL', str(state) if state else 'Runtime port state missing')
                if state.get('admin_status') and state['admin_status'] != row['admin']:
                    self.add(n, 'STATE admin '+label, 'FAIL', 'STATE_DB admin differs from kernel')
                self.add(n, 'Bridge membership '+label, 'PASS' if row['master'] else 'FAIL',
                         'Master='+str(row['master'])+'; triangle needs an existing L2 domain')
                routed = [a for a in row['addresses'] if a.get('scope') == 'global']
                self.add(n, 'L2 port addressing '+label, 'FAIL' if routed else 'PASS',
                         'Routed addresses on intended L2 port: '+str(routed) if routed else 'No global L3 address on loop-facing port')
                # Verify every configured INTERFACE address on this link reached Linux.
                expected = {key.split('|', 1)[1] for key in table(d, 'CONFIG_DB', 'INTERFACE')
                            if key.startswith(row['sonic']+'|')}
                actual = {str(a.get('local'))+'/'+str(a.get('prefixlen')) for a in row['addresses']}
                self.add(n, 'IP intent '+label, 'PASS' if expected <= actual else 'FAIL',
                         'Missing kernel addresses: '+str(sorted(expected-actual)))
            # CONFIG often lists more ports than a VS exposes: report, do not invent readiness.
            linked = {r['sonic'] for r in rows}
            existing = {x['ifname'] for x in d.get('links') or []}
            for port in set(table(d, 'CONFIG_DB', 'PORT')) - linked:
                present = port in existing
                if present and port not in table(d, 'STATE_DB', 'PORT_TABLE'):
                    self.add(n, 'PORT_TABLE '+port, 'FAIL', 'Present configured netdevice lacks runtime state')
            absent = set(table(d, 'CONFIG_DB', 'PORT')) - existing - linked
            if absent:
                self.add(n, 'Unpopulated configured ports', 'WARN', str(sorted(absent))+'; outside discovered links', False)
        # Each endpoint and pair must be independently usable; no one-sided link pass.
        by_ep = {(r['node'], r['source']): r for r in self.interfaces}
        for a, b in topology['links']:
            ra, rb = by_ep.get((a['node'], a['port']), {}), by_ep.get((b['node'], b['port']), {})
            ok = all(r.get('linux') and r.get('admin') == 'up' and r.get('oper') == 'up' and r.get('carrier') == '1' for r in (ra, rb))
            reason = 'Both endpoints mapped, admin/oper/carrier UP' if ok else 'One or both endpoints missing/down/unresolved'
            self.link_rows.append(dict(a=a, b=b, status='PASS' if ok else 'FAIL', reason=reason))
            self.add('topology', str(a)+' <-> '+str(b), 'PASS' if ok else 'FAIL', reason)
            for here, peer, row, peer_row in ((a,b,ra,rb),(b,a,rb,ra)):
                here_data = switches[here['node']].data
                peer_data = switches[peer['node']].data
                neighbor = table(here_data, 'APPL_DB', 'LLDP_ENTRY_TABLE').get(row.get('sonic'), {})
                chassis = peer_data.get('db', {}).get('APPL_DB', {}).get('entries', {}).get('LLDP_LOC_CHASSIS', {})
                actual_chassis, expected_chassis = neighbor.get('lldp_rem_chassis_id'), chassis.get('lldp_loc_chassis_id')
                remote_port = neighbor.get('lldp_rem_port_id')
                if actual_chassis and expected_chassis and remote_port:
                    agrees = actual_chassis.lower() == expected_chassis.lower() and remote_port in (
                        peer_row.get('sonic'), peer_row.get('linux'), peer_row.get('config', {}).get('alias'))
                    self.add(here['node'], 'LLDP peer '+here['port'], 'PASS' if agrees else 'FAIL',
                             'Observed chassis/port='+str((actual_chassis,remote_port))+
                             '; expected='+str((expected_chassis,peer_row.get('sonic')))+'; cached LLDP evidence')
                else:
                    self.add(here['node'], 'LLDP peer '+here['port'], 'WARN',
                             'Chassis/port evidence missing; carrier does not independently establish peer identity', False)
            if ra.get('mtu') != rb.get('mtu'):
                self.add('topology', 'Link MTU', 'FAIL', str((ra.get('mtu'), rb.get('mtu'))))
            addresses = [{a.get('local') for a in r.get('addresses', []) if a.get('family') == 'inet'} for r in (ra, rb)]
            if addresses[0] & addresses[1]:
                self.add('topology', 'IPv4 duplicate', 'FAIL', str(a)+' / '+str(b)+': '+str(addresses[0]&addresses[1]))
        common = None
        for row in self.interfaces:
            vids = configured_vlans(switches[row['node']].data, row['sonic'])
            common = vids if common is None else common & vids
        if len(self.interfaces) != 6:
            common = set()
        self.vlan = vlan if vlan is not None else (next(iter(common)) if common and len(common)==1 else None)
        self.add('topology', 'STP VLAN scope', 'PASS' if self.vlan in (common or set()) else 'FAIL',
                 'Common configured VLANs='+str(sorted(common or []))+'; selected='+str(self.vlan)+
                 '; specify --vlan when more than one domain exists')
        if self.vlan is not None:
            for a,b in topology['links']:
                modes=[]
                for ep in (a,b):
                    row=by_ep.get((ep['node'],ep['port']), {})
                    key='Vlan'+str(self.vlan)+'|'+str(row.get('sonic'))
                    modes.append(table(switches[ep['node']].data,'CONFIG_DB','VLAN_MEMBER').get(key,{}).get('tagging_mode'))
                self.add('topology','Link VLAN tagging '+str(a),
                         'PASS' if modes[0] == modes[1] and modes[0] in ('tagged','untagged') else 'FAIL',
                         'Endpoint tagging modes='+str(modes))
        for sw in switches.values():
            rows = [r for r in self.interfaces if r['node'] == sw.node['name']]
            masters = {r['master'] for r in rows}
            for master in masters - {None}:
                bridge = next((x for x in sw.data.get('links') or [] if x.get('ifname') == master), {})
                self.add(sw.node['name'], 'Bridge kind '+str(master),
                         'PASS' if bridge.get('linkinfo', {}).get('info_kind') == 'bridge' else 'FAIL',
                         'Loop-facing master must be a Linux bridge')
            self.add(sw.node['name'], 'Single L2 domain', 'PASS' if len(rows)==2 and len(masters)==1 and None not in masters else 'FAIL',
                     'Loop-facing bridge masters='+str(masters))
        return self
