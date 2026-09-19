"""Read-only remote collector. Run on SONiC with Python 3; emits one JSON value.

No shell pipelines, configuration writes, daemon restarts or packet generation.
Only allowlisted networking DB tables are read (never password/SNMP tables).
"""
import glob
import json
import os
from pathlib import Path
import shutil
import subprocess
import time

TIMEOUT = 8
LIMIT = 2000
CONFIG_TABLES = {'PORT', 'PORTCHANNEL', 'PORTCHANNEL_MEMBER', 'VLAN', 'VLAN_MEMBER',
                'INTERFACE', 'VLAN_INTERFACE', 'PORTCHANNEL_INTERFACE', 'STP', 'STP_PORT',
                'STP_VLAN', 'STP_VLAN_PORT', 'STP_MST', 'STP_MST_INST', 'STP_MST_PORT',
                'ACL_TABLE', 'ACL_RULE', 'MIRROR_SESSION', 'POLICER', 'PORT_QOS_MAP',
                'QUEUE', 'SCHEDULER', 'WRED_PROFILE', 'DSCP_TO_TC_MAP', 'TC_TO_QUEUE_MAP'}
STATE_PREFIXES = ('PORT_TABLE', 'INTERFACE_TABLE', 'VLAN_TABLE', 'STP', 'ACL',
                  'MIRROR', 'POLICER', 'QOS', 'NVGRE')
records = []


def run(argv):
    start = time.monotonic()
    r = dict(argv=argv, stdout='', stderr='', returncode=0, timeout=False)
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=TIMEOUT,
                           env=dict(os.environ, LC_ALL='C', TERM='dumb', SYSTEMD_COLORS='0'))
        r.update(stdout=p.stdout, stderr=p.stderr, returncode=p.returncode)
    except subprocess.TimeoutExpired:
        r.update(stderr='Command exceeded %s seconds' % TIMEOUT, returncode=124, timeout=True)
    except OSError as e:
        r.update(stderr=str(e), returncode=127)
    for field in ('stdout', 'stderr'):
        if len(r[field]) > 160000:
            r[field] = r[field][:160000]
            r['truncated'] = True
    r['duration'] = round(time.monotonic()-start, 3)
    records.append(r)
    return r


def parsed(argv, default=None):
    r = run(argv)
    if r['returncode'] != 0:
        return default
    try:
        return json.loads(r['stdout'])
    except ValueError:
        r['parse_error'] = 'Invalid JSON'
        return default


def read(path):
    try:
        return Path(path).read_text()[:64000]
    except OSError:
        return None


def databases():
    out = {}
    try:
        import redis
        path = '/var/run/redis/sonic-db/database_config.json'
        cfg = json.loads(Path(path).read_text())
    except Exception as e:
        return {'error': str(e)}
    for name in ('CONFIG_DB', 'STATE_DB', 'APPL_DB', 'ASIC_DB'):
        start = time.monotonic()
        item = dict(entries={}, keys=[], command='Redis PING/DBSIZE/SCAN/TYPE/HGETALL (allowlisted tables)')
        try:
            db = cfg['DATABASES'][name]
            instance = cfg['INSTANCES'][db['instance']]
            opts = dict(db=db['id'], decode_responses=True, socket_timeout=3,
                        socket_connect_timeout=3)
            if instance.get('unix_socket_path'):
                opts['unix_socket_path'] = instance['unix_socket_path']
            else:
                opts.update(host=instance['hostname'], port=instance['port'])
            conn = redis.Redis(**opts)
            item['ping'] = conn.ping()
            item['size'] = conn.dbsize()
            sep = db.get('separator', '|' if name in ('CONFIG_DB', 'STATE_DB') else ':')
            item['separator'] = sep
            for i, key in enumerate(conn.scan_iter(count=200)):
                if i >= LIMIT or time.monotonic() - start > 8:
                    item['truncated'] = True
                    break
                table = key.split(sep, 1)[0]
                wanted = ((name == 'CONFIG_DB' and table in CONFIG_TABLES) or
                          (name == 'STATE_DB' and table.startswith(STATE_PREFIXES)) or
                          (name == 'APPL_DB' and (table.startswith('STP') or table in ('LLDP_ENTRY_TABLE', 'LLDP_LOC_CHASSIS'))))
                # APP/ASIC key names only: identify forwarding writes without dumping values.
                if name in ('APPL_DB', 'ASIC_DB') or wanted:
                    item['keys'].append(key)
                if wanted:
                    if conn.type(key) != 'hash':
                        item.setdefault('wrong_types', []).append(key)
                    else:
                        item['entries'][key] = conn.hgetall(key)
            conn.close()
        except Exception as e:
            item['error'] = str(e)
        item['duration'] = round(time.monotonic()-start, 3)
        out[name] = item
    return out


def collect():
    out = dict(timestamp=time.time(), hostname=run(['hostname'])['stdout'].strip(),
               kernel=run(['uname', '-r'])['stdout'].strip(),
               version=read('/etc/sonic/sonic_version.yml'),
               tools={x: shutil.which(x) for x in ('ip', 'tc', 'bridge', 'docker', 'supervisorctl',
                                                  'sonic-db-cli', 'show', 'stpctl', 'mstpctl')})
    out['processes'] = run(['ps', '-eo', 'pid=,comm='])
    out['links'] = parsed(['ip', '-j', '-d', 'link', 'show'])
    out['addresses'] = parsed(['ip', '-j', 'addr', 'show'])
    out['bridge_links'] = parsed(['bridge', '-j', '-d', 'link', 'show'])
    out['vlans'] = parsed(['bridge', '-j', 'vlan', 'show'])
    out['fdb'] = parsed(['bridge', '-j', 'fdb', 'show'])
    out['neighbors'] = parsed(['ip', '-j', 'neigh', 'show'])
    out['routes'] = parsed(['ip', '-j', 'route', 'show'])
    out['qdiscs'] = parsed(['tc', '-j', '-s', 'qdisc', 'show'])
    out['db'] = databases()
    out['netdev_sysfs'] = {}
    for p in glob.glob('/sys/class/net/*'):
        name = Path(p).name
        out['netdev_sysfs'][name] = {x: read(p+'/'+x) for x in ('carrier', 'operstate', 'ifindex')}
    out['files'] = {p: read(p) for p in (
        '/usr/share/sonic/hwsku/lanemap.ini', '/usr/share/sonic/hwsku/port_config.ini')}
    out['containers'], out['supervisors'], out['logs'] = [], {}, {}
    if out['tools']['docker']:
        ps = run(['docker', 'ps', '-a', '--format', '{{json .}}'])
        for line in ps['stdout'].splitlines():
            try:
                c = json.loads(line)
            except ValueError:
                continue
            name = c['Names']
            details = parsed(['docker', 'inspect', '--format',
                              '{{json .State}}', name], {})
            restart = run(['docker', 'inspect', '--format', '{{.RestartCount}}', name])
            c.update(state=details, restart_count=restart['stdout'].strip())
            out['containers'].append(c)
            if details.get('Running'):
                out['supervisors'][name] = run(['docker', 'exec', name, 'supervisorctl', 'status'])
            if name in ('swss', 'syncd', 'stp', 'bgp') and details.get('Running'):
                out['logs'][name] = run(['docker', 'exec', name, 'tail', '-n', '60',
                                         '/var/log/supervisor/supervisord.log'])
            if name == 'swss' and details.get('Running'):
                for p in out['files']:
                    if out['files'][p] is None:
                        r = run(['docker', 'exec', name, 'cat', p])
                        if r['returncode'] == 0:
                            out['files'][p] = r['stdout']
                out['watchdog_processes'] = run(['docker', 'exec', name, 'cat',
                                                 '/etc/supervisor/watchdog_processes'])
    else:
        out['supervisors']['local'] = run(['supervisorctl', 'status'])
        out['logs']['local'] = run(['tail', '-n', '60', '/var/log/supervisor/supervisord.log'])
    out['services'] = run(['systemctl', '--failed', '--no-legend', '--plain', '--no-pager'])
    out['service_errors'] = run(['journalctl', '-b', '-u', 'system-health', '-u', 'watchdog-control',
                                 '--no-pager', '-n', '35'])
    out['show_interfaces'] = run(['show', 'interfaces', 'status'])
    out['lldp'] = run(['show', 'lldp', 'table'])
    # Collect topology-facing filter state later, once controller resolves names.
    out['commands'] = records
    return out


if __name__ == '__main__':
    print(json.dumps(collect()))
