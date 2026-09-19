#!/usr/bin/env python3
"""Three-switch switchdev readiness gate followed by safe STP validation."""
import argparse
from concurrent.futures import ThreadPoolExecutor, as_completed
from datetime import datetime, timezone
import json
from pathlib import Path
import sys
import signal
import time

from topology import discover, load_file
from switch import Switch
from health import Health
from stp import converge
from connectivity import run_probes, movement
from report import write, summary, table as markdown_table


def arguments():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--topology', required=True, help='GNS3 project, Containerlab YAML/state, or manual JSON')
    p.add_argument('--gns3-api', help='Live GNS3 API base URL, e.g. http://127.0.0.1:3080')
    p.add_argument('--switches', nargs=3, help='Exact three topology node names')
    p.add_argument('--mapping', help='JSON mapping node:topology-port -> {sonic,linux}; verified against runtime')
    p.add_argument('--vlan', type=int, help='Existing common L2 VLAN; auto-select only if exactly one')
    p.add_argument('--report-dir', help='New unique directory for persistent evidence')
    p.add_argument('--health-only', action='store_true', help='Explicitly stop after pre-test report')
    p.add_argument('--stp-failover', action='store_true', help='Opt-in link disruption, ONLY after baseline STP and host connectivity pass')
    p.add_argument('--convergence-timeout', type=int, default=60)
    p.add_argument('--interval', type=float, default=3)
    args = p.parse_args()
    if args.vlan is not None and not 1 <= args.vlan <= 4094:
        p.error('--vlan must be 1..4094')
    if not 5 <= args.convergence_timeout <= 300 or not 1 <= args.interval <= 30:
        p.error('convergence timeout must be 5..300 seconds; interval 1..30 seconds')
    if args.health_only and args.stp_failover:
        p.error('--health-only and --stp-failover conflict')
    return args


def main():
    args = arguments()
    def interrupted(signum, frame):
        raise KeyboardInterrupt
    signal.signal(signal.SIGTERM, interrupted)
    now = datetime.now(timezone.utc)
    directory = Path(args.report_dir) if args.report_dir else Path(__file__).resolve().parent.parent/'reports'/('network-test-'+now.strftime('%Y%m%dT%H%M%S.%fZ'))
    # Never overwrite previous reports or a failover recovery record.
    directory.mkdir(parents=True, exist_ok=False)
    data = dict(timestamp=now.isoformat(), pretest='FAIL', overall='FAIL', checks=[],
                stp=dict(status='NOT RUN', reason='Pre-test checks not completed'),
                connectivity=dict(status='SKIP', reason='STP safety gate not passed'),
                failover=dict(status='SKIP', reason='Not explicitly requested'), fdb={})
    switches = {}
    try:
        topology = discover(args.topology, args.switches, args.gns3_api)
        data['topology'] = topology
        overrides = load_file(args.mapping) if args.mapping else {}
        switches = {n['name']: Switch(n) for n in topology['nodes']}
        print('Discovered triangle:', ', '.join(switches), flush=True)
        with ThreadPoolExecutor(max_workers=3) as pool:
            tasks = {pool.submit(s.snapshot): name for name, s in switches.items()}
            for f in as_completed(tasks):
                name = tasks[f]
                try:
                    f.result()
                except Exception as e:
                    switches[name].data = {'error': str(e)}
                print(name+': health evidence collected', flush=True)
        # Preserve original evidence separately from later convergence snapshots.
        data['snapshots'] = {n:s.data for n,s in switches.items()}
        health = Health().evaluate(topology, switches, overrides, args.vlan)
        for sw in switches.values():
            if not sw.data.get('error'):
                sw.tc()
                for dev, hooks in sw.data.get('filters', {}).items():
                    for direction, result in hooks.items():
                        health.add(sw.node['name'], 'tc '+dev+' '+direction,
                                   'PASS' if result is not None else 'FAIL',
                                   'Kernel filters collected' if result is not None else 'Cannot inspect kernel filter hook')
        data.update(checks=health.checks, interfaces=health.interfaces, daemons=health.daemons,
                    link_rows=health.link_rows, vlan=health.vlan,
                    pretest='PASS' if health.passed else 'FAIL')
        # Persist health decision BEFORE invoking any STP validation or traffic.
        write(directory, data)
        print(markdown_table(['Switch','Check','Status','Reason'],
              [(c['node'], c['check'], c['status'], c['reason']) for c in health.checks]), flush=True)
        for name, rows in health.daemons.items():
            print(name+' daemon health', flush=True)
            print(markdown_table(['Daemon','Expected','Actual','PID','Supervisor','Result'],
                  [(r['daemon'],r['expected'],r['actual'],r['pids'],r['supervisor'],r['status']) for r in rows]), flush=True)
        print(markdown_table(['Switch','SONiC','Linux','Admin','Oper','Carrier','Peer'],
              [(r['node'],r['sonic'],r['linux'],r['admin'],r['oper'],r['carrier'],r['peer']) for r in health.interfaces]), flush=True)
        print('PRE-TEST RESULT:', data['pretest'], flush=True)
        if not health.passed:
            blockers = [c['node']+'/'+c['check'] for c in health.checks if c['critical'] and c['status']!='PASS']
            data['stp'] = dict(status='NOT RUN', reason='Critical prerequisites failed: '+'; '.join(blockers))
            if args.stp_failover:
                data['failover']['reason'] = 'Requested but blocked by health gate'
        elif args.health_only:
            data['overall'] = 'PASS (HEALTH ONLY)'
            data['stp'] = dict(status='NOT RUN', reason='Explicit --health-only')
        else:
            print('Health passed; collecting stable STP root/role/kernel evidence.', flush=True)
            result, attempts = converge(topology, switches, health.vlan, args.convergence_timeout, args.interval)
            data['stp'], data['stp_observations'] = result, attempts
            if result['status'] == 'PASS':
                data['connectivity'] = run_probes(topology, switches, health.vlan)
                fdb_samples = {n:[s.data.get('fdb')] for n,s in switches.items()}
                movements = {n:[] for n in switches}
                for _ in range(2):
                    time.sleep(args.interval)
                    for n, sw in switches.items():
                        current = sw.json_command(['bridge', '-j', 'fdb', 'show'])
                        if current is None:
                            movements[n].append({'error': 'FDB collection failed'})
                        else:
                            movements[n].extend(movement(fdb_samples[n][-1], current,
                                                        {m['linux'] for m in sw.mappings.values()}))
                        fdb_samples[n].append(current)
                repeats = any(sum(x.get('mac') == y.get('mac') and x.get('vlan') == y.get('vlan')
                                  for x in changes) >= 2 for changes in movements.values() for y in changes if y.get('mac'))
                data['fdb'] = dict(status='FAIL' if repeats else ('WARN' if any(movements.values()) else 'PASS'),
                                   movements=movements, samples=fdb_samples,
                                   reason='Three snapshots; repeated MAC movement fails; brief absence of movement is not long-term proof')
                data['overall'] = ('FAIL' if data['connectivity']['status']=='FAIL' or repeats else
                                   'INCOMPLETE' if data['connectivity']['status']!='PASS' else 'PASS')
                if args.stp_failover:
                    if data['overall']=='PASS' and data['fdb']['status']=='PASS':
                        from failover import run
                        data['failover'] = run(topology, switches, health.vlan, result, directory,
                                               args.convergence_timeout, args.interval)
                        if data['failover']['status']!='PASS':
                            data['overall']='FAIL'
                    else:
                        data['failover'] = dict(status='SKIP', reason='Baseline host connectivity/FDB stability did not pass')
            elif args.stp_failover:
                data['failover'] = dict(status='SKIP', reason='STP safety gate failed')
    except KeyboardInterrupt:
        data['overall'] = 'FAIL'
        data['checks'].append(dict(node='controller', check='Interrupted', status='FAIL', critical=True,
                                   reason='User interrupted; see failover recovery record if disruption was active'))
    except Exception as e:
        data['overall'] = 'FAIL'
        data['checks'].append(dict(node='controller', check='Execution', status='FAIL', critical=True, reason=str(e)))
    finally:
        data['commands'] = {n:s.runner.records for n,s in switches.items()}
        for sw in switches.values():
            sw.close()
        write(directory, data)
        summary(data)
        print('Report:', directory/'report.md')
    return 0 if data['overall'].startswith('PASS') else 3 if data['overall']=='INCOMPLETE' else 1


if __name__ == '__main__':
    sys.exit(main())
