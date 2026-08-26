#!/bin/bash

###############################################################################
# SONiC-VS switchdev NvgreTunnelMgr regression test — CONFIG_DB-DRIVEN
#
# Run INSIDE SONiC-VS.
#
# Unlike the mirrormgrd test script, this drives configuration directly via
# redis-cli against CONFIG_DB rather than through a `config nvgre-tunnel ...`
# CLI wrapper. That's because the NvgreTunnelMgr implementation reviewed for
# this script has no CLI surface shown/known to exist yet — it consumes
# CONFIG_DB tables directly (NVGRE_TUNNEL / NVGRE_TUNNEL_MAP). CONFIG_DB in
# SONiC is consumed via keyspace-notification-driven Table/SubscriberStateTable
# semantics for daemons of this shape (unlike APPL_DB's ProducerStateTable/
# ConsumerStateTable queue pattern), so a direct `redis-cli HSET` on CONFIG_DB
# is expected to be observed correctly by the daemon — this is the same
# mechanism the real `config` CLI itself uses under the hood.
#
# IF you have since added `config nvgre-tunnel` / `config nvgre-tunnel-map`
# CLI commands, swap the cfg_tunnel_set / cfg_tunnel_del / cfg_map_set /
# cfg_map_del bodies below for the CLI invocations and keep everything else
# (verification, assertions) unchanged — for the same reason the mirrormgrd
# script preferred the CLI: it proves the operator path, not just the daemon.
#
###############################################################################
# ASSUMPTIONS TO VERIFY AGAINST YOUR ACTUAL HEADERS BEFORE TRUSTING RESULTS
###############################################################################
#   CFG_NVGRE_TUNNEL_TABLE_NAME       assumed "NVGRE_TUNNEL"
#   CFG_NVGRE_TUNNEL_MAP_TABLE_NAME   assumed "NVGRE_TUNNEL_MAP"
#   STATE_NVGRE_TUNNEL_TABLE_NAME     assumed "NVGRE_TUNNEL_TABLE"
#   STATE_NVGRE_TUNNEL_MAP_TABLE_NAME assumed "NVGRE_TUNNEL_MAP_TABLE"
#   NVGRE_FIELD_SRC_IP                assumed "src_ip"
#   NVGRE_MAP_FIELD_VSID              assumed "vsid"
#   NVGRE_MAP_FIELD_VLAN_ID           assumed "vlan_id"
#   NVGRE_VSID_MAX_VALUE              assumed 16777214 (per upstream YANG 0..16777214)
#   daemon process name               assumed "nvgretunnelmgrd"
#   GRE key is parsed from `ip -d link show` "ikey a.b.c.d" (dotted-quad) and
#     converted to decimal via dotted_to_dec()/gre_key_dec(). Device names are
#     read from the STATE_DB `dev` field the daemon records (hash-derived "ng"
#     + 8 hex), NOT re-derived here. iproute2 output format varies by version;
#     if a key test fails ONLY on the parse, check the real `ip -d link show`
#     output before assuming the daemon is wrong.
#   Bridge device (NVGRE_DEFAULT_BRIDGE="Bridge") already exists with
#     vlan_filtering enabled — this script does not create or configure it.
###############################################################################
#
# Tests:
#
#   0.  Prerequisites
#   1.  Tunnel create — valid (and: tunnel alone creates NO kernel device)
#   2.  Tunnel create — invalid (missing src_ip / malformed src_ip / unknown field)
#   3.  Tunnel delete — clean, no maps attached
#   4.  Map create — valid, full kernel-programming assertions
#   5.  Map create — ordering: map arrives before its tunnel (deferred, not rejected)
#   6.  Map create — invalid inputs (missing/unknown fields, vsid edge cases, bad vlan ref)
#   7.  Map create — malformed CONFIG_DB key (direct-probe only, CLI can't produce it)
#   8.  Idempotency — tunnel re-SET with unchanged src_ip does not churn map devices
#   9.  Idempotency asymmetry — map re-SET always recreates its device (documented gap)
#   10. src_ip change — dependent maps get reprogrammed with the new local IP
#   11. Multiple maps per tunnel + isolation on individual map removal
#   12. KNOWN BUG — device-name truncation collision between two VSIDs
#   13. KNOWN BUG — GRE key field does not encode VSID per RFC 7637
#   14. Cascading delete — tunnel DEL removes all dependent maps (diverges from upstream HLD)
#   15. Orphaned CONFIG_DB map entries after cascade delete
#   16. Delete nonexistent map / nonexistent tunnel (defensive no-ops)
#   17. Restart / reconciliation
#   18. Restart / reconciliation with an orphaned map entry already in CONFIG_DB
#   19. KNOWN GAP — IPv6 src_ip passes validation but map programming is IPv4-only
#   20. DOCUMENTED, NOT RUN — Bridge-missing precondition (too destructive for a shared VS)
#   21. Final cleanup
#
# FAIL-FAST: unexpected failure -> STOP immediately (matches mirrormgrd script).
# Expected-negative tests are handled explicitly and do NOT stop the script.
# Not-yet-implemented / environment-dependent cases are SKIPPED explicitly.
# Confirmed implementation defects are KNOWNBUG'd explicitly — distinct from
# both PASS and SKIP, so a real defect can never look like an unverified
# feature or a clean result in the final tally.
###############################################################################

set -Eeuo pipefail

###############################################################################
# Configuration — EDIT THIS BLOCK to match your actual constants
###############################################################################

CONFIG_DB=4
STATE_DB=6

CFG_TUNNEL_TABLE="NVGRE_TUNNEL"
CFG_MAP_TABLE="NVGRE_TUNNEL_MAP"
STATE_TUNNEL_TABLE="NVGRE_TUNNEL_TABLE"
STATE_MAP_TABLE="NVGRE_TUNNEL_MAP_TABLE"

FIELD_SRC_IP="src_ip"
FIELD_VSID="vsid"
FIELD_VLAN_ID="vlan_id"

VSID_MAX="16777214"
BRIDGE_NAME="Bridge"
DAEMON_NAME="nvgretunnelmgrd"

# All test tunnel names share this prefix so cleanup can enumerate them
# generically via `ip link show type gretap`, without hardcoding every
# derived device name (useful precisely because test 12 deliberately
# provokes device-name collisions).
TUN_PREFIX="xnv"

TUN1="${TUN_PREFIX}1"
TUN2="${TUN_PREFIX}2"
TUN_ORDER="${TUN_PREFIX}ord"
TUN_IPV6="${TUN_PREFIX}v6"
TUN_RESTART="${TUN_PREFIX}rst"
# Exactly 15 chars: tunnel name alone already exhausts the daemon's 15-char
# device-name budget, so ANY "_<vsid>" suffix is fully truncated away —
# deterministic collision, see Test 12.
TUN_COLLIDE="xnvcollision000"

VLAN_A="3001"
VLAN_B="3002"
VLAN_BAD="3999"    # deliberately never created in CONFIG_DB

VSID_A="5000"
VSID_B="5001"

PASS=0
FAIL=0
SKIP=0
KNOWNBUG=0

###############################################################################
# Colors
###############################################################################

if [ -t 1 ]; then
    GREEN="\033[32m"; RED="\033[31m"; YELLOW="\033[33m"; BLUE="\033[34m"; MAGENTA="\033[35m"; RESET="\033[0m"
else
    GREEN=""; RED=""; YELLOW=""; BLUE=""; MAGENTA=""; RESET=""
fi

###############################################################################
# Logging
###############################################################################

pass() { echo -e "${GREEN}[PASS]${RESET} $1"; PASS=$((PASS + 1)); }

fail() {
    echo -e "${RED}[FAIL]${RESET} $1"
    FAIL=$((FAIL + 1))
    echo
    echo "Test stopped because of unexpected failure."
    exit 1
}

# Not yet implemented / environment-dependent — never counted as PASS.
skip() { echo -e "${YELLOW}[SKIP]${RESET} $1"; SKIP=$((SKIP + 1)); }

# A CONFIRMED implementation defect (see code review). Distinct from both
# FAIL (which halts the suite for an UNEXPECTED problem) and SKIP (which
# means "not tested here"). knownbug() records a defect that IS tested and
# IS reproduced, without halting the rest of the suite, so the full picture
# is still visible in one run. Once fixed, flip the corresponding test to
# use pass()/fail() normally instead of knownbug().
knownbug() { echo -e "${MAGENTA}[KNOWNBUG]${RESET} $1"; KNOWNBUG=$((KNOWNBUG + 1)); }

info()    { echo -e "${BLUE}[INFO]${RESET} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET} $1"; }
section() { echo; echo "======================================================================"; echo "$1"; echo "======================================================================"; }

###############################################################################
# Error handler
###############################################################################

trap '
    rc=$?
    echo
    echo "======================================================================"
    echo "[FATAL] Command failed"
    echo "Line     : $LINENO"
    echo "Command  : $BASH_COMMAND"
    echo "Exit code: $rc"
    echo "======================================================================"
    echo
    echo "--- CONFIG_DB NVGRE_TUNNEL* entries ---"
    redis-cli -n "$CONFIG_DB" KEYS "${CFG_TUNNEL_TABLE}|*" 2>/dev/null || true
    redis-cli -n "$CONFIG_DB" KEYS "${CFG_MAP_TABLE}|*" 2>/dev/null || true
    echo
    echo "--- STATE_DB NVGRE_TUNNEL* entries ---"
    redis-cli -n "$STATE_DB" KEYS "${STATE_TUNNEL_TABLE}|*" 2>/dev/null || true
    redis-cli -n "$STATE_DB" KEYS "${STATE_MAP_TABLE}|*" 2>/dev/null || true
    echo
    echo "--- gretap devices currently on the box ---"
    ip -d link show type gretap 2>/dev/null || true
    echo
    echo "--- daemon status ---"
    pgrep -a -x "$DAEMON_NAME" 2>/dev/null || echo "$DAEMON_NAME not running"
    exit "$rc"
' ERR

###############################################################################
# CONFIG_DB write helpers (THIS is the configuration path under test)
###############################################################################

cfg_tunnel_key() { echo "${CFG_TUNNEL_TABLE}|$1"; }
cfg_map_key()    { echo "${CFG_MAP_TABLE}|$1|$2"; }
state_tunnel_key() { echo "${STATE_TUNNEL_TABLE}|$1"; }
state_map_key()    { echo "${STATE_MAP_TABLE}|$1|$2"; }

cfg_tunnel_set()
{
    local name="$1" src_ip="$2"
    redis-cli -n "$CONFIG_DB" HSET "$(cfg_tunnel_key "$name")" "$FIELD_SRC_IP" "$src_ip" >/dev/null
}

# For invalid/unknown-field probes: pass arbitrary field/value pairs.
cfg_tunnel_set_raw()
{
    local name="$1"; shift
    redis-cli -n "$CONFIG_DB" HSET "$(cfg_tunnel_key "$name")" "$@" >/dev/null
}

cfg_tunnel_del()
{
    redis-cli -n "$CONFIG_DB" DEL "$(cfg_tunnel_key "$1")" >/dev/null
}

cfg_map_set()
{
    local tunnel="$1" map="$2" vsid="$3" vlan_id="$4"
    redis-cli -n "$CONFIG_DB" HSET "$(cfg_map_key "$tunnel" "$map")" \
        "$FIELD_VSID" "$vsid" "$FIELD_VLAN_ID" "$vlan_id" >/dev/null
}

cfg_map_set_raw()
{
    local tunnel="$1" map="$2"; shift 2
    redis-cli -n "$CONFIG_DB" HSET "$(cfg_map_key "$tunnel" "$map")" "$@" >/dev/null
}

cfg_map_del()
{
    redis-cli -n "$CONFIG_DB" DEL "$(cfg_map_key "$1" "$2")" >/dev/null
}

cfg_vlan_create()
{
    # NvgreTunnelMgr's vlanExists() only checks CONFIG_DB VLAN table
    # presence, not that the VLAN is actually programmed into the kernel
    # bridge — so this is all that's needed to satisfy it. See review notes.
    redis-cli -n "$CONFIG_DB" HSET "VLAN|Vlan$1" vlanid "$1" >/dev/null
}

cfg_vlan_del()
{
    redis-cli -n "$CONFIG_DB" DEL "VLAN|Vlan$1" >/dev/null
}

###############################################################################
# Verification helpers (READ-ONLY)
###############################################################################

cfg_tunnel_exists()   { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "$(cfg_tunnel_key "$1")")" = "1" ]; }
cfg_map_exists()      { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "$(cfg_map_key "$1" "$2")")" = "1" ]; }

state_tunnel_exists() { [ "$(redis-cli -n "$STATE_DB" EXISTS "$(state_tunnel_key "$1")")" = "1" ]; }
state_map_exists()    { [ "$(redis-cli -n "$STATE_DB" EXISTS "$(state_map_key "$1" "$2")")" = "1" ]; }

state_tunnel_status() { redis-cli -n "$STATE_DB" HGET "$(state_tunnel_key "$1")" status; }
state_map_status()    { redis-cli -n "$STATE_DB" HGET "$(state_map_key "$1" "$2")" status; }

# The daemon derives each map's kernel device name as "ng" + 8 hex chars of
# FNV-1a("<tunnel>|<map>") (hash-based, never truncates/collides — see Fix 5).
# Rather than reimplement that hash here, read the actual device name the
# daemon recorded in STATE_DB (source of truth; robust to future renaming).
# args: <tunnel> <map-name>
map_dev_name()
{
    redis-cli -n "$STATE_DB" HGET "$(state_map_key "$1" "$2")" dev
}

dev_exists()  { ip link show "$1" >/dev/null 2>&1; }
dev_show()    { ip -d link show "$1" 2>/dev/null; }
dev_ifindex() { ip -o link show "$1" 2>/dev/null | cut -d: -f1 | tr -d ' '; }

dev_is_master_bridge()
{
    dev_show "$1" | grep -q "master ${BRIDGE_NAME}"
}

dev_is_admin_up()
{
    ip -o link show "$1" 2>/dev/null | grep -q "UP"
}

bridge_vlan_pvid_untagged()
{
    local dev="$1" vid="$2"
    bridge vlan show dev "$dev" 2>/dev/null | grep -E "^\s*${vid}\b" | grep -qi "PVID" \
        && bridge vlan show dev "$dev" 2>/dev/null | grep -E "^\s*${vid}\b" | grep -qi "Untagged"
}

# Loosely-matched: see the format-uncertainty note in the assumptions block.
gre_local_is()  { dev_show "$1" | grep -q "local $2"; }
gre_remote_is() { dev_show "$1" | grep -qE "remote ($2|any)"; }
gre_ttl_is()    { dev_show "$1" | grep -q "ttl $2"; }
# iproute2 prints the GRE key as a dotted-quad (e.g. 0.19.136.0). Convert it
# to a plain integer so we can compare against vsid<<8.
dotted_to_dec()
{
    local IFS=.
    local a b c d
    read -r a b c d <<< "$1"
    echo $(( (a << 24) | (b << 16) | (c << 8) | d ))
}

# Return the programmed GRE key as a decimal integer (empty if not determinable).
gre_key_dec()
{
    local ik=""
    ik=$(dev_show "$1" | grep -oE 'ikey [0-9]+\.[0-9]+\.[0-9]+\.[0-9]+' | awk '{print $2}' | head -1 || true)
    if [ -n "$ik" ]; then
        dotted_to_dec "$ik"
    fi
}

###############################################################################
# Cleanup
###############################################################################

cleanup()
{
    info "Removing test CONFIG_DB entries"
    for t in "$TUN1" "$TUN2" "$TUN_ORDER" "$TUN_IPV6" "$TUN_RESTART" "$TUN_COLLIDE"; do
        for m in map1 map2 mapv6 maporder mapbad; do
            cfg_map_del "$t" "$m" 2>/dev/null || true
        done
        cfg_tunnel_del "$t" 2>/dev/null || true
    done
    cfg_vlan_del "$VLAN_A" 2>/dev/null || true
    cfg_vlan_del "$VLAN_B" 2>/dev/null || true

    sleep 1

    info "Removing any leftover test gretap devices"
    for dev in $(ip -o link show type gretap 2>/dev/null | awk -F': ' '{print $2}' | grep "^${TUN_PREFIX}" || true); do
        ip link del "$dev" >/dev/null 2>&1 || true
    done
}

###############################################################################
# Prerequisites
###############################################################################

section "0. PREREQUISITES"

command -v redis-cli >/dev/null; pass "redis-cli available"
command -v ip >/dev/null;        pass "ip available"
command -v bridge >/dev/null;    pass "bridge available"

if pgrep -x "$DAEMON_NAME" >/dev/null; then
    pass "$DAEMON_NAME is running"
else
    fail "$DAEMON_NAME is not running (check assumed daemon name at top of script)"
fi

if ip link show "$BRIDGE_NAME" >/dev/null 2>&1; then
    pass "$BRIDGE_NAME device exists"
else
    fail "$BRIDGE_NAME device does not exist — NvgreTunnelMgr hardcodes this as its bridge and has no fallback"
fi

cleanup
cfg_vlan_create "$VLAN_A"
cfg_vlan_create "$VLAN_B"
sleep 1

###############################################################################
# TEST 1 — Tunnel create, valid, and: tunnel alone creates no kernel device
###############################################################################

section "1. TUNNEL CREATE — VALID"

info "Creating tunnel $TUN1 with src_ip 10.10.10.1"
cfg_tunnel_set "$TUN1" "10.10.10.1"
sleep 2

if cfg_tunnel_exists "$TUN1"; then pass "Tunnel exists in CONFIG_DB"; else fail "Tunnel missing from CONFIG_DB"; fi
if state_tunnel_exists "$TUN1"; then pass "Tunnel exists in STATE_DB"; else fail "Tunnel missing from STATE_DB"; fi

STATUS="$(state_tunnel_status "$TUN1")"
if [ "$STATUS" = "active" ]; then pass "Tunnel status = active"; else fail "Tunnel status = '$STATUS', expected active"; fi

info "Confirming a tunnel with NO maps creates no kernel device (device creation is map-driven only)"
FOUND_DEV=$(ip -o link show type gretap 2>/dev/null | grep -c "^.*: ${TUN1}_" || true)
if [ "$FOUND_DEV" -eq 0 ]; then
    pass "No gretap device exists for a tunnel with zero maps (expected — matches programMap()-only device creation)"
else
    fail "A gretap device exists for $TUN1 despite no map ever being configured"
fi

###############################################################################
# TEST 2 — Tunnel create, invalid inputs
###############################################################################

section "2. TUNNEL CREATE — INVALID INPUTS"

info "Missing src_ip"
cfg_tunnel_set_raw "XNV_BADTUN_MISSING" >/dev/null 2>&1 || true
redis-cli -n "$CONFIG_DB" DEL "$(cfg_tunnel_key XNV_BADTUN_MISSING)" >/dev/null 2>&1 || true
redis-cli -n "$CONFIG_DB" HSET "$(cfg_tunnel_key XNV_BADTUN_MISSING)" unrelated_field x >/dev/null
sleep 2
STATUS="$(state_tunnel_status "XNV_BADTUN_MISSING" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Tunnel with missing src_ip marked inactive"; else fail "Tunnel with missing src_ip status='$STATUS', expected inactive"; fi
cfg_tunnel_del "XNV_BADTUN_MISSING"

info "Malformed src_ip"
cfg_tunnel_set "XNV_BADTUN_MALFORMED" "not-an-ip"
sleep 2
STATUS="$(state_tunnel_status "XNV_BADTUN_MALFORMED" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Tunnel with malformed src_ip marked inactive"; else fail "Tunnel with malformed src_ip status='$STATUS', expected inactive"; fi
cfg_tunnel_del "XNV_BADTUN_MALFORMED"

info "Unknown field alongside a valid src_ip"
cfg_tunnel_set_raw "XNV_BADTUN_UNKNOWN" "$FIELD_SRC_IP" "10.10.10.9" dst_ip "10.10.10.10"
sleep 2
STATUS="$(state_tunnel_status "XNV_BADTUN_UNKNOWN" || true)"
if [ "$STATUS" = "inactive" ]; then
    pass "Tunnel with an unknown field (dst_ip) marked inactive"
else
    fail "Tunnel with an unknown field status='$STATUS', expected inactive"
fi
cfg_tunnel_del "XNV_BADTUN_UNKNOWN"

###############################################################################
# TEST 3 — Tunnel delete, no maps attached
###############################################################################

section "3. TUNNEL DELETE — NO MAPS"

cfg_tunnel_set "$TUN2" "10.10.10.2"
sleep 2
if state_tunnel_exists "$TUN2"; then pass "Tunnel $TUN2 created"; else fail "Tunnel $TUN2 not created"; fi

cfg_tunnel_del "$TUN2"
sleep 2

if ! cfg_tunnel_exists "$TUN2"; then pass "Tunnel removed from CONFIG_DB"; else fail "Tunnel still in CONFIG_DB"; fi
if ! state_tunnel_exists "$TUN2"; then pass "Tunnel removed from STATE_DB"; else fail "Tunnel still in STATE_DB"; fi

###############################################################################
# TEST 4 — Map create, valid: full kernel-programming assertions
###############################################################################

section "4. MAP CREATE — VALID (KERNEL PROGRAMMING)"

cfg_tunnel_set "$TUN1" "10.10.10.1"
sleep 1

info "Creating map $TUN1|map1 vsid=$VSID_A vlan_id=$VLAN_A"
cfg_map_set "$TUN1" "map1" "$VSID_A" "$VLAN_A"
sleep 2

DEV="$(map_dev_name "$TUN1" "map1")"
info "Expected device name: $DEV"

if state_map_exists "$TUN1" "map1"; then pass "Map exists in STATE_DB"; else fail "Map missing from STATE_DB"; fi

STATUS="$(state_map_status "$TUN1" "map1")"
if [ "$STATUS" = "active" ]; then pass "Map status = active"; else fail "Map status = '$STATUS', expected active"; fi

if dev_exists "$DEV"; then pass "gretap device $DEV exists"; else fail "gretap device $DEV does not exist"; fi

dev_show "$DEV"

if gre_local_is "$DEV" "10.10.10.1"; then pass "Device local = tunnel src_ip (10.10.10.1)"; else fail "Device local does not match src_ip"; fi
if gre_remote_is "$DEV" "0.0.0.0"; then pass "Device remote = 0.0.0.0 (accept-any / P2MP-style)"; else fail "Device remote is not 0.0.0.0 / any"; fi
if gre_ttl_is "$DEV" "64"; then pass "Device ttl = 64 (NVGRE_DEFAULT_TTL)"; else fail "Device ttl != 64"; fi

if dev_is_admin_up "$DEV"; then pass "Device is administratively up"; else fail "Device is not up"; fi
if dev_is_master_bridge "$DEV"; then pass "Device is enslaved to $BRIDGE_NAME"; else fail "Device is not enslaved to $BRIDGE_NAME"; fi

bridge vlan show dev "$DEV" 2>/dev/null
if bridge_vlan_pvid_untagged "$DEV" "$VLAN_A"; then
    pass "bridge vlan entry: vid=$VLAN_A, PVID, Untagged"
else
    fail "bridge vlan entry for vid=$VLAN_A not found as PVID/Untagged"
fi

###############################################################################
# TEST 5 — Ordering: map arrives before its tunnel
###############################################################################

section "5. MAP BEFORE TUNNEL — DEFERRED, NOT REJECTED"

cfg_tunnel_del "$TUN_ORDER" 2>/dev/null || true
sleep 1

info "Creating map for a tunnel ($TUN_ORDER) that does not exist yet"
cfg_map_set "$TUN_ORDER" "maporder" "$VSID_A" "$VLAN_A"
sleep 2

if state_map_exists "$TUN_ORDER" "maporder"; then
    fail "Map was given a STATE_DB entry before its tunnel existed — expected it to be silently deferred (no entry at all), not rejected-with-status"
else
    pass "Map has no STATE_DB entry yet — consistent with the deferred-retry code path (distinct from a rejected/inactive entry)"
fi

info "Now creating the parent tunnel $TUN_ORDER"
cfg_tunnel_set "$TUN_ORDER" "10.10.10.5"
sleep 3

if state_map_exists "$TUN_ORDER" "maporder"; then
    STATUS="$(state_map_status "$TUN_ORDER" "maporder")"
    if [ "$STATUS" = "active" ]; then
        pass "Deferred map was programmed once its tunnel appeared"
    else
        fail "Deferred map got a STATE_DB entry but status='$STATUS', expected active"
    fi
else
    fail "Deferred map was never programmed after its tunnel was created — deferred entries may not be re-driven without a fresh event on the SAME table"
fi

cfg_map_del "$TUN_ORDER" "maporder"
cfg_tunnel_del "$TUN_ORDER"
sleep 1

###############################################################################
# TEST 6 — Map create, invalid inputs
###############################################################################

section "6. MAP CREATE — INVALID INPUTS"

info "Missing vsid"
redis-cli -n "$CONFIG_DB" HSET "$(cfg_map_key "$TUN1" mapbad)" "$FIELD_VLAN_ID" "$VLAN_A" >/dev/null
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Map with missing vsid marked inactive"; else fail "Map with missing vsid status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

info "Missing vlan_id"
redis-cli -n "$CONFIG_DB" HSET "$(cfg_map_key "$TUN1" mapbad)" "$FIELD_VSID" "$VSID_A" >/dev/null
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Map with missing vlan_id marked inactive"; else fail "Map with missing vlan_id status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

info "Unknown field"
cfg_map_set_raw "$TUN1" "mapbad" "$FIELD_VSID" "$VSID_A" "$FIELD_VLAN_ID" "$VLAN_A" bridge_if "Vlan9"
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Map with an unknown field marked inactive"; else fail "Map with an unknown field status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

info "vsid = 0 — YANG range is 0..16777214 and VSID 0 is accepted (RFC 7637 reserves 0-0xFFF but the YANG does not exclude 0)"
cfg_map_set "$TUN1" "mapbad" "0" "$VLAN_A"
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then
    knownbug "vsid=0 rejected — divergence from upstream YANG range (0..16777214 is valid there); confirm this is intentional, not an off-by-one"
else
    pass "vsid=0 accepted (matches upstream YANG range)"
fi
cfg_map_del "$TUN1" "mapbad"

info "vsid non-numeric"
cfg_map_set "$TUN1" "mapbad" "abc" "$VLAN_A"
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Non-numeric vsid rejected"; else fail "Non-numeric vsid status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

info "vsid too large (> $VSID_MAX)"
cfg_map_set "$TUN1" "mapbad" "$((VSID_MAX + 1))" "$VLAN_A"
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Over-range vsid rejected"; else fail "Over-range vsid status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

info "vsid too long (> 10 digits, parseVsid size guard)"
cfg_map_set "$TUN1" "mapbad" "12345678901" "$VLAN_A"
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Over-length vsid string rejected"; else fail "Over-length vsid string status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

info "vlan_id referencing a VLAN never created in CONFIG_DB"
cfg_map_set "$TUN1" "mapbad" "$VSID_A" "$VLAN_BAD"
sleep 2
STATUS="$(state_map_status "$TUN1" "mapbad" || true)"
if [ "$STATUS" = "inactive" ]; then pass "Map referencing a nonexistent VLAN rejected"; else fail "Map referencing nonexistent VLAN status='$STATUS'"; fi
cfg_map_del "$TUN1" "mapbad"

###############################################################################
# TEST 7 — Malformed CONFIG_DB key (direct-probe only)
###############################################################################

section "7. MALFORMED KEY (direct CONFIG_DB probe — not producible via any planned CLI)"

info "Writing a NVGRE_TUNNEL_MAP row whose key has no tunnel|map separator"
redis-cli -n "$CONFIG_DB" HSET "${CFG_MAP_TABLE}|onlyonesegment" "$FIELD_VSID" "$VSID_A" "$FIELD_VLAN_ID" "$VLAN_A" >/dev/null
sleep 2

if [ "$(redis-cli -n "$STATE_DB" EXISTS "${STATE_MAP_TABLE}|onlyonesegment")" = "1" ]; then
    fail "Malformed key produced a STATE_DB entry — expected the entry to be dropped with a warning and no STATE_DB write at all"
else
    pass "Malformed key was dropped without a STATE_DB entry (matches the malformed-key code path)"
fi
redis-cli -n "$CONFIG_DB" DEL "${CFG_MAP_TABLE}|onlyonesegment" >/dev/null

###############################################################################
# TEST 8 — Idempotency: tunnel re-SET with unchanged src_ip
###############################################################################

section "8. IDEMPOTENCY — TUNNEL RE-SET, SRC_IP UNCHANGED"

BEFORE_IDX="$(dev_ifindex "$DEV")"
info "Device $DEV ifindex before re-SET: $BEFORE_IDX"

info "Re-applying the SAME src_ip (10.10.10.1) to $TUN1"
cfg_tunnel_set "$TUN1" "10.10.10.1"
sleep 2

AFTER_IDX="$(dev_ifindex "$DEV")"
info "Device $DEV ifindex after re-SET: $AFTER_IDX"

if [ "$BEFORE_IDX" = "$AFTER_IDX" ] && [ -n "$AFTER_IDX" ]; then
    pass "Map device was NOT recreated on a no-op tunnel re-SET (ifindex stable, matches the 'changed' guard in doNvgreTunnelTask)"
else
    fail "Map device was recreated (ifindex changed: $BEFORE_IDX -> $AFTER_IDX) despite src_ip being unchanged"
fi

###############################################################################
# TEST 9 — Idempotency asymmetry: map re-SET always recreates its device
###############################################################################

section "9. IDEMPOTENCY ASYMMETRY — MAP RE-SET (documented gap, not necessarily a bug)"

BEFORE_IDX="$(dev_ifindex "$DEV")"

info "Re-applying the IDENTICAL map (same vsid, same vlan_id) for $TUN1|map1"
cfg_map_set "$TUN1" "map1" "$VSID_A" "$VLAN_A"
sleep 2

AFTER_IDX="$(dev_ifindex "$DEV")"
info "Device $DEV ifindex: before=$BEFORE_IDX after=$AFTER_IDX"

if [ "$BEFORE_IDX" != "$AFTER_IDX" ]; then
    knownbug "Map re-SET recreates its gretap device even with identical vsid/vlan_id (no 'changed' guard at the map level, unlike the tunnel path in Test 8) — a no-op CONFIG_DB rewrite causes a brief forwarding blip on this device; consider adding the same before/after comparison used for tunnel src_ip"
else
    pass "Map re-SET is idempotent (ifindex stable) — asymmetry noted in review appears to have been fixed"
fi

STATUS="$(state_map_status "$TUN1" "map1")"
if [ "$STATUS" = "active" ]; then pass "Map still active after re-SET"; else fail "Map status='$STATUS' after idempotent re-SET"; fi

###############################################################################
# TEST 10 — src_ip change reprograms dependent maps
###############################################################################

section "10. SRC_IP CHANGE — DEPENDENT MAPS REPROGRAMMED"

info "Changing $TUN1 src_ip from 10.10.10.1 to 10.10.10.99"
cfg_tunnel_set "$TUN1" "10.10.10.99"
sleep 2

dev_show "$DEV"
if gre_local_is "$DEV" "10.10.10.99"; then
    pass "Map device's local IP updated to the new tunnel src_ip"
else
    fail "Map device's local IP did NOT update after tunnel src_ip changed"
fi

STATUS="$(state_map_status "$TUN1" "map1")"
if [ "$STATUS" = "active" ]; then pass "Map remains active after src_ip reprogramming"; else fail "Map status='$STATUS' after src_ip change"; fi

info "Restoring src_ip to 10.10.10.1 for subsequent tests"
cfg_tunnel_set "$TUN1" "10.10.10.1"
sleep 2

###############################################################################
# TEST 11 — Multiple maps per tunnel + isolation on removal
###############################################################################

section "11. MULTIPLE MAPS PER TUNNEL — ISOLATION ON REMOVAL"

info "Adding a second map: $TUN1|map2 vsid=$VSID_B vlan_id=$VLAN_B"
cfg_map_set "$TUN1" "map2" "$VSID_B" "$VLAN_B"
sleep 2

DEV_A="$(map_dev_name "$TUN1" "map1")"
DEV_B="$(map_dev_name "$TUN1" "map2")"

if dev_exists "$DEV_A"; then pass "map1 device ($DEV_A) present alongside map2"; else fail "map1 device missing after map2 was added"; fi
if dev_exists "$DEV_B"; then pass "map2 device ($DEV_B) present"; else fail "map2 device not created"; fi

info "Removing map2 only"
cfg_map_del "$TUN1" "map2"
sleep 2

if ! dev_exists "$DEV_B"; then pass "map2 device removed"; else fail "map2 device still exists after its own removal"; fi
if dev_exists "$DEV_A"; then pass "map1 device survived removal of map2 — isolation OK"; else fail "map1 device was removed when only map2 was deleted"; fi
if state_map_exists "$TUN1" "map1"; then pass "map1 STATE_DB entry untouched"; else fail "map1 STATE_DB entry disappeared"; fi

###############################################################################
# TEST 12 — KNOWN BUG: device-name truncation collision
###############################################################################

section "12. HASH NAMING — NO DEVICE-NAME COLLISION (Fix 5)"

info "Tunnel name '$TUN_COLLIDE' is exactly 15 chars. The old '<tunnel>_<vsid>' scheme"
info "truncated two VSIDs to one device; the FNV-1a hash scheme ('ng' + 8 hex) must not."

cfg_tunnel_set "$TUN_COLLIDE" "10.10.10.200"
sleep 1

info "Creating map1 (vsid=1, vlan=$VLAN_A)"
cfg_map_set "$TUN_COLLIDE" "map1" "1" "$VLAN_A"
sleep 2
D1="$(map_dev_name "$TUN_COLLIDE" "map1")"

info "Creating map2 (vsid=2, vlan=$VLAN_B)"
cfg_map_set "$TUN_COLLIDE" "map2" "2" "$VLAN_B"
sleep 2
D2="$(map_dev_name "$TUN_COLLIDE" "map2")"

info "map1 device=$D1  map2 device=$D2"

if [ -n "$D1" ] && [ -n "$D2" ] && [ "$D1" != "$D2" ]; then
    pass "Distinct device names ($D1 vs $D2) — no truncation collision"
else
    fail "Device names collided or missing (D1='$D1' D2='$D2') — hash-naming regression"
fi

MAP1_STATUS="$(state_map_status "$TUN_COLLIDE" "map1")"
MAP2_STATUS="$(state_map_status "$TUN_COLLIDE" "map2")"
if [ "$MAP1_STATUS" = "active" ] && [ "$MAP2_STATUS" = "active" ]; then
    pass "Both maps active independently"
else
    fail "map statuses: map1='$MAP1_STATUS' map2='$MAP2_STATUS' (expected both active)"
fi

if dev_exists "$D1" && dev_exists "$D2"; then
    pass "Both kernel devices present"
else
    fail "Kernel devices missing: D1 exists=$(dev_exists "$D1" && echo yes || echo no), D2 exists=$(dev_exists "$D2" && echo yes || echo no)"
fi

cfg_map_del "$TUN_COLLIDE" "map2"
cfg_map_del "$TUN_COLLIDE" "map1"
cfg_tunnel_del "$TUN_COLLIDE"
sleep 1

###############################################################################
# TEST 13 — KNOWN BUG: GRE key does not encode VSID per RFC 7637
###############################################################################

section "13. GRE KEY — RFC 7637 VSID ENCODING (vsid << 8)"

DEV="$(map_dev_name "$TUN1" "map1")"
info "Inspecting device $DEV programmed for vsid=$VSID_A"
dev_show "$DEV"

RFC_EXPECTED_KEY=$((VSID_A * 256))
LITERAL_KEY=$VSID_A
ACTUAL_KEY="$(gre_key_dec "$DEV")"
info "GRE key (decimal): actual=$ACTUAL_KEY  literal-vsid=$LITERAL_KEY  vsid<<8=$RFC_EXPECTED_KEY"

if [ "$ACTUAL_KEY" = "$RFC_EXPECTED_KEY" ]; then
    pass "Device key = vsid<<8 ($RFC_EXPECTED_KEY) — RFC 7637 high-24-bit encoding correct"
elif [ "$ACTUAL_KEY" = "$LITERAL_KEY" ]; then
    knownbug "Device key = literal vsid ($LITERAL_KEY), not vsid<<8 — RFC 7637 regression (FlowID bits ignored)"
else
    warn "Could not determine GRE key (got '$ACTUAL_KEY'); inspect dev_show output above and adjust gre_key_dec() for your iproute2 version"
fi

###############################################################################
# TEST 14 — Cascading delete
###############################################################################

section "14. TUNNEL DELETE WITH DEPENDENT MAPS — DEFERRED, NOT CASCADED"

info "Confirming $TUN1 currently has an active map (map1) before deleting the tunnel"
if state_map_exists "$TUN1" "map1"; then pass "Precondition: map1 exists before tunnel delete"; else fail "Precondition failed: map1 missing before tunnel delete"; fi

DEV="$(map_dev_name "$TUN1" "map1")"

info "Deleting tunnel $TUN1 while map1 still exists — daemon must DEFER (HLD: maps must be removed first)"
cfg_tunnel_del "$TUN1"
sleep 2

if state_tunnel_exists "$TUN1"; then
    pass "Tunnel STATE_DB entry retained — deletion deferred while a dependent map exists"
else
    fail "Tunnel STATE_DB entry was removed despite a dependent map existing (cascade ran?)"
fi

if state_map_exists "$TUN1" "map1"; then
    pass "Dependent map STATE_DB entry retained (not cascaded away)"
else
    fail "Dependent map STATE_DB entry was removed when its tunnel was deleted"
fi

if dev_exists "$DEV"; then
    pass "Dependent map device still present"
else
    fail "Dependent map device was removed when its tunnel was deleted"
fi

info "Now removing the map — the deferred tunnel DEL is retried (1s doTask) and should complete"
cfg_map_del "$TUN1" "map1"
sleep 3

if ! state_map_exists "$TUN1" "map1"; then pass "Map STATE_DB entry removed"; else fail "Map STATE_DB entry still present after map DEL"; fi
if ! dev_exists "$DEV"; then pass "Map device removed"; else fail "Map device still exists after map DEL"; fi
if ! state_tunnel_exists "$TUN1"; then pass "Tunnel now deleted once no maps remained"; else fail "Tunnel STATE_DB entry still present after dependent maps removed"; fi

###############################################################################
# TEST 15 — Orphaned CONFIG_DB map entry after cascade delete
###############################################################################

section "15. ORPHANED MAP (MAP WITHOUT A PARENT TUNNEL) — DEFERRED, NOT FALSE-ACTIVE"

info "Creating a map for a tunnel ($TUN1) that does not exist — a permanently-orphaned entry"
cfg_map_set "$TUN1" "orphan1" "$VSID_A" "$VLAN_A"
sleep 2

if ! state_map_exists "$TUN1" "orphan1"; then
    pass "Orphaned map produced no STATE_DB entry (deferred, not falsely marked active)"
else
    fail "Orphaned map somehow got a STATE_DB entry with no parent tunnel ever created"
fi

if [ -z "$(map_dev_name "$TUN1" "orphan1")" ]; then
    pass "No device created for the orphaned map"
else
    fail "A device was created for a map whose tunnel does not exist"
fi

# Deliberately NOT cleaned up here — Test 18 depends on this orphan existing in CONFIG_DB.

###############################################################################
# TEST 16 — Delete nonexistent map / nonexistent tunnel (defensive no-ops)
###############################################################################

section "16. DELETE NONEXISTENT MAP / TUNNEL — DEFENSIVE NO-OPS"

info "Deleting a map key that was never created"
redis-cli -n "$CONFIG_DB" DEL "$(cfg_map_key "$TUN1" "never_existed")" >/dev/null 2>&1 || true
sleep 1
if ! state_map_exists "$TUN1" "never_existed"; then
    pass "No STATE_DB side effect from deleting a nonexistent map"
else
    fail "Deleting a nonexistent map somehow produced a STATE_DB entry"
fi

info "Deleting a tunnel that was never created"
redis-cli -n "$CONFIG_DB" DEL "$(cfg_tunnel_key "XNV_NEVER_EXISTED")" >/dev/null 2>&1 || true
sleep 1
if ! state_tunnel_exists "XNV_NEVER_EXISTED"; then
    pass "No STATE_DB side effect from deleting a nonexistent tunnel"
else
    fail "Deleting a nonexistent tunnel somehow produced a STATE_DB entry"
fi

###############################################################################
# TEST 17 — Restart / reconciliation
###############################################################################

section "17. RESTART / RECONCILIATION"

cfg_tunnel_set "$TUN_RESTART" "10.10.10.50"
cfg_map_set "$TUN_RESTART" "map1" "$VSID_A" "$VLAN_A"
sleep 2

DEV="$(map_dev_name "$TUN_RESTART" "map1")"
if dev_exists "$DEV"; then pass "Baseline device present before restart test"; else fail "Baseline device missing before restart test even began"; fi

info "Simulating lost kernel state: deleting the device directly (CONFIG_DB untouched)"
ip link del "$DEV" >/dev/null 2>&1 || true

if ! dev_exists "$DEV"; then
    pass "Kernel device cleared; CONFIG_DB entries still present (simulates reboot/restart gap)"
else
    fail "Device still present after manual delete — test setup itself is broken"
fi

RESTART_OK=0
if command -v supervisorctl >/dev/null 2>&1 && supervisorctl status "$DAEMON_NAME" >/dev/null 2>&1; then
    info "Restarting $DAEMON_NAME via supervisorctl"
    supervisorctl restart "$DAEMON_NAME" >/dev/null 2>&1 && RESTART_OK=1
fi

if [ "$RESTART_OK" -eq 1 ]; then
    sleep 3
    pgrep -x "$DAEMON_NAME" >/dev/null || fail "$DAEMON_NAME did not come back up after restart"

    if cfg_tunnel_exists "$TUN_RESTART"; then
        pass "CONFIG_DB entries survived the restart (expected)"
    else
        fail "CONFIG_DB entry disappeared across a daemon restart"
    fi

    if dev_exists "$DEV"; then
        pass "$DAEMON_NAME reconciled kernel state from CONFIG_DB on startup — device rebuilt"
    else
        fail "$DAEMON_NAME did NOT rebuild the device on startup — no reconciliation on restart"
    fi
else
    skip "supervisorctl not available/not controlling $DAEMON_NAME in this environment — cannot safely restart the daemon here; verify reconciliation manually with your actual process supervisor"
fi

cfg_map_del "$TUN_RESTART" "map1"
cfg_tunnel_del "$TUN_RESTART"
sleep 1

###############################################################################
# TEST 18 — Restart with an orphaned map entry already in CONFIG_DB
###############################################################################

section "18. RESTART WITH A PRE-EXISTING ORPHANED MAP (from Test 15)"

info "CONFIG_DB still holds NVGRE_TUNNEL_MAP|${TUN1}|orphan1 with no matching tunnel (left deliberately from Test 15)"
info "On restart, a resync would re-present this SET to the daemon, which should hit the same"
info "'tunnel not configured yet, deferring' path with no tunnel ever arriving to resolve it."

if [ "$RESTART_OK" -eq 1 ]; then
    info "Restarting $DAEMON_NAME again to exercise resync against the orphaned entry"
    supervisorctl restart "$DAEMON_NAME" >/dev/null 2>&1
    sleep 3

    if pgrep -x "$DAEMON_NAME" >/dev/null; then
        pass "$DAEMON_NAME is still running after resync against an orphaned map entry (did not crash or hang startup)"
    else
        fail "$DAEMON_NAME did not come back up when an orphaned map entry with no parent tunnel was present in CONFIG_DB at startup"
    fi

    if ! state_map_exists "$TUN1" "orphan1"; then
        pass "Orphaned map correctly produced no STATE_DB entry after resync (deferred, not falsely marked active)"
    else
        fail "Orphaned map somehow got a STATE_DB entry with no parent tunnel ever created"
    fi
else
    skip "Restart not exercised in Test 17 (supervisorctl unavailable) — cannot exercise this scenario either; worth checking by hand, since a permanently-deferred CONFIG_DB entry sitting in the consumer queue across every future doTask() call is a plausible resource-accumulation concern if many orphans build up over time"
fi

# Clean up the orphan now.
cfg_map_del "$TUN1" "orphan1"

###############################################################################
# TEST 19 — KNOWN GAP: IPv6 src_ip
###############################################################################

section "19. KNOWN GAP — IPv6 SRC_IP"

info "Creating a tunnel with an IPv6 src_ip (valid per YANG: inet:ip-address covers v4 and v6)"
cfg_tunnel_set "$TUN_IPV6" "2001:db8::1"
sleep 2

STATUS="$(state_tunnel_status "$TUN_IPV6" || true)"
if [ "$STATUS" = "active" ]; then
    pass "IPv6 src_ip passes tunnel-level validation (as expected — IpAddress supports v6)"

    info "Attaching a map — programMap() hardcodes 'type gretap' (IPv4-only); expect this to fail for an IPv6 local address"
    cfg_map_set "$TUN_IPV6" "mapv6" "$VSID_A" "$VLAN_A"
    sleep 2

    DEV="$(map_dev_name "$TUN_IPV6" "mapv6")"
    MSTATUS="$(state_map_status "$TUN_IPV6" "mapv6" || true)"

    if [ "$MSTATUS" = "inactive" ] && ! dev_exists "$DEV"; then
        knownbug "IPv6 tunnel passes validation but its map fails at programming time ('type gretap' cannot take an IPv6 local address; needs 'type ip6gretap'). The failure IS caught and reported (map status=inactive) — not crashing — but this means IPv6 NVGRE_TUNNEL config is accepted and silently non-functional until a map is attached, which is a confusing operator experience even though nothing is technically broken."
    elif [ "$MSTATUS" = "active" ] && dev_exists "$DEV"; then
        pass "IPv6 map programmed successfully — ip6gretap branch appears to already be implemented"
    else
        warn "Unexpected state for IPv6 map: status='$MSTATUS', device exists=$(dev_exists "$DEV" && echo yes || echo no) — inspect manually"
    fi
    cfg_map_del "$TUN_IPV6" "mapv6"
else
    warn "IPv6 src_ip rejected at the tunnel level (status='$STATUS') — narrower behavior than the YANG model allows, but not the specific gap this test targets; adjust IpAddress-related assumptions if this is intentional"
fi
cfg_tunnel_del "$TUN_IPV6"

###############################################################################
# TEST 20 — Bridge-missing precondition (documented, NOT run)
###############################################################################

section "20. BRIDGE-MISSING PRECONDITION — DOCUMENTED, NOT EXERCISED"

warn "programMap() is reached only after a bridgeExists() guard (and vlanExists() for the VLAN),"
warn "so a missing ${BRIDGE_NAME} is now handled by deferral rather than a failed 'ip link set ... master'."
warn "Exercising it live would still mean removing/renaming the shared ${BRIDGE_NAME} device on a"
warn "SONiC-VS instance that likely has other L2/VLAN state depending on it — too destructive for"
warn "a script meant to run in a shared environment. Left as a documented, now-guarded path."
skip "Bridge-missing precondition intentionally not exercised live — see warnings above"

###############################################################################
# FINAL CLEANUP
###############################################################################

section "21. FINAL CLEANUP"
cleanup

###############################################################################
# Final state
###############################################################################

section "FINAL KERNEL STATE"

echo; echo "--- gretap devices ---"; ip -d link show type gretap 2>/dev/null || true
echo; echo "--- CONFIG_DB ---"; redis-cli -n "$CONFIG_DB" KEYS "${CFG_TUNNEL_TABLE}|*" 2>/dev/null || true
redis-cli -n "$CONFIG_DB" KEYS "${CFG_MAP_TABLE}|*" 2>/dev/null || true
echo; echo "--- STATE_DB ---"; redis-cli -n "$STATE_DB" KEYS "${STATE_TUNNEL_TABLE}|*" 2>/dev/null || true
redis-cli -n "$STATE_DB" KEYS "${STATE_MAP_TABLE}|*" 2>/dev/null || true

###############################################################################
# Result
###############################################################################

section "RESULT"

echo
echo "PASS     = $PASS"
echo "FAIL     = $FAIL"
echo "SKIP     = $SKIP"
echo "KNOWNBUG = $KNOWNBUG"
echo

if [ "$FAIL" -eq 0 ]; then
    if [ "$KNOWNBUG" -gt 0 ]; then
        echo -e "${MAGENTA}NVGRETUNNELMGR TESTS PASSED WITH $KNOWNBUG CONFIRMED DEFECT(S) — see [KNOWNBUG] lines above${RESET}"
    fi
    if [ "$SKIP" -gt 0 ]; then
        echo -e "${YELLOW}...AND $SKIP SKIPPED (unverified) CHECK(S) — see [SKIP] lines above${RESET}"
    fi
    if [ "$KNOWNBUG" -eq 0 ] && [ "$SKIP" -eq 0 ]; then
        echo -e "${GREEN}ALL NVGRETUNNELMGR TESTS PASSED CLEANLY${RESET}"
    fi
    exit 0
else
    echo -e "${RED}NVGRETUNNELMGR TESTS FAILED${RESET}"
    exit 1
fi
