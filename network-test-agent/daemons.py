"""Expected switchdev profile, discovered supervisors, and exact process names."""
import re

REQUIRED = ['aclmgrd', 'mirrormgrd', 'policermgrd', 'qosmgrd', 'nvgretunnelmgrd',
            'portsyncd', 'portmgrd', 'vlanmgrd', 'intfmgrd', 'nbrmgrd', 'vrfmgrd']
DISABLED = ['orchagent', 'syncd', 'swssconfig']
OPTIONAL = ['intfsyncd', 'neighsyncd', 'fpmsyncd', 'stpd', 'stpmgrd', 'mstpd']


def process_map(data):
    result = {}
    for line in data.get('processes', {}).get('stdout', '').splitlines():
        fields = line.split()
        if len(fields) == 2 and fields[0].isdigit():
            result.setdefault(fields[1], []).append(int(fields[0]))
    return result


def daemon_rows(data):
    procs = process_map(data)
    supervisors = {}
    for container, r in data.get('supervisors', {}).items():
        for line in r.get('stdout', '').splitlines():
            f = line.split(None, 2)
            if len(f) >= 2 and f[1] in ('RUNNING', 'STOPPED', 'FATAL', 'EXITED', 'STARTING', 'BACKOFF', 'STOPPING', 'UNKNOWN'):
                supervisors.setdefault(f[0].split(':')[-1], []).append((container, f[1], f[2] if len(f)>2 else ''))
    names = sorted(set(REQUIRED+DISABLED+OPTIONAL) | set(supervisors) |
                   {p for p in procs if p.endswith(('mgrd', 'syncd'))})
    rows = []
    logs = '\n'.join(r.get('stdout', '') for r in data.get('logs', {}).values())
    for name in names:
        expected = 'RUNNING' if name in REQUIRED else ('DISABLED' if name in DISABLED else 'DISCOVERED/OPTIONAL')
        status = 'PASS'
        states = supervisors.get(name, [])
        running = bool(procs.get(name)) or any(s[1] == 'RUNNING' for s in states)
        errors = [l for l in logs.splitlines() if name in l and re.search(r'FATAL|BACKOFF|not expected|gave up', l)]
        reason = 'Process/supervisor observed' if running else 'Not running; not required by this switchdev profile'
        if name in DISABLED:
            status = 'FAIL' if running else 'PASS'
            reason = 'Unexpected SAI-path process' if running else 'Expected disabled in switchdev mode'
        elif name in REQUIRED and not running:
            status, reason = 'FAIL', 'Required manager missing or stopped'
        elif any(s[1] in ('FATAL', 'BACKOFF', 'UNKNOWN') for s in states):
            status, reason = 'FAIL', 'Supervisor failure: '+str([s for s in states if s[1] in ('FATAL','BACKOFF','UNKNOWN')])
        elif not running:
            status = 'N/A'
            if name == 'intfsyncd':
                reason = 'No intfsyncd required here; intfmgrd handles kernel interface configuration'
            elif name == 'neighsyncd':
                reason = 'Omitted from current kernel-manager profile; nbrmgrd is required'
        elif errors:
            status, reason = 'WARN', 'Running now; recent exit/failure in retained Supervisor log'
        rows.append(dict(daemon=name, expected=expected, actual='RUNNING' if running else 'NOT RUNNING',
                         pids=procs.get(name, []), supervisor=states, status=status, reason=reason,
                         restart_count='N/A (Supervisor does not expose a cumulative count)',
                         observed_failed_exits=len(errors), recent_errors=errors[-3:]))
    return rows
