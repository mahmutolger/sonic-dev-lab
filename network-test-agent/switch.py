"""Switch snapshots and consistently recorded, read-only supplementary probes."""
import base64
import json
from pathlib import Path
import zlib
from transport import Runner


class Switch:
    def __init__(self, node, timeout=20):
        self.node = node
        self.runner = Runner(node, timeout)
        self.data = {}
        self.mappings = {}

    def snapshot(self):
        code = Path(__file__).with_name('probe.py').read_bytes()
        packed = base64.b64encode(zlib.compress(code)).decode()
        r = self.runner.run(['python3', '-c',
            'import base64,zlib;exec(zlib.decompress(base64.b64decode('+repr(packed)+')))'],
            timeout=180, privileged=True)
        if r.returncode:
            self.data = {'error': r.stderr or r.stdout or 'Remote probe failed'}
        else:
            try:
                self.data = json.loads(r.stdout)
                for record in self.data.get('commands', []):
                    record['target'] = self.node['name']
                if not isinstance(self.data, dict) or not self.data.get('hostname'):
                    raise ValueError('Missing snapshot identity')
            except ValueError as e:
                self.data = {'error': 'Invalid/incomplete snapshot: ' + str(e)}
        return self.data

    def json_command(self, argv):
        r = self.runner.run(argv, privileged=True)
        if r.returncode:
            return None
        try:
            return json.loads(r.stdout)
        except ValueError:
            return None

    def tc(self):
        self.data['filters'] = {}
        for dev in sorted({m['linux'] for m in self.mappings.values() if m.get('linux')}):
            self.data['filters'][dev] = {direction: self.json_command(
                ['tc', '-j', '-s', 'filter', 'show', 'dev', dev, direction])
                for direction in ('ingress', 'egress')}

    def close(self):
        self.runner.close()
