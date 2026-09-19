"""Bounded argv execution over Docker, SSH or an already logged-in GNS3 console."""
import base64
import json
import re
import shlex
import socket
import subprocess
import time
import uuid
from dataclasses import asdict, dataclass


@dataclass
class Command:
    target: str
    argv: list
    stdout: str = ''
    stderr: str = ''
    returncode: int = 0
    timeout: bool = False
    duration: float = 0.0

    def dict(self):
        return asdict(self)


def local(argv, timeout=20, target='controller'):
    start = time.monotonic()
    try:
        p = subprocess.run(argv, capture_output=True, text=True, timeout=timeout)
        return Command(target, argv, p.stdout, p.stderr, p.returncode,
                       False, time.monotonic() - start)
    except subprocess.TimeoutExpired as e:
        def decode(v):
            return v.decode(errors='replace') if isinstance(v, bytes) else (v or '')
        return Command(target, argv, decode(e.stdout), decode(e.stderr), 124,
                       True, time.monotonic() - start)
    except OSError as e:
        return Command(target, argv, '', str(e), 127, False, time.monotonic() - start)


class Console:
    """No credential guessing, login automation, persistent files or shell eval.

    A temporary shell variable transports argv JSON in sub-1KiB lines. Remote
    Python executes argv without a shell and frames separate stdout/stderr/rc.
    Telnet is only appropriate for a trusted, local GNS3 console network.
    """
    def __init__(self, host, port, timeout):
        self.sock = socket.create_connection((host, int(port)), timeout=min(timeout, 10))
        self.sock.settimeout(0.5)
        self.pending = b''
        self.alive = True

    def receive(self):
        try:
            incoming = self.sock.recv(65536)
        except socket.timeout:
            return b''
        if not incoming:
            self.alive = False
            raise ConnectionError('Console disconnected')
        data = self.pending + incoming
        out, i = bytearray(), 0
        while i < len(data):
            if data[i] != 255:
                out.append(data[i]); i += 1
                continue
            if i + 1 >= len(data):
                break
            op = data[i + 1]
            if op == 255:
                out.append(255); i += 2
            elif op in (251, 252, 253, 254):
                if i + 2 >= len(data):
                    break
                if op in (251, 253):
                    self.sock.sendall(bytes((255, 254 if op == 251 else 252, data[i+2])))
                i += 3
            elif op == 250:
                end = data.find(b'\xff\xf0', i+2)
                if end < 0:
                    break
                i = end + 2
            else:
                i += 2
        self.pending = data[i:]
        return bytes(out)

    def until(self, marker, timeout):
        end = time.monotonic() + timeout
        buf = bytearray()
        while time.monotonic() < end:
            buf.extend(self.receive())
            if marker in buf:
                return bytes(buf)
            if len(buf) > 8_000_000:
                raise RuntimeError('Console output exceeded 8 MB; evidence incomplete')
        raise TimeoutError('Console deadline expired; log in via GNS3 and rerun')

    def line(self, command):
        self.sock.sendall(command.encode() + b'\r')

    def run(self, argv, timeout):
        # GNS3 replays buffered console history on connect. Drain that history
        # before evaluating the CURRENT prompt (an old login prompt is not state).
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            if not self.receive():
                break
        self.line('')
        prompt = b''
        deadline = time.monotonic() + 5
        while time.monotonic() < deadline:
            chunk = self.receive()
            prompt = (prompt + chunk)[-8192:]
            if chunk:
                continue
            clean = re.sub(rb'\x1b\[[0-9;?]*[A-Za-z]', b'', prompt)
            if re.search(rb'[$#] *$', clean):
                break
            if re.search(rb'(login:|Password:) *$', clean):
                raise RuntimeError('Console is logged out; log in through GNS3 before running the agent')
        else:
            raise RuntimeError('No idle shell prompt; console may be busy. Do not type during a run')
        token = uuid.uuid4().hex
        marker = ('NTA_' + token).encode()
        # A real shell must expand the split marker; an echoed command cannot match.
        self.line("printf '\\n%s%s\\n' NTA_ " + token)
        self.until(marker, min(timeout, 8))
        payload = base64.b64encode(json.dumps(argv).encode()).decode()
        var = 'nta_' + token
        self.line(var + "=''")
        for i in range(0, len(payload), 900):
            self.line(var + '="$' + var + '"' + shlex.quote(payload[i:i+900]))
        code = """import base64,json,subprocess,sys,time
start=time.monotonic()
a=json.loads(base64.b64decode(sys.argv[1]))
try:
 p=subprocess.run(a,capture_output=True,text=True,timeout=TIME_LIMIT)
 d=dict(stdout=p.stdout,stderr=p.stderr,returncode=p.returncode,timeout=False)
except subprocess.TimeoutExpired as e:
 d=dict(stdout=(e.stdout or b'').decode(errors='replace') if isinstance(e.stdout,bytes) else (e.stdout or ''),stderr='Remote command timed out',returncode=124,timeout=True)
except OSError as e:
 d=dict(stdout='',stderr=str(e),returncode=127,timeout=False)
d['duration']=time.monotonic()-start
print('NTA_RESULT_'+sys.argv[2]+':'+base64.b64encode(json.dumps(d).encode()).decode())
""".replace('TIME_LIMIT', str(timeout))
        self.line('python3 -c ' + shlex.quote('import base64;exec(base64.b64decode('+repr(base64.b64encode(code.encode()).decode())+'))') + ' "$' + var + '" ' + token + '; unset ' + var)
        prefix = ('NTA_RESULT_' + token + ':').encode()
        raw = self.until(prefix, timeout + 3)
        end = time.monotonic() + min(timeout, 60)
        while not re.search(re.escape(prefix) + rb'([A-Za-z0-9+/=]+)\r?\n', raw):
            if time.monotonic() > end:
                raise TimeoutError('Incomplete framed console result')
            raw += self.receive()
        match = re.search(re.escape(prefix) + rb'([A-Za-z0-9+/=]+)\r?\n', raw)
        return json.loads(base64.b64decode(match[1]))

    def close(self):
        self.sock.close()


class Runner:
    def __init__(self, node, timeout=20):
        self.node, self.timeout, self.console = node, timeout, None
        self.records = []

    def run(self, argv, timeout=None, privileged=False):
        timeout = timeout or self.timeout
        n = self.node
        command = list(argv)
        if privileged and n.get('sudo', n['transport'] != 'docker'):
            command = ['sudo', '-n'] + command
        start = time.monotonic()
        try:
            if n['transport'] == 'docker':
                r = local(['docker', 'exec', n['container']] + command, timeout, n['name'])
            elif n['transport'] == 'ssh':
                host = n['host']
                if host.startswith('-') or n.get('user', '').startswith('-'):
                    raise ValueError('Invalid SSH destination')
                dest = (n.get('user') + '@' if n.get('user') else '') + host
                r = local(['ssh', '-o', 'BatchMode=yes', '-o', 'StrictHostKeyChecking=yes',
                           '-o', 'ConnectTimeout=8', '-p', str(n.get('port', 22)),
                           dest, shlex.join(command)], timeout, n['name'])
            elif n['transport'] == 'console':
                if self.console is None:
                    self.console = Console(n.get('host', '127.0.0.1'), n['port'], timeout)
                result = self.console.run(command, timeout)
                r = Command(n['name'], command, **result)
            else:
                raise ValueError('Unsupported transport: ' + n['transport'])
        except (OSError, ValueError, RuntimeError, TimeoutError) as e:
            r = Command(n['name'], command, '', str(e), 124 if isinstance(e, TimeoutError) else 1,
                        isinstance(e, TimeoutError), time.monotonic() - start)
            if self.console:
                self.console.close(); self.console = None
        self.records.append(r.dict())
        return r

    def close(self):
        if self.console:
            self.console.close()
