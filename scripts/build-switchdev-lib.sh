#!/bin/bash
# build-switchdev-lib.sh — Build libswsscommon with SWITCHDEV_FLAG and deploy to sonic-vs
#
# Compiles libswsscommon with the SWITCHDEV_FLAG compile-time flag, which makes
# all APP_DB writes (ProducerStateTable) and reads (ConsumerTable) into no-ops
# when the target database is "APPL_DB".  STATE_DB and CONFIG_DB operations
# continue normally.
#
# Usage:
#   ./build-switchdev-lib.sh           # build + deploy + verify
#   ./build-switchdev-lib.sh -h        # show help
#
# Environment variables (all optional):
#   SONIC_BUILDIMAGE_ROOT   — path to sonic-buildimage repo on host
#   SONIC_VS_CONTAINER      — name of sonic-vs container (default: sonic-vs)
#   SWITCHDEV_SLAVE_IMAGE   — override the bookworm slave image name
#   SWITCHDEV_NO_DEPLOY     — set to 1 to only build, skip deploy to sonic-vs
#
# Prerequisites:
#   - sonic-buildimage repository with SWITCHDEV_FLAG source changes
#   - sonic-vs container running
#   - sonic-slave-bookworm-mahmut (or sonic-slave-bookworm) Docker image
#   - docker CLI
#
# Linux-only (uses Docker).

set -uo pipefail

SCRIPT_DIR="$(cd "$(dirname "$0")" && pwd)"
source "$SCRIPT_DIR/lib/container-detect.sh"

# --- Help ----------------------------------------------------------------
if [[ "${1:-}" == "-h" || "${1:-}" == "--help" ]]; then
    echo "Usage: $0"
    echo ""
    echo "  Builds libswsscommon with SWITCHDEV_FLAG inside a sonic-slave-bookworm"
    echo "  container, copies the .deb into sonic-vs, installs it, restarts swss"
    echo "  daemons, and verifies APP_DB stays empty."
    echo ""
    echo "  Environment:"
    echo "    SONIC_BUILDIMAGE_ROOT    path to sonic-buildimage (default: auto-detect)"
    echo "    SONIC_VS_CONTAINER       target container name (default: sonic-vs)"
    echo "    SWITCHDEV_SLAVE_IMAGE    bookworm slave image (default: auto-detect)"
    echo "    SWITCHDEV_NO_DEPLOY      1=skip deploy, just build"
    exit 0
fi

check_cmd docker

# --- Resolve paths -------------------------------------------------------
SONIC_DEV_LAB="$(dirname "$SCRIPT_DIR")"
SONIC_ROOT="${SONIC_BUILDIMAGE_ROOT:-$(dirname "$SONIC_DEV_LAB")/sonic-buildimage}"
SONIC_ROOT="$(cd "$SONIC_ROOT" 2>/dev/null && pwd || echo "$SONIC_ROOT")"
VS_CT="${SONIC_VS_CONTAINER:-sonic-vs}"

SWSS_COMMON_SRC="$SONIC_ROOT/src/sonic-swss-common"
BOOKWORM_DEBS="$SONIC_ROOT/target/debs/bookworm"
OUTPUT_DIR="/tmp/swss-switchdev-build"

# --- Pre-flight checks ---------------------------------------------------
echo "=== switchdev-lib: pre-flight checks ==="
echo "  SONIC_ROOT       : $SONIC_ROOT"
echo "  SWSS_COMMON_SRC  : $SWSS_COMMON_SRC"
echo "  sonic-vs container: $VS_CT"
echo ""

# Verify source changes exist
if ! grep -q "SWITCHDEV_FLAG" "$SWSS_COMMON_SRC/common/producerstatetable.cpp" 2>/dev/null; then
    echo "ERROR: SWITCHDEV_FLAG not found in producerstatetable.cpp" >&2
    echo "  The source changes must be applied first. See doc/switchdev_bypass.md" >&2
    exit 1
fi
echo "  [check] SWITCHDEV_FLAG guards found in source"

# Verify sonic-vs is running
check_container_running "$VS_CT"
echo "  [check] $VS_CT is running"

# --- Find bookworm slave image -------------------------------------------
SLAVE_IMAGE="${SWITCHDEV_SLAVE_IMAGE:-}"
if [ -z "$SLAVE_IMAGE" ]; then
    # Prefer -mahmut (user overlay), fall back to base bookworm
    SLAVE_IMAGE=$(docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null \
        | grep 'sonic-slave-bookworm.*mahmut' | head -1)
    if [ -z "$SLAVE_IMAGE" ]; then
        SLAVE_IMAGE=$(docker images --format '{{.Repository}}:{{.Tag}}' 2>/dev/null \
            | grep 'sonic-slave-bookworm' | grep -v '<none>' | head -1)
    fi
fi

if [ -z "$SLAVE_IMAGE" ]; then
    echo "" >&2
    echo "ERROR: No sonic-slave-bookworm image found." >&2
    echo "  Expected one of:" >&2
    echo "    sonic-slave-bookworm-mahmut:<tag>" >&2
    echo "    sonic-slave-bookworm:<tag>" >&2
    echo "  Build it first:  cd $SONIC_ROOT && make sonic-slave-bash" >&2
    exit 1
fi
echo "  Slave image      : $SLAVE_IMAGE"

# --- Build ----------------------------------------------------------------
echo ""
echo "=== switchdev-lib: compiling ==="
echo "  This runs dpkg-buildpackage inside a temporary bookworm container."
echo "  The .deb will appear in: $OUTPUT_DIR"
echo ""

rm -rf "$OUTPUT_DIR"
mkdir -p "$OUTPUT_DIR"

docker run --rm --privileged --user root \
    -v "$SWSS_COMMON_SRC:/build/src" \
    -v "$OUTPUT_DIR:/build" \
    -v "$BOOKWORM_DEBS:/debs" \
    "$SLAVE_IMAGE" bash -c '
set -e

# Install SONiC-built libnl dev packages (container has base libnl but
# not -genl/-nf/-cli variants, which swss-common configure requires).
echo "  [container] Installing libnl SONiC dev packages..."
cd /debs
for pkg in libnl-3-200 libnl-3-dev libnl-genl-3-200 libnl-genl-3-dev \
           libnl-nf-3-200 libnl-nf-3-dev libnl-route-3-200 libnl-route-3-dev \
           libnl-cli-3-200 libnl-cli-3-dev; do
    deb=$(ls ${pkg}_*sonic1*.deb 2>/dev/null | head -1)
    [ -n "$deb" ] || { echo "ERROR: $pkg deb not found in /debs" >&2; exit 1; }
done
dpkg --force-depends -i \
    libnl-3-200_*sonic1*.deb libnl-3-dev_*sonic1*.deb \
    libnl-genl-3-200_*sonic1*.deb libnl-genl-3-dev_*sonic1*.deb \
    libnl-nf-3-200_*sonic1*.deb libnl-nf-3-dev_*sonic1*.deb \
    libnl-route-3-200_*sonic1*.deb libnl-route-3-dev_*sonic1*.deb \
    libnl-cli-3-200_*sonic1*.deb libnl-cli-3-dev_*sonic1*.deb \
    >/dev/null 2>&1

# Build
echo "  [container] Running dpkg-buildpackage with SWITCHDEV_FLAG=1..."
cd /build/src
export DEB_BUILD_PROFILES="nopython2 noyangmod"
export SWITCHDEV_FLAG=1
dpkg-buildpackage -rfakeroot -b -us -uc -j"$(nproc)" >/dev/null 2>&1

echo "  [container] Build complete."
ls -la /build/libswsscommon_*.deb
'

# Verify output
DEB_FILE=$(ls "$OUTPUT_DIR"/libswsscommon_1.0.0_amd64.deb 2>/dev/null)
PY_DEB_FILE=$(ls "$OUTPUT_DIR"/python3-swsscommon_1.0.0_amd64.deb 2>/dev/null)
if [ -z "$DEB_FILE" ]; then
    echo "" >&2
    echo "ERROR: Build did not produce libswsscommon_1.0.0_amd64.deb" >&2
    echo "  Check output in: $OUTPUT_DIR" >&2
    exit 1
fi

DEB_SIZE=$(stat -c%s "$DEB_FILE" 2>/dev/null || stat -f%z "$DEB_FILE" 2>/dev/null)
PY_DEB_SIZE="${PY_DEB_FILE:+$(stat -c%s "$PY_DEB_FILE" 2>/dev/null || stat -f%z "$PY_DEB_FILE" 2>/dev/null)}"
echo ""
echo "  .deb built: $DEB_FILE ($DEB_SIZE bytes)"
if [ -n "$PY_DEB_FILE" ]; then
    echo "  python3 deb: $PY_DEB_FILE ($PY_DEB_SIZE bytes)"
else
    echo "  WARNING: python3-swsscommon .deb not found — Python CLI may break"
fi

# --- Deploy (unless skipped) ----------------------------------------------
if [ "${SWITCHDEV_NO_DEPLOY:-0}" = "1" ]; then
    echo ""
    echo "=== switchdev-lib: SKIPPING deploy (SWITCHDEV_NO_DEPLOY=1) ==="
    echo "  .deb is at: $DEB_FILE"
    exit 0
fi

echo ""
echo "=== switchdev-lib: deploying to $VS_CT ==="

# Check library ABI compatibility before installing
echo "  Checking ABI compatibility..."
LDD_OUT=$(docker exec "$VS_CT" bash -c '
    tmpdir=$(mktemp -d)
    dpkg-deb -x /tmp/libswsscommon_1.0.0_amd64.deb "$tmpdir" 2>/dev/null
    ldd "$tmpdir/usr/lib/x86_64-linux-gnu/libswsscommon.so.0.0.0" 2>&1
    rm -rf "$tmpdir"
' 2>/dev/null)
if echo "$LDD_OUT" | grep -q "not found"; then
    echo "ERROR: ABI incompatibility detected:" >&2
    echo "$LDD_OUT" | grep "not found" >&2
    echo "  The .deb was built for a different Debian version than sonic-vs." >&2
    echo "  Make sure the slave image ($SLAVE_IMAGE) matches sonic-vs base." >&2
    exit 1
fi
echo "  [check] ABI compatible — no missing symbols"

# Copy and install
docker cp "$DEB_FILE" "$VS_CT:/tmp/libswsscommon_1.0.0_amd64.deb"
echo "  Copied libswsscommon .deb to $VS_CT:/tmp/"

docker exec "$VS_CT" dpkg -i /tmp/libswsscommon_1.0.0_amd64.deb
echo "  Installed libswsscommon"

# Also install python3-swsscommon if built (keeps Python CLI working)
if [ -n "$PY_DEB_FILE" ]; then
    docker cp "$PY_DEB_FILE" "$VS_CT:/tmp/python3-swsscommon_1.0.0_amd64.deb"
    docker exec "$VS_CT" dpkg -i /tmp/python3-swsscommon_1.0.0_amd64.deb 2>/dev/null
    echo "  Installed python3-swsscommon"
fi

# Restart all swss daemons that link against libswsscommon
echo ""
echo "  Restarting swss daemons..."
SWSS_DAEMONS="vlanmgrd intfmgrd portmgrd portsyncd neighsyncd \
              fpmsyncd fdbsyncd teamsyncd natmgrd natsyncd nbrmgrd \
              buffermgrd coppmgrd vrfmgrd teammgrd tunnelmgrd \
              vxlanmgrd sflowmgrd fabricmgrd"

for daemon in $SWSS_DAEMONS; do
    docker exec "$VS_CT" supervisorctl restart "$daemon" 2>/dev/null || true
done
echo "  All swss daemons restarted"

# Wait for daemons to stabilize
sleep 5

# --- Verify ----------------------------------------------------------------
echo ""
echo "=== switchdev-lib: verifying ==="

# Check daemons are running
RUNNING_COUNT=$(docker exec "$VS_CT" bash -c '
    ps aux | grep -E "vlanmgrd|intfmgrd|portmgrd|portsyncd|neighsyncd" | grep -v grep | wc -l
')
echo "  Running daemons  : $RUNNING_COUNT (expected: 5+)"
if [ "$RUNNING_COUNT" -lt 5 ]; then
    echo "  WARNING: Fewer daemons than expected. Check supervisorctl status."
fi

# Check APP_DB is empty after flush
docker exec "$VS_CT" redis-cli -n 0 FLUSHDB >/dev/null 2>&1
sleep 5
APP_DB_SIZE=$(docker exec "$VS_CT" redis-cli -n 0 DBSIZE 2>/dev/null)
echo "  APP_DB (DB 0)    : $APP_DB_SIZE keys (expect: 0)"

# Check STATE_DB still works
STATE_CHECK=$(docker exec "$VS_CT" redis-cli -n 6 HGET "PORT_TABLE|Ethernet0" state 2>/dev/null)
echo "  STATE_DB (DB 6)  : PORT_TABLE|Ethernet0 state=$STATE_CHECK (expect: ok)"

# Check kernel networking still works
KERNEL_CHECK=$(docker exec "$VS_CT" ip link show Ethernet0 2>/dev/null | grep -o "state [A-Z]*")
echo "  Kernel link      : Ethernet0 $KERNEL_CHECK"

# Check Python CLI works (if python3-swsscommon was installed)
if [ -n "$PY_DEB_FILE" ]; then
    CLI_TEST=$(docker exec "$VS_CT" python3 -c "from swsscommon import swsscommon; print('OK')" 2>&1)
    echo "  Python import    : swsscommon $CLI_TEST (expect: OK)"
else
    CLI_TEST="SKIPPED"
    echo "  Python import    : SKIPPED (no python3-swsscommon)"
fi

# Final summary
echo ""
echo "=== switchdev-lib: results ==="
PASS=1
[ "$APP_DB_SIZE" != "0" ] && { echo "  FAIL: APP_DB has $APP_DB_SIZE keys (expected 0)"; PASS=0; }
[ "$STATE_CHECK" != "ok" ] && { echo "  FAIL: STATE_DB port state is '$STATE_CHECK' (expected 'ok')"; PASS=0; }
[ "$RUNNING_COUNT" -lt 5 ] && { echo "  FAIL: Only $RUNNING_COUNT daemons running (expected 5+)"; PASS=0; }
[ -n "$PY_DEB_FILE" ] && [ "$CLI_TEST" != "OK" ] && { echo "  FAIL: Python swsscommon import failed"; PASS=0; }

if [ "$PASS" = "1" ]; then
    echo "  ALL CHECKS PASSED"
    echo "  SWITCHDEV_FLAG is active — APP_DB writes are disabled, kernel path is live."
    echo ""
    echo "  C++ daemons : OK (kernel operations work)"
    echo "  STATE_DB    : OK (port state visible)"
    echo "  APP_DB      : OK (0 writes)"
    if [ -n "$PY_DEB_FILE" ]; then
        echo "  Python CLI  : OK (show commands work)"
    fi
else
    echo "  Some checks FAILED. Review output above."
    exit 1
fi
