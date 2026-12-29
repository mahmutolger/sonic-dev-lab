#!/usr/bin/env python3
"""
SONiC network tester agent — Phase 1: baseline health check.

Runs ON the SONiC instance (needs root for `docker`/`redis-cli`/`supervisorctl`).
Read-only: it inspects daemon state, interface state, Redis DBs and logs, but
never changes SONiC configuration as a side effect.

This build is the *switchdev* variant, so by design:
  - APP_DB writes are disabled (APP_DB stays empty)
  - syncd and orchagent are compiled as no-ops and are NOT expected to run
The custom kernel managers below ARE expected to run.

Exit codes:
  0 = HEALTHY
  1 = DEGRADED (warnings / non-critical problems)
  2 = UNHEALTHY (a critical check failed)
  3 = could not run at all (e.g. not root, or no check could execute)

Everything is configurable via CLI flags or a JSON config file, so the same
agent can be pointed at the Phase 2 test topology without code changes.
"""

from __future__ import annotations

import argparse
import datetime as _dt
import json
import os
import re
import subprocess
import sys

# --------------------------------------------------------------------------- #
# Status vocabulary
# --------------------------------------------------------------------------- #
PASS = "PASS"    # check succeeded, state is as expected
FAIL = "FAIL"    # check ran and the state is wrong
WARN = "WARN"    # check ran, state is acceptable but suspicious / needs a look
SKIP = "SKIP"    # check could not run (missing tool, no data); not silent


class Check:
    __slots__ = ("group", "name", "status", "detail")

    def __init__(self, group: str, name: str, status: str, detail: str):
        self.group = group
        self.name = name
        self.status = status
        self.detail = detail


# --------------------------------------------------------------------------- #
# Default configuration (all overridable)
# --------------------------------------------------------------------------- #
DEFAULT_CONFIG = {
    # Kernel managers this switchdev build should be running.
    "expected_daemons": [
        "aclmgrd",
        "mirrormgrd",
        "policermgrd",
        "nvgretunnelmgrd",
        "qosmgrd",
    ],
    # Services that must NOT be running in this (switchdev) build.
    "disabled_services": ["syncd", "orchagent"],
    # Empty means "discover expected interfaces from CONFIG_DB PORT table".
    "expected_interfaces": [],
    # Redis DB name -> redis db index (single-db layout). Used as a fallback
    # when sonic-db-cli is not present.
    "db_indices": {
        "APPL_DB": 0,
        "ASIC_DB": 1,
        "COUNTERS_DB": 2,
        "CONFIG_DB": 4,
        "STATE_DB": 6,
    },
    # DBs that must answer PING for the system to be considered healthy.
    "required_dbs": ["CONFIG_DB", "STATE_DB"],
    # DBs expected to be present-but-idle in switchdev mode (checked as empty).
    "expected_empty_dbs": ["APPL_DB"],
    # How recent a process (re)start (seconds) is flagged as a possible
    # restart-loop before we've seen it stable.
    "recent_restart_secs": 120,
    # Container names (single-ASIC VS layout).
    "swss_container": "swss",
    "syncd_container": "syncd",
    # Log files to scan for errors since boot.
    "log_files": ["/var/log/syslog"],
}


# --------------------------------------------------------------------------- #
# Small shell helper
# --------------------------------------------------------------------------- #
def sh(cmd: str, timeout: int = 20):
    """Run a shell command. Returns (rc, stdout, stderr); rc is None on error."""
    try:
        p = subprocess.run(
            cmd, shell=True, capture_output=True, text=True, timeout=timeout
        )
        return p.returncode, (p.stdout or "").strip(), (p.stderr or "").strip()
    except FileNotFoundError:
        return None, "", "command not found"
    except subprocess.TimeoutExpired:
        return None, "", "timed out"
    except Exception as e:  # noqa: BLE001
        return None, "", str(e)


def cmd_available(cmd: str) -> bool:
    return sh(f"command -v {cmd} >/dev/null 2>&1")[0] == 0


def is_root() -> bool:
    return os.geteuid() == 0


# --------------------------------------------------------------------------- #
# Runtime discovery
# --------------------------------------------------------------------------- #
class Runtime:
    """Describes how daemons are supervised on this image."""

    def __init__(self):
        self.docker = cmd_available("docker")
        self.supervisorctl = cmd_available("supervisorctl")
        self.systemctl = cmd_available("systemctl")
        self.redis_cli = cmd_available("redis-cli")
        self.sonic_db_cli = cmd_available("sonic-db-cli")

        self.containers: list[str] = []
        if self.docker:
            rc, out, _ = sh("docker ps --format '{{.Names}}'")
            if rc == 0:
                self.containers = [c for c in out.splitlines() if c]

    def has_container(self, name: str) -> bool:
        return name in self.containers


# --------------------------------------------------------------------------- #
# Check: daemons
# --------------------------------------------------------------------------- #
def _supervisor_status(runtime: Runtime, container: str | None, name: str):
    """Return (state, pid, uptime_str) from supervisord, or (None, None, None)."""
    if container:
        cmd = f"docker exec {container} supervisorctl status {name}"
    else:
        cmd = f"supervisorctl status {name}"
    rc, out, err = sh(cmd)
    if rc != 0 or not out:
        return None, None, None
    # e.g. "aclmgrd   RUNNING   pid 123, uptime 0:12:34"
    # or   "aclmgrd   STOPPED   Not started"
    m = re.match(
        r"\S+\s+(\S+)(?:\s+pid\s+(\d+),\s+uptime\s+(\S+))?", out
    )
    if not m:
        return None, None, None
    return m.group(1), m.group(2), m.group(3)


def _process_uptime_secs(runtime: Runtime, container: str | None, name: str):
    """Estimate how long the process has been running (None if unknown)."""
    if container:
        rc, out, _ = sh(f"docker exec {container} pgrep -x {name}")
    else:
        rc, out, _ = sh(f"pgrep -x {name}")
    if rc != 0 or not out:
        return None
    pid = out.splitlines()[0].strip()
    if container:
        rc, out, _ = sh(f"docker exec {container} ps -o etime= -p {pid}")
    else:
        rc, out, _ = sh(f"ps -o etime= -p {pid}")
    if rc != 0 or not out:
        return None
    return _parse_etime(out.strip())


def _parse_etime(s: str):
    """Parse ps etime like 'HH:MM:SS', 'MM:SS', 'DD-HH:MM:SS' into seconds."""
    if "-" in s:
        days, rest = s.split("-", 1)
        parts = [int(x) for x in rest.split(":")]
        return int(days) * 86400 + parts[0] * 3600 + parts[1] * 60 + parts[2]
    parts = [int(x) for x in s.split(":")]
    if len(parts) == 3:
        return parts[0] * 3600 + parts[1] * 60 + parts[2]
    if len(parts) == 2:
        return parts[0] * 60 + parts[1]
    return parts[0]


def check_daemon(runtime: Runtime, name: str, cfg: dict) -> Check:
    """Verify an expected daemon is running and not restart-looping."""
    detail_parts = []

    if runtime.has_container(cfg["swss_container"]):
        container = cfg["swss_container"]
        state, pid, uptime = _supervisor_status(runtime, container, name)
        where = f"swss container ({container})"
        if state is None:
            # supervisorctl didn't know it; fall back to a process check
            rc, out, _ = sh(f"docker exec {container} pgrep -x {name}")
            running = rc == 0 and bool(out)
        else:
            running = state == "RUNNING"
            detail_parts.append(f"supervisord={state}")
    elif runtime.supervisorctl:
        container = None
        state, pid, uptime = _supervisor_status(runtime, None, name)
        where = "native supervisord"
        if state is None:
            rc, out, _ = sh(f"pgrep -x {name}")
            running = rc == 0 and bool(out)
        else:
            running = state == "RUNNING"
            detail_parts.append(f"supervisord={state}")
    else:
        container = None
        rc, out, _ = sh(f"pgrep -x {name}")
        running = rc == 0 and bool(out)
        where = "native process"
        state = None

    if not running:
        detail_parts.insert(0, f"NOT running ({where})")
        return Check("daemon", name, FAIL, "; ".join(detail_parts))

    # Running — now check uptime to detect a restart loop.
    if uptime is not None:
        detail_parts.append(f"uptime={uptime}")
    secs = _process_uptime_secs(runtime, container, name)
    if secs is not None:
        detail_parts.append(f"etime={secs}s")
        if secs < cfg["recent_restart_secs"]:
            return Check(
                "daemon", name, WARN,
                f"running ({where}) but restarted <{cfg['recent_restart_secs']}s "
                f"ago ({secs}s) — possible restart loop; " + "; ".join(detail_parts),
            )
    return Check("daemon", name, PASS, f"running ({where}); " + "; ".join(detail_parts))


def check_disabled(runtime: Runtime, name: str, cfg: dict) -> Check:
    """Verify a service expected to be disabled is indeed NOT running."""
    # syncd lives in its own container; orchagent lives in the swss container.
    container = None
    if name == "syncd" and runtime.has_container(cfg["syncd_container"]):
        container = cfg["syncd_container"]
    elif name == "orchagent" and runtime.has_container(cfg["swss_container"]):
        container = cfg["swss_container"]

    state = None
    if container:
        state, _, _ = _supervisor_status(runtime, container, name)
        rc, out, _ = sh(f"docker exec {container} pgrep -x {name}")
        running = rc == 0 and bool(out)
        where = f"{container} container"
    else:
        if runtime.supervisorctl:
            state, _, _ = _supervisor_status(runtime, None, name)
        rc, out, _ = sh(f"pgrep -x {name}")
        running = rc == 0 and bool(out)
        where = "host"

    if running:
        return Check(
            "disabled-service", name, FAIL,
            f"UNEXPECTEDLY running ({where}) — this build should have it disabled",
        )
    detail = f"not running ({where})"
    if state:
        detail += f"; supervisord={state}"
    return Check("disabled-service", name, PASS, detail)


# --------------------------------------------------------------------------- #
# Check: interfaces
# --------------------------------------------------------------------------- #
def _config_db_ports(runtime: Runtime):
    """Return the list of port names from CONFIG_DB PORT table."""
    if runtime.sonic_db_cli:
        rc, out, _ = sh("sonic-db-cli CONFIG_DB KEYS 'PORT|*'")
        if rc == 0 and out:
            return sorted({l.split("|", 1)[1] for l in out.splitlines() if "|" in l})
    # fallback to redis-cli against CONFIG_DB (single-db index 4)
    rc, out, _ = sh("redis-cli -n 4 --raw KEYS 'PORT|*'")
    if rc == 0 and out:
        return sorted({l.split("|", 1)[1] for l in out.splitlines() if "|" in l})
    return []


def _kernel_links(runtime: Runtime):
    """Return {ifname: (operstate, adminstate)} from `ip -j link`."""
    rc, out, _ = sh("ip -j link show")
    if rc != 0:
        return {}
    try:
        data = json.loads(out)
    except json.JSONDecodeError:
        return {}
    result = {}
    for link in data:
        ifname = link.get("ifname")
        if ifname:
            result[ifname] = (link.get("operstate"), link.get("flags"))
    return result


def check_interfaces(runtime: Runtime, cfg: dict) -> list[Check]:
    expected = list(cfg["expected_interfaces"])
    if not expected:
        expected = _config_db_ports(runtime)

    links = _kernel_links(runtime)
    if not links:
        return [Check("interface", "*", SKIP, "could not read `ip link` (not root?)")]

    if not expected:
        return [Check("interface", "*", SKIP, "no expected interfaces configured "
                                              "and CONFIG_DB PORT table is empty")]

    checks = []
    for name in expected:
        if name not in links:
            checks.append(Check("interface", name, FAIL, "missing from kernel"))
            continue
        oper, flags = links[name]
        # flags: 'UP' is present in the comma list when admin-up
        admin_up = "UP" in str(flags).split(",")
        oper_state = oper.upper()
        if admin_up and oper_state == "UP":
            status = PASS
        elif admin_up and oper_state != "UP":
            status = FAIL
        else:
            status = WARN
        checks.append(Check(
            "interface", name, status,
            f"oper={oper_state}, admin={'UP' if admin_up else 'DOWN'}",
        ))
    return checks


# --------------------------------------------------------------------------- #
# Check: Redis DB reachability
# --------------------------------------------------------------------------- #
def _db_ping(runtime: Runtime, db_name: str, index: int):
    if runtime.sonic_db_cli:
        rc, out, _ = sh(f"sonic-db-cli {db_name} PING")
        if rc == 0:
            return True, out
    rc, out, _ = sh(f"redis-cli -n {index} PING")
    return (rc == 0), out


def _db_size(runtime: Runtime, db_name: str, index: int):
    if runtime.sonic_db_cli:
        rc, out, _ = sh(f"sonic-db-cli {db_name} DBSIZE")
        if rc == 0:
            return out
    rc, out, _ = sh(f"redis-cli -n {index} DBSIZE")
    return out if rc == 0 else None


def check_dbs(runtime: Runtime, cfg: dict) -> list[Check]:
    if not (runtime.redis_cli or runtime.sonic_db_cli):
        return [Check("database", "*", SKIP, "neither redis-cli nor sonic-db-cli available")]

    checks = []
    indices = cfg["db_indices"]
    for db_name, index in indices.items():
        ok, out = _db_ping(runtime, db_name, index)
        if db_name in cfg["required_dbs"]:
            checks.append(Check(
                "database", db_name,
                PASS if ok else FAIL,
                f"{'PONG' if ok else 'no response'} (db {index})",
            ))
        elif db_name in cfg["expected_empty_dbs"]:
            size = _db_size(runtime, db_name, index)
            if not ok:
                checks.append(Check("database", db_name, WARN, f"not reachable (db {index})"))
            elif size == "0":
                checks.append(Check("database", db_name, PASS, "reachable and empty "
                                  "(expected: APP_DB disabled in switchdev)"))
            else:
                checks.append(Check("database", db_name, WARN,
                                    f"reachable but has {size} keys "
                                    "(expected empty — something may be writing APP_DB)"))
        else:
            checks.append(Check(
                "database", db_name,
                PASS if ok else WARN,
                f"{'PONG' if ok else 'no response'} (db {index})",
            ))
    return checks


# --------------------------------------------------------------------------- #
# Check: log scan
# --------------------------------------------------------------------------- #
ERROR_RE = re.compile(
    r"(error|failed|failure|crash|segfault|panic|fatal|traceback|assert)", re.I
)


def check_logs(runtime: Runtime, cfg: dict) -> list[Check]:
    checks = []
    boot_time = _boot_time()
    for path in cfg["log_files"]:
        if not os.path.exists(path):
            checks.append(Check("log", path, SKIP, "file not found"))
            continue
        # Only consider lines logged since boot if we can determine boot time.
        hits = []
        try:
            with open(path, "r", errors="replace") as fh:
                for line in fh:
                    if ERROR_RE.search(line):
                        ts = _line_timestamp(line)
                        if boot_time is not None and ts is not None and ts < boot_time:
                            continue
                        hits.append(line.rstrip())
        except OSError as e:
            checks.append(Check("log", path, SKIP, f"unreadable: {e}"))
            continue

        if not hits:
            checks.append(Check("log", path, PASS, "no error/crash lines since boot"))
        else:
            # Summarise rather than dump everything.
            sample = " | ".join(hits[:3])
            checks.append(Check(
                "log", path, WARN,
                f"{len(hits)} error line(s) since boot; e.g. {sample}",
            ))
    if not cfg["log_files"]:
        checks.append(Check("log", "*", SKIP, "no log files configured"))
    return checks


def _boot_time():
    rc, out, _ = sh("stat -c %Y /proc/1")
    if rc != 0:
        return None
    try:
        # /proc/1 mtime is not boot time; use /proc/stat btime instead.
        rc2, out2, _ = sh("awk '/btime/ {print $2}' /proc/stat")
        if rc2 == 0 and out2:
            return int(out2.strip())
    except (ValueError, TypeError):
        return None
    return None


def _line_timestamp(line: str):
    """Best-effort parse of a syslog leading timestamp into epoch seconds."""
    m = re.match(r"(\w{3}\s+\d{1,2}\s+\d{2}:\d{2}:\d{2})", line)
    if not m:
        return None
    ts_str = m.group(1)
    year = _dt.datetime.now().year
    try:
        dt = _dt.datetime.strptime(f"{year} {ts_str}", "%Y %b %d %H:%M:%S")
        # Handle Dec->Jan wraparound approximately.
        if dt > _dt.datetime.now() + _dt.timedelta(days=1):
            dt = dt.replace(year=year - 1)
        return dt.timestamp()
    except ValueError:
        return None


# --------------------------------------------------------------------------- #
# Aggregation & reporting
# --------------------------------------------------------------------------- #
def overall_health(checks: list[Check]) -> str:
    if not checks:
        return "UNHEALTHY"  # nothing ran
    if any(c.status == FAIL for c in checks):
        return "UNHEALTHY"
    if any(c.status == WARN for c in checks):
        return "DEGRADED"
    if any(c.status == PASS for c in checks):
        return "HEALTHY"
    return "UNHEALTHY"  # everything SKIPped


def exit_code_for(health: str) -> int:
    return {"HEALTHY": 0, "DEGRADED": 1, "UNHEALTHY": 2}.get(health, 3)


def render(checks: list[Check], health: str, runtime: Runtime):
    width = max((len(c.name) for c in checks), default=20)
    lines = []
    lines.append("=" * 72)
    lines.append("SONiC network tester — Phase 1 health check")
    lines.append(f"Time: {_dt.datetime.now().isoformat(timespec='seconds')}")
    lines.append(f"Runtime: docker={runtime.docker} supervisorctl={runtime.supervisorctl} "
                 f"systemctl={runtime.systemctl}")
    lines.append("-" * 72)
    lines.append(f"Overall health: {health}")
    lines.append("=" * 72)

    current_group = None
    for c in checks:
        if c.group != current_group:
            current_group = c.group
            lines.append(f"\n[{c.group}]")
        lines.append(f"  [{c.status:4}] {c.name:<{width}}  {c.detail}")

    lines.append("\n" + "=" * 72)
    lines.append(f"Summary: {sum(1 for c in checks if c.status == PASS)} pass, "
                 f"{sum(1 for c in checks if c.status == WARN)} warn, "
                 f"{sum(1 for c in checks if c.status == FAIL)} fail, "
                 f"{sum(1 for c in checks if c.status == SKIP)} skip")
    lines.append("=" * 72)
    return "\n".join(lines)


# --------------------------------------------------------------------------- #
# Config loading
# --------------------------------------------------------------------------- #
def load_config(args) -> dict:
    cfg = json.loads(json.dumps(DEFAULT_CONFIG))  # deep copy
    if args.config:
        try:
            with open(args.config) as fh:
                user_cfg = json.load(fh)
            _deep_update(cfg, user_cfg)
        except OSError as e:
            print(f"warning: could not read config {args.config}: {e}", file=sys.stderr)
    # CLI overrides
    if args.daemons:
        cfg["expected_daemons"] = args.daemons
    if args.interfaces:
        cfg["expected_interfaces"] = args.interfaces
    if args.swss_container:
        cfg["swss_container"] = args.swss_container
    if args.syncd_container:
        cfg["syncd_container"] = args.syncd_container
    return cfg


def _deep_update(base: dict, update: dict):
    for k, v in update.items():
        if isinstance(v, dict) and isinstance(base.get(k), dict):
            _deep_update(base[k], v)
        else:
            base[k] = v


# --------------------------------------------------------------------------- #
# main
# --------------------------------------------------------------------------- #
def main(argv=None) -> int:
    ap = argparse.ArgumentParser(description="SONiC switchdev health check (Phase 1)")
    ap.add_argument("--config", help="JSON config file to override defaults")
    ap.add_argument("--daemons", nargs="*", help="override expected daemon list")
    ap.add_argument("--interfaces", nargs="*", help="override expected interface list")
    ap.add_argument("--swss-container", help="override swss container name")
    ap.add_argument("--syncd-container", help="override syncd container name")
    ap.add_argument("--json", action="store_true", help="emit machine-readable JSON")
    args = ap.parse_args(argv)

    if not is_root():
        print("error: must run as root (needs docker/redis-cli/supervisorctl)", file=sys.stderr)
        return 3

    cfg = load_config(args)
    runtime = Runtime()

    checks: list[Check] = []

    for name in cfg["expected_daemons"]:
        checks.append(check_daemon(runtime, name, cfg))

    for name in cfg["disabled_services"]:
        checks.append(check_disabled(runtime, name, cfg))

    checks.extend(check_interfaces(runtime, cfg))
    checks.extend(check_dbs(runtime, cfg))
    checks.extend(check_logs(runtime, cfg))

    health = overall_health(checks)

    if args.json:
        payload = {
            "health": health,
            "checks": [
                {"group": c.group, "name": c.name, "status": c.status, "detail": c.detail}
                for c in checks
            ],
        }
        print(json.dumps(payload, indent=2))
    else:
        print(render(checks, health, runtime))

    return exit_code_for(health)


if __name__ == "__main__":
    sys.exit(main())
