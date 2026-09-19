"""Explicit opt-in disruption with restoration attempted even on interruption."""
import json
from pathlib import Path
from stp import converge
from connectivity import run_probes


def run(topology, switches, vlan, baseline, report_dir, timeout, interval):
    rows = {(p['node'], p['source']): p for p in baseline['ports']}
    chosen = next((link for link in topology['links'] if all(
        rows[(e['node'], e['port'])]['kernel_forwarding'] for e in link)), None)
    if not chosen:
        return dict(status='FAIL', reason='No baseline forwarding link to disable')
    ep = chosen[0]
    sw = switches[ep['node']]
    dev = rows[(ep['node'], ep['port'])]['linux']
    restore = ['ip', 'link', 'set', 'dev', dev, 'up']
    recovery = dict(node=sw.node, restore_argv=restore,
                    reason='Run on this switch if controller is killed before finally; restore original admin UP')
    Path(report_dir, 'failover-recovery.json').write_text(json.dumps(recovery, indent=2)+'\n')
    out = dict(status='FAIL', link=chosen, recovery=recovery)
    try:
        down = sw.runner.run(['ip', 'link', 'set', 'dev', dev, 'down'], privileged=True)
        out['disable'] = down.dict()
        if down.returncode:
            out['reason'] = 'Link disable failed; restoration still attempted'
        else:
            state = sw.json_command(['ip', '-j', 'link', 'show', 'dev', dev])
            if not state or 'UP' in state[0].get('flags', []):
                out['reason'] = 'Link was not observed admin down; no failover claim'
            else:
                for s in switches.values():
                    s.snapshot()
                result, attempts = converge(topology, switches, vlan, timeout, interval)
                out.update(stp=result, observations=attempts)
                if result['status'] == 'PASS':
                    out['connectivity'] = run_probes(topology, switches, vlan)
                    before = {tuple(sorted(e)) for e in baseline['graph']['edges']}
                    after = {tuple(sorted(e)) for e in result['graph']['edges']}
                    changed = before != after
                    out['status'] = 'PASS' if changed and out['connectivity']['status']=='PASS' else 'FAIL'
                    out['reason'] = 'Redundant path activated and connectivity checked' if out['status']=='PASS' else 'No new path or connectivity failed/unavailable'
    finally:
        restored = sw.runner.run(restore, privileged=True)
        out['restore'] = restored.dict()
        if restored.returncode:
            out.update(status='FAIL', reason='RESTORATION FAILED: use failover-recovery.json immediately')
        else:
            for s in switches.values():
                s.snapshot()
            result, attempts = converge(topology, switches, vlan, timeout, interval)
            out['restored_stp'], out['restored_observations'] = result, attempts
            state = sw.json_command(['ip', '-j', 'link', 'show', 'dev', dev])
            if result['status'] != 'PASS' or not state or 'UP' not in state[0].get('flags', []):
                out.update(status='FAIL', reason='Link restoration or final STP health not verified')
            else:
                out['restored_connectivity'] = run_probes(topology, switches, vlan)
                if out['restored_connectivity']['status'] != 'PASS':
                    out.update(status='FAIL', reason='Post-restoration connectivity failed/unavailable')
        Path(report_dir, 'failover-result.json').write_text(json.dumps(out, indent=2)+'\n')
    return out
