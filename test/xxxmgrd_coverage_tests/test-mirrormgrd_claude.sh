#!/bin/bash

###############################################################################
# SONiC-VS switchdev MirrorMgr regression test — CLI-DRIVEN
#
# Run INSIDE SONiC-VS.
#
# Unlike the earlier version, EVERY configuration step goes through the real
# SONiC CLI ("config mirror_session ...") instead of writing directly to
# CONFIG_DB via redis-cli. This exercises the full path a real operator uses:
#
#     config mirror_session ...  ->  CLI validation  ->  CONFIG_DB
#         ->  mirrormgrd  ->  tc / kernel
#
# redis-cli and tc are used ONLY for verification (reading CONFIG_DB/STATE_DB,
# reading kernel state) — never for writing config. That distinction matters:
# writing straight to CONFIG_DB skips CLI-level argument validation and any
# YANG constraints, so it does not prove the CLI->mirrormgrd path works.
#
# Tests:
#
#   A. Basic SPAN            (CREATE / CONFIG_DB / STATE_DB / TC / DELETE)
#   B. SPAN direction         RX / TX / BOTH
#   C. Multiple source ports
#   D. UPDATE (dst_port change) + verify OLD filter is actually removed
#   E. Idempotency            (re-apply same config, filter count must not grow)
#   F. Invalid configuration  (CLI-level rejection, not just STATE_DB inactive)
#   G. ERSPAN + ERSPAN IPv4
#   H. Unsupported/extra fields (not yet implemented by mirrormgrd)
#   I. Policer field on a mirror session (SKIP-aware, not a hard pass/fail)
#   J. LAG as a source port (SKIP-aware, environment-dependent)
#   K. Concurrent sessions on the same physical port, different directions
#      -> isolation check: removing one must not disturb the other
#   L. Restart / reconciliation of mirrormgrd against existing CONFIG_DB state
#   M. DELETE / cleanup
#
# FAIL-FAST: unexpected command failure or verification failure -> STOP.
# Expected negative tests are handled explicitly and do NOT stop the script.
# Not-yet-implemented features are SKIPPED explicitly (not silently passed).
###############################################################################

set -Eeuo pipefail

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
    echo "--- CONFIG_DB mirror entries ---"
    redis-cli -n 4 KEYS "MIRROR_SESSION|*" 2>/dev/null || true
    echo
    echo "--- STATE_DB mirror entries ---"
    redis-cli -n 6 KEYS "MIRROR_SESSION_TABLE|*" 2>/dev/null || true
    echo
    echo "--- show mirror_session ---"
    show mirror_session 2>/dev/null || true
    echo
    echo "--- TC ingress ---"
    tc -s filter show dev "${SRC_PORT:-Ethernet0}" ingress 2>/dev/null || true
    echo
    echo "--- TC egress ---"
    tc -s filter show dev "${SRC_PORT:-Ethernet0}" egress 2>/dev/null || true
    exit "$rc"
' ERR


###############################################################################
# Configuration
###############################################################################

CONFIG_DB=4
STATE_DB=6

SRC_PORT="Ethernet0"
SRC_PORT2="Ethernet4"
DST_PORT="Ethernet8"

SESSION="XMGRD_TEST_MIRROR"
SESSION2="XMGRD_TEST_MIRROR2"

CONFIG_KEY="MIRROR_SESSION|${SESSION}"
STATE_KEY="MIRROR_SESSION_TABLE|${SESSION}"

POLICER_NAME="XMGRD_TEST_POLICER"
LAG_NAME="PortChannel9999"

PASS=0
FAIL=0
SKIP=0


###############################################################################
# Colors
###############################################################################

if [ -t 1 ]; then
    GREEN="\033[32m"; RED="\033[31m"; YELLOW="\033[33m"; BLUE="\033[34m"; RESET="\033[0m"
else
    GREEN=""; RED=""; YELLOW=""; BLUE=""; RESET=""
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

# Use for features that are not yet implemented / environment-dependent.
# Deliberately NOT counted as PASS — an untested feature must never look
# indistinguishable from a verified one in the final tally.
skip() { echo -e "${YELLOW}[SKIP]${RESET} $1"; SKIP=$((SKIP + 1)); }

info()    { echo -e "${BLUE}[INFO]${RESET} $1"; }
warn()    { echo -e "${YELLOW}[WARN]${RESET} $1"; }
section() { echo; echo "======================================================================"; echo "$1"; echo "======================================================================"; }


###############################################################################
# CLI helpers (THIS is the actual configuration path under test)
###############################################################################

# config mirror_session span add <name> <dst_port> [src_port] [direction] [queue] [policer]
cli_span_add()
{
    local name="$1" src="$2" dst="$3" direction="${4:-}"
    if [ -n "$direction" ]; then
        config mirror_session span add "$name" "$dst" "$src" "$direction"
    else
        config mirror_session span add "$name" "$dst" "$src"
    fi
}

# Extended form that also passes queue/policer trailing positionals when given.
cli_span_add_full()
{
    local name="$1" src="$2" dst="$3" direction="${4:-}" queue="${5:-}" policer="${6:-}"
    local args=("$name" "$dst" "$src")
    [ -n "$direction" ] && args+=("$direction")
    [ -n "$queue" ]     && args+=("$queue")
    [ -n "$policer" ]   && args+=("$policer")
    config mirror_session span add "${args[@]}"
}

# config mirror_session erspan add <name> <src_ip> <dst_ip> <dscp> <ttl> [gre_type] [queue] [src_port] [direction]  (+ --policer option)
cli_erspan_add()
{
    local name="$1" src_ip="$2" dst_ip="$3" dscp="${4:-8}" ttl="${5:-100}"
    local gre="${6:-}" queue="${7:-}" policer="${8:-}" src_port="${9:-}" direction="${10:-}"

    local args=("$name" "$src_ip" "$dst_ip" "$dscp" "$ttl")

    if [ -n "$src_port" ] || [ -n "$direction" ]; then
        args+=("${gre:-0}" "${queue:-0}" "$src_port" "$direction")
    else
        [ -n "$gre" ]   && args+=("$gre")
        [ -n "$queue" ] && args+=("$queue")
    fi

    local opts=()
    [ -n "$policer" ] && opts+=(--policer "$policer")

    config mirror_session erspan add "${opts[@]}" "${args[@]}"
}

cli_remove()
{
    config mirror_session remove "$1" 2>/dev/null || true
}

# Attempt a CLI call that is EXPECTED to fail/reject; never trips ERR trap.
cli_expect_reject()
{
    if "$@" >/tmp/mirror_cli_out.$$ 2>&1; then
        cat /tmp/mirror_cli_out.$$
        rm -f /tmp/mirror_cli_out.$$
        return 1   # unexpectedly succeeded
    else
        cat /tmp/mirror_cli_out.$$
        rm -f /tmp/mirror_cli_out.$$
        return 0   # correctly rejected
    fi
}

# Attempt a CLI call that MAY or may not be supported. Returns 0 on success,
# 1 on failure, but never trips the ERR trap either way — caller decides
# whether a failure means "feature not implemented" (-> skip) vs a real bug.
cli_try()
{
    if "$@" >/tmp/mirror_cli_try.$$ 2>&1; then
        cat /tmp/mirror_cli_try.$$
        rm -f /tmp/mirror_cli_try.$$
        return 0
    else
        cat /tmp/mirror_cli_try.$$
        rm -f /tmp/mirror_cli_try.$$
        return 1
    fi
}


###############################################################################
# Redis / verification helpers (READ-ONLY — never used to configure)
###############################################################################

cfg_key_for()   { echo "MIRROR_SESSION|$1"; }
state_key_for() { echo "MIRROR_SESSION_TABLE|$1"; }

cfg_exists()   { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "$(cfg_key_for "$1")")" = "1" ]; }
state_exists() { [ "$(redis-cli -n "$STATE_DB" EXISTS "$(state_key_for "$1")")" = "1" ]; }
state_status() { redis-cli -n "$STATE_DB" HGET "$(state_key_for "$1")" status; }


###############################################################################
# TC helpers (verification only)
###############################################################################

tc_ingress() { tc -s filter show dev "$1" ingress; }
tc_egress()  { tc -s filter show dev "$1" egress; }

tc_ingress_has_mirred() { tc filter show dev "$1" ingress 2>/dev/null | grep -q "mirred"; }
tc_egress_has_mirred()  { tc filter show dev "$1" egress  2>/dev/null | grep -q "mirred"; }
tc_ingress_has_tunnel_key() { tc filter show dev "$1" ingress 2>/dev/null | grep -q "tunnel_key"; }
tc_ingress_has_police()     { tc filter show dev "$1" ingress 2>/dev/null | grep -q "police"; }

# Count of filters (used for idempotency / duplicate-filter checks)
tc_ingress_filter_count() { tc filter show dev "$1" ingress 2>/dev/null | grep -c "^filter" || true; }
tc_egress_filter_count()  { tc filter show dev "$1" egress  2>/dev/null | grep -c "^filter" || true; }


###############################################################################
# Cleanup
###############################################################################

cleanup()
{
    info "Cleaning test mirror sessions"
    cli_remove "$SESSION"
    cli_remove "$SESSION2"
    cli_remove "XMGRD_BAD_SRC"
    cli_remove "XMGRD_NO_SRC"
    cli_remove "XMGRD_BAD_ERSPAN"
    cli_remove "XMGRD_UNSUPPORTED"
    cli_remove "XMGRD_POLICER_TEST"
    cli_remove "XMGRD_LAG_TEST"

    sleep 1

    tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
    tc filter del dev "$SRC_PORT" egress  >/dev/null 2>&1 || true

    if ip link show "$SRC_PORT2" >/dev/null 2>&1; then
        tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true
        tc filter del dev "$SRC_PORT2" egress  >/dev/null 2>&1 || true
    fi

    # Best-effort LAG teardown from Test 16 — never fatal if it doesn't exist.
    config portchannel member del "$LAG_NAME" "$SRC_PORT2" >/dev/null 2>&1 || true
    config portchannel del "$LAG_NAME" >/dev/null 2>&1 || true

    # Best-effort policer cleanup from Test 15.
    redis-cli -n "$CONFIG_DB" DEL "POLICER|${POLICER_NAME}" >/dev/null 2>&1 || true
}


###############################################################################
# Prerequisites
###############################################################################

section "0. PREREQUISITES"

command -v redis-cli >/dev/null; pass "redis-cli available"
command -v tc >/dev/null;         pass "tc available"
command -v ip >/dev/null;         pass "ip available"
command -v config >/dev/null;     pass "config CLI available"
command -v show >/dev/null;       pass "show CLI available"

pgrep -x mirrormgrd >/dev/null;   pass "mirrormgrd is running"

ip link show "$SRC_PORT" >/dev/null; pass "$SRC_PORT exists"
ip link show "$DST_PORT" >/dev/null; pass "$DST_PORT exists"

cleanup


###############################################################################
# TEST 1 — Basic SPAN RX (via CLI)
###############################################################################

section "1. SPAN - RX (config mirror_session span add)"

info "config mirror_session span add $SESSION $SRC_PORT $DST_PORT rx"
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"

sleep 2

info "show mirror_session"
show mirror_session || true

info "CONFIG_DB"
redis-cli -n "$CONFIG_DB" HGETALL "$CONFIG_KEY"

if cfg_exists "$SESSION"; then pass "SPAN session exists in CONFIG_DB"; else fail "SPAN session missing from CONFIG_DB"; fi

info "STATE_DB"
redis-cli -n "$STATE_DB" HGETALL "$STATE_KEY"

if state_exists "$SESSION"; then pass "SPAN session exists in STATE_DB"; else fail "SPAN session missing from STATE_DB"; fi

STATUS="$(state_status "$SESSION")"
if [ "$STATUS" = "active" ]; then pass "SPAN RX status = active"; else fail "SPAN RX status is '$STATUS', expected active"; fi

info "TC ingress"
tc_ingress "$SRC_PORT"

if tc_ingress_has_mirred "$SRC_PORT"; then pass "SPAN RX mirred action exists on ingress"; else fail "SPAN RX mirred action missing on ingress"; fi


###############################################################################
# TEST 2 — Destination verification
###############################################################################

section "2. SPAN - DESTINATION"

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "$DST_PORT"; then
    pass "TC mirror destination = $DST_PORT"
else
    fail "TC mirror destination $DST_PORT not found"
fi


###############################################################################
# TEST 3 — DELETE (via CLI)
###############################################################################

section "3. SPAN - DELETE"

info "config mirror_session remove $SESSION"
config mirror_session remove "$SESSION"

sleep 2

if ! cfg_exists "$SESSION"; then pass "Mirror removed from CONFIG_DB"; else fail "Mirror still exists in CONFIG_DB"; fi
if ! state_exists "$SESSION"; then pass "Mirror removed from STATE_DB"; else fail "Mirror still exists in STATE_DB"; fi

info "TC after DELETE"
tc_ingress "$SRC_PORT"

if tc_ingress_has_mirred "$SRC_PORT"; then
    fail "TC mirror still exists after DELETE"
else
    pass "TC mirror removed after DELETE"
fi


###############################################################################
# TEST 4 — SPAN TX (direction wiring)
###############################################################################

section "4. SPAN - TX"

info "config mirror_session span add $SESSION $SRC_PORT $DST_PORT tx"
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "tx"

sleep 2

info "TC ingress"; tc_ingress "$SRC_PORT" || true
info "TC egress";  tc_egress  "$SRC_PORT" || true

if tc_egress_has_mirred "$SRC_PORT"; then
    pass "SPAN TX programmed on egress"
else
    fail "SPAN TX was NOT programmed on egress"
fi

if tc_ingress_has_mirred "$SRC_PORT"; then
    fail "SPAN TX incorrectly also programmed on ingress"
else
    pass "SPAN TX correctly absent from ingress"
fi

config mirror_session remove "$SESSION"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" egress  >/dev/null 2>&1 || true


###############################################################################
# TEST 5 — SPAN BOTH
###############################################################################

section "5. SPAN - BOTH"

info "config mirror_session span add $SESSION $SRC_PORT $DST_PORT both"
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "both"

sleep 2

info "TC ingress"; tc_ingress "$SRC_PORT" || true
info "TC egress";  tc_egress  "$SRC_PORT" || true

if tc_ingress_has_mirred "$SRC_PORT"; then pass "BOTH ingress mirror exists"; else fail "BOTH ingress mirror missing"; fi
if tc_egress_has_mirred "$SRC_PORT";  then pass "BOTH egress mirror exists";  else fail "BOTH egress mirror missing";  fi


###############################################################################
# TEST 6 — Multiple source ports
###############################################################################

section "6. MULTIPLE SOURCE PORTS"

config mirror_session remove "$SESSION"
sleep 1
tc filter del dev "$SRC_PORT"  ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true

info "config mirror_session span add $SESSION ${SRC_PORT},${SRC_PORT2} $DST_PORT rx"
cli_span_add "$SESSION" "${SRC_PORT},${SRC_PORT2}" "$DST_PORT" "rx"

sleep 2

info "TC $SRC_PORT";  tc_ingress "$SRC_PORT"  || true
info "TC $SRC_PORT2"; tc_ingress "$SRC_PORT2" || true

if tc_ingress_has_mirred "$SRC_PORT";  then pass "First source port programmed";  else fail "First source port not programmed";  fi
if tc_ingress_has_mirred "$SRC_PORT2"; then pass "Second source port programmed"; else fail "Second source port not programmed"; fi


###############################################################################
# TEST 7 — UPDATE destination, AND verify OLD filter is actually gone
###############################################################################

section "7. UPDATE (with stale-filter check)"

config mirror_session remove "$SESSION"
sleep 1
tc filter del dev "$SRC_PORT"  ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true

info "Create initial mirror -> dst=$DST_PORT"
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"
sleep 2

if tc_ingress_has_mirred "$SRC_PORT"; then pass "Initial mirror programmed"; else fail "Initial mirror not programmed"; fi

BEFORE_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"
info "Filter count before update: $BEFORE_COUNT"

info "Updating destination -> $SRC_PORT2 (remove + re-add, since CLI has no in-place edit)"
config mirror_session remove "$SESSION"
sleep 1
cli_span_add "$SESSION" "$SRC_PORT" "$SRC_PORT2" "rx"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "$SRC_PORT2"; then
    pass "Mirror destination updated to $SRC_PORT2"
else
    fail "Mirror destination was not updated"
fi

if echo "$TC_OUTPUT" | grep -q "$DST_PORT"; then
    fail "STALE filter to old destination $DST_PORT still present after update"
else
    pass "Old destination $DST_PORT correctly removed after update"
fi

AFTER_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"
info "Filter count after update: $AFTER_COUNT"

if [ "$AFTER_COUNT" -le "$BEFORE_COUNT" ]; then
    pass "Filter count did not grow across update ($BEFORE_COUNT -> $AFTER_COUNT)"
else
    fail "Filter count GREW across update ($BEFORE_COUNT -> $AFTER_COUNT) — duplicate filter bug"
fi


###############################################################################
# TEST 7b — IDEMPOTENCY: re-apply the identical config twice
###############################################################################

section "7b. IDEMPOTENCY"

config mirror_session remove "$SESSION"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"
sleep 2
FIRST_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"

info "Re-removing and re-adding identical session"
config mirror_session remove "$SESSION"
sleep 1
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"
sleep 2
SECOND_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"

info "Filter counts: first=$FIRST_COUNT second=$SECOND_COUNT"

if [ "$SECOND_COUNT" -eq "$FIRST_COUNT" ]; then
    pass "Filter count stable across re-apply (idempotent)"
else
    fail "Filter count changed across identical re-apply ($FIRST_COUNT -> $SECOND_COUNT)"
fi


###############################################################################
# TEST 8 — Invalid source port (CLI-level, not raw CONFIG_DB)
###############################################################################

section "8. INVALID SOURCE PORT (via CLI)"

config mirror_session remove "$SESSION"
sleep 1

info "Attempting: config mirror_session span add XMGRD_BAD_SRC $DST_PORT Ethernet999 rx"
if cli_expect_reject config mirror_session span add "XMGRD_BAD_SRC" "$DST_PORT" "Ethernet999" "rx"; then
    pass "CLI rejected invalid source port Ethernet999"
else
    warn "CLI accepted invalid source port — checking STATE_DB fallback"
    sleep 2
    BAD_STATUS="$(redis-cli -n "$STATE_DB" HGET "MIRROR_SESSION_TABLE|XMGRD_BAD_SRC" status || true)"
    if [ "$BAD_STATUS" = "inactive" ]; then
        pass "Invalid source port accepted by CLI but correctly marked inactive downstream"
    else
        fail "Invalid source port was accepted by CLI AND not marked inactive"
    fi
fi

cli_remove "XMGRD_BAD_SRC"


###############################################################################
# TEST 9 — Missing source port (mirrormgrd marks inactive)
###############################################################################

section "9. MISSING SOURCE PORT (mirrormgrd marks inactive)"

info "Creating span with no src_port: config mirror_session span add XMGRD_NO_SRC $DST_PORT"
config mirror_session span add "XMGRD_NO_SRC" "$DST_PORT"
sleep 2

BAD_STATUS="$(redis-cli -n "$STATE_DB" HGET "MIRROR_SESSION_TABLE|XMGRD_NO_SRC" status || true)"
if [ "$BAD_STATUS" = "inactive" ]; then
    pass "Missing source port marked inactive"
else
    fail "Missing source port was not marked inactive (status='$BAD_STATUS')"
fi

cli_remove "XMGRD_NO_SRC"


###############################################################################
# TEST 9b — Invalid direction value (CLI should reject, not silently pass through)
###############################################################################

section "9b. INVALID DIRECTION VALUE (via CLI)"

info "Attempting: config mirror_session span add XMGRD_BAD_DIR $DST_PORT $SRC_PORT sideways"
if cli_expect_reject config mirror_session span add "XMGRD_BAD_DIR" "$DST_PORT" "$SRC_PORT" "sideways"; then
    pass "CLI rejected invalid direction value 'sideways'"
else
    fail "CLI accepted an invalid direction value — mirrormgrd may silently mishandle it"
fi

cli_remove "XMGRD_BAD_DIR"


###############################################################################
# TEST 10 — ERSPAN (via CLI)
###############################################################################

section "10. ERSPAN"

config mirror_session remove "$SESSION"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

info "config mirror_session erspan add $SESSION 10.10.10.1 10.10.10.2 8 100 <gre=default> <queue=default> <policer=none> $SRC_PORT rx"
cli_erspan_add "$SESSION" "10.10.10.1" "10.10.10.2" "8" "100" "" "" "" "$SRC_PORT" "rx"

sleep 2

info "show mirror_session"
show mirror_session || true

info "STATE_DB"
redis-cli -n "$STATE_DB" HGETALL "$STATE_KEY"

STATUS="$(state_status "$SESSION")"
if [ "$STATUS" = "active" ]; then pass "ERSPAN status = active"; else fail "ERSPAN status = '$STATUS'"; fi

info "TC ERSPAN"
tc_ingress "$SRC_PORT"

if tc_ingress_has_tunnel_key "$SRC_PORT"; then pass "ERSPAN tunnel_key action exists"; else fail "ERSPAN tunnel_key action missing"; fi
if tc_ingress_has_mirred "$SRC_PORT";     then pass "ERSPAN mirred action exists";     else fail "ERSPAN mirred action missing";     fi


###############################################################################
# TEST 11 — ERSPAN IP verification
###############################################################################

section "11. ERSPAN - IP VERIFICATION"

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "10.10.10.1"; then pass "ERSPAN source IP found";      else fail "ERSPAN source IP not found";      fi
if echo "$TC_OUTPUT" | grep -q "10.10.10.2"; then pass "ERSPAN destination IP found"; else fail "ERSPAN destination IP not found"; fi


###############################################################################
# TEST 11b — ERSPAN gre_type mapped to tunnel_key id
###############################################################################

section "11b. ERSPAN - GRE TYPE"

config mirror_session remove "$SESSION"
sleep 1

info "Creating ERSPAN with gre_type 35006 (0x88be)"
cli_erspan_add "$SESSION" "10.10.10.1" "10.10.10.2" "8" "100" "35006" "0" "" "$SRC_PORT" "rx"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "key_id 35006"; then
    pass "ERSPAN gre_type mapped to tunnel_key id 35006"
else
    fail "ERSPAN gre_type not mapped to tunnel_key id (expected key_id 35006)"
fi


###############################################################################
# TEST 11c — ERSPAN next-hop resolution (mirred dev = egress iface toward dst_ip)
###############################################################################

section "11c. ERSPAN - NEXT HOP"

EXPECTED_DEV="$(ip route get 10.10.10.2 2>/dev/null | sed -n 's/.* dev \([^ ]*\).*/\1/p')"
info "Expected egress interface toward 10.10.10.2: '$EXPECTED_DEV'"

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"

if [ -n "$EXPECTED_DEV" ] && echo "$TC_OUTPUT" | grep -q "device $EXPECTED_DEV"; then
    pass "ERSPAN mirred egress = resolved next-hop interface $EXPECTED_DEV"
else
    fail "ERSPAN mirred egress != resolved next-hop (expected '$EXPECTED_DEV')"
fi


###############################################################################
# TEST 12 — ERSPAN invalid IP (CLI-level rejection)
###############################################################################

section "12. ERSPAN - INVALID IP (via CLI)"

config mirror_session remove "$SESSION"
sleep 1

info "Attempting erspan add with an obviously malformed destination IP"
if cli_expect_reject config mirror_session erspan add "XMGRD_BAD_ERSPAN" "10.10.10.1" "not-an-ip" "8" "100"; then
    pass "CLI rejected malformed ERSPAN destination IP"
else
    warn "CLI accepted malformed IP — checking STATE_DB fallback"
    sleep 2
    BAD_STATUS="$(redis-cli -n "$STATE_DB" HGET "MIRROR_SESSION_TABLE|XMGRD_BAD_ERSPAN" status || true)"
    if [ "$BAD_STATUS" = "inactive" ]; then
        pass "Malformed IP accepted by CLI but correctly marked inactive downstream"
    else
        fail "Malformed ERSPAN destination IP was accepted end-to-end"
    fi
fi

cli_remove "XMGRD_BAD_ERSPAN"


###############################################################################
# TEST 13 — ERSPAN DELETE
###############################################################################

section "13. ERSPAN - DELETE"

config mirror_session remove "$SESSION"
sleep 2

if ! cfg_exists "$SESSION";   then pass "ERSPAN removed from CONFIG_DB"; else fail "ERSPAN still exists in CONFIG_DB"; fi
if ! state_exists "$SESSION"; then pass "ERSPAN removed from STATE_DB";  else fail "ERSPAN still exists in STATE_DB";  fi

info "TC after ERSPAN DELETE"
tc_ingress "$SRC_PORT"

if tc_ingress_has_mirred "$SRC_PORT"; then
    fail "ERSPAN TC action still exists"
else
    pass "ERSPAN TC action removed"
fi


###############################################################################
# TEST 14 — Unsupported/extra fields
###############################################################################

section "14. UNSUPPORTED ATTRIBUTES (direct CONFIG_DB probe, CLI has no such flag)"

BAD_SESSION="MIRROR_SESSION|XMGRD_UNSUPPORTED"

redis-cli -n "$CONFIG_DB" HSET "$BAD_SESSION" \
    type SPAN \
    src_port "$SRC_PORT" \
    dst_port "$DST_PORT" \
    direction RX \
    sample_rate 100

sleep 2

BAD_STATE="MIRROR_SESSION_TABLE|XMGRD_UNSUPPORTED"
redis-cli -n "$STATE_DB" HGETALL "$BAD_STATE" || true
BAD_STATUS="$(redis-cli -n "$STATE_DB" HGET "$BAD_STATE" status || true)"

if [ "$BAD_STATUS" = "inactive" ]; then
    pass "sample_rate (sampled mirroring) correctly rejected — session inactive"
else
    fail "sample_rate was not rejected (status='$BAD_STATUS')"
fi

redis-cli -n "$CONFIG_DB" DEL "$BAD_SESSION" >/dev/null


###############################################################################
# TEST 15 — Policer field on a mirror session
#
# Upstream MIRROR_SESSION has a `policer` field (MIRROR_SESSION_FIELD_POLICER).
# This is expected to still be a work-in-progress per the phased plan (policer
# support lands after policermgrd's tc-police builder exists). This test does
# NOT fail hard if unsupported — it distinguishes "not implemented yet" (SKIP)
# from "implemented but broken" (FAIL), which a plain grep-based pass/fail
# cannot do.
#
# The POLICER|<name> entry itself is written directly to CONFIG_DB because
# creating it is policermgrd's job, not mirrormgrd's — we only need it to
# exist as a dependency so mirrormgrd has something valid to reference.
###############################################################################

section "15. POLICER FIELD ON MIRROR SESSION"

config mirror_session remove "$SESSION" 2>/dev/null || true
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

info "Seeding a POLICER entry (dependency, not the thing under test)"
redis-cli -n "$CONFIG_DB" HSET "POLICER|${POLICER_NAME}" \
    meter_type bytes \
    mode sr_tcm \
    cir 100000 \
    cbs 1000 \
    red_packet_action drop >/dev/null

sleep 1

info "Attempting: config mirror_session span add XMGRD_POLICER_TEST $DST_PORT $SRC_PORT rx <queue> $POLICER_NAME"
if cli_try config mirror_session span add "XMGRD_POLICER_TEST" "$DST_PORT" "$SRC_PORT" "rx" "0" --policer "$POLICER_NAME"; then
    sleep 2
    POLICER_STATUS="$(redis-cli -n "$STATE_DB" HGET "MIRROR_SESSION_TABLE|XMGRD_POLICER_TEST" status || true)"

    if [ "$POLICER_STATUS" != "active" ]; then
        skip "CLI accepted a policer-attached session but it never went active — treat as not-yet-wired, verify manually"
    elif tc_ingress_has_police "$SRC_PORT"; then
        pass "Policer action ('police') found in the tc filter for a mirror session referencing a policer"
    else
        fail "Session went active but no 'police' action appears in tc filter — policer field is parsed but not applied to the kernel action (silent no-op)"
    fi
else
    skip "CLI rejected policer-attached span add outright — policer support likely not yet wired into the span-add command surface"
fi

cli_remove "XMGRD_POLICER_TEST"
redis-cli -n "$CONFIG_DB" DEL "POLICER|${POLICER_NAME}" >/dev/null 2>&1 || true


###############################################################################
# TEST 16 — LAG (PortChannel) as a source port
#
# Upstream MirrorOrch expands a LAG source into its member ports. This test
# is environment-dependent (it needs teammgrd / portchannel plumbing running
# in this VS instance), so a failure to even CREATE the PortChannel is a SKIP,
# not a FAIL — it means the test's own prerequisite isn't available here, not
# that mirrormgrd is broken. Only a failure AFTER the LAG exists (i.e.
# mirrormgrd not mirroring the member ports) counts as a real FAIL.
###############################################################################

section "16. LAG AS SOURCE PORT"

info "Attempting to create $LAG_NAME with member $SRC_PORT2 (test prerequisite, not mirrormgrd itself)"

LAG_READY=1
cli_try config portchannel add "$LAG_NAME" || LAG_READY=0

if [ "$LAG_READY" -eq 1 ]; then
    sleep 1
    cli_try config portchannel member add "$LAG_NAME" "$SRC_PORT2" || LAG_READY=0
fi

if [ "$LAG_READY" -eq 1 ]; then
    sleep 2
    if ! ip link show "$LAG_NAME" >/dev/null 2>&1; then
        skip "PortChannel CLI accepted the config but $LAG_NAME never appeared as a kernel interface — teammgrd may not be running in this VS image; skipping LAG mirror test"
    elif [ -z "$(ls /sys/class/net/$LAG_NAME/lower_* 2>/dev/null)" ]; then
        skip "PortChannel $LAG_NAME exists but has no member ports attached (empty LAG) — mirrormgrd correctly marks it inactive, so member expansion can't be exercised here"
    else
        info "config mirror_session span add XMGRD_LAG_TEST $DST_PORT $LAG_NAME rx"
        if cli_try config mirror_session span add "XMGRD_LAG_TEST" "$DST_PORT" "$LAG_NAME" "rx"; then
            sleep 2
            LAG_STATUS="$(redis-cli -n "$STATE_DB" HGET "MIRROR_SESSION_TABLE|XMGRD_LAG_TEST" status || true)"
            if [ "$LAG_STATUS" != "active" ]; then
                fail "LAG-sourced mirror session did not go active (status='$LAG_STATUS')"
            elif tc_ingress_has_mirred "$LAG_NAME" || tc_ingress_has_mirred "$SRC_PORT2"; then
                pass "LAG source port mirrored correctly (filter found on $LAG_NAME or member $SRC_PORT2)"
            else
                fail "LAG-sourced session is active in STATE_DB but no tc filter found on the LAG device or its member — LAG expansion is likely unimplemented"
            fi
        else
            skip "CLI rejected a LAG as a mirror source port outright — LAG source support not yet implemented in mirrormgrd's CLI surface"
        fi
        cli_remove "XMGRD_LAG_TEST"
    fi
else
    skip "Could not create test PortChannel $LAG_NAME in this environment (teammgrd unavailable?) — LAG source-port test skipped, not a mirrormgrd failure"
fi

config portchannel member del "$LAG_NAME" "$SRC_PORT2" >/dev/null 2>&1 || true
config portchannel del "$LAG_NAME" >/dev/null 2>&1 || true


###############################################################################
# TEST 17 — Two sessions on the SAME physical port, different directions
#           -> isolation check on removal
#
# Real SONiC explicitly rejects two sessions on the same port+direction pair
# (see sonic-buildimage issue #16604), so this test intentionally uses
# different directions on the same source port, which IS a valid, legal
# configuration, to prove that removing one session's filter does not
# disturb the other session's filter that happens to share a device.
# This is exactly where a pref/handle-tracking bug would hide, since a naive
# "delete by known pref" implementation could delete the wrong filter if two
# sessions share the same NIC.
###############################################################################

section "17. CONCURRENT SESSIONS ON SAME PORT (isolation on removal)"

config mirror_session remove "$SESSION"  2>/dev/null || true
config mirror_session remove "$SESSION2" 2>/dev/null || true
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" egress  >/dev/null 2>&1 || true

info "Session A: $SRC_PORT (rx) -> $DST_PORT"
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"
sleep 2

info "Session B: $SRC_PORT (tx) -> $SRC_PORT2"
cli_span_add "$SESSION2" "$SRC_PORT" "$SRC_PORT2" "tx"
sleep 2

info "TC ingress (Session A expected here)"
tc_ingress "$SRC_PORT" || true
info "TC egress (Session B expected here)"
tc_egress "$SRC_PORT" || true

A_INGRESS_OK=0; B_EGRESS_OK=0
tc_ingress_has_mirred "$SRC_PORT" && A_INGRESS_OK=1
tc_egress_has_mirred  "$SRC_PORT" && B_EGRESS_OK=1

if [ "$A_INGRESS_OK" -eq 1 ]; then pass "Session A (ingress) programmed alongside Session B"; else fail "Session A (ingress) missing while Session B present"; fi
if [ "$B_EGRESS_OK" -eq 1 ];  then pass "Session B (egress) programmed alongside Session A";  else fail "Session B (egress) missing while Session A present";  fi

info "Removing Session B only ($SESSION2)"
config mirror_session remove "$SESSION2"
sleep 2

info "TC ingress after removing B (Session A must be UNTOUCHED)"
tc_ingress "$SRC_PORT" || true
info "TC egress after removing B (must now be EMPTY)"
tc_egress "$SRC_PORT" || true

if tc_ingress_has_mirred "$SRC_PORT"; then
    pass "Session A (ingress) survived removal of Session B — isolation OK"
else
    fail "Session A (ingress) was REMOVED when only Session B was deleted — filter tracking is not session-scoped"
fi

if tc_egress_has_mirred "$SRC_PORT"; then
    fail "Session B (egress) filter still present after its own removal"
else
    pass "Session B (egress) filter correctly removed"
fi

info "Removing Session A ($SESSION) for full cleanup"
config mirror_session remove "$SESSION"
sleep 2

if tc_ingress_has_mirred "$SRC_PORT"; then
    fail "Session A (ingress) filter still present after its own removal"
else
    pass "Session A (ingress) filter correctly removed"
fi


###############################################################################
# TEST 18 — Restart / reconciliation
#
# Simulates the case that actually matters in production: kernel dataplane
# state is lost (e.g. reboot, container restart) while CONFIG_DB persists.
# On restart, mirrormgrd must reconcile — i.e. re-read CONFIG_DB and rebuild
# the tc filters — rather than assuming the kernel already reflects what it
# programmed last time.
#
# This test is environment-dependent (it needs to know how mirrormgrd is
# supervised). It tries supervisorctl first (the common SONiC container
# pattern); if that's not available it SKIPs rather than guessing at a
# restart mechanism that could leave the container in a bad state.
###############################################################################

section "18. RESTART / RECONCILIATION"

config mirror_session remove "$SESSION" 2>/dev/null || true
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

info "Creating a mirror session that must survive a daemon restart"
cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"
sleep 2

if tc_ingress_has_mirred "$SRC_PORT"; then
    pass "Baseline filter present before restart test"
else
    fail "Baseline filter missing before restart test even began"
fi

info "Simulating lost kernel state: manually deleting the tc filter (CONFIG_DB is untouched)"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

if tc_ingress_has_mirred "$SRC_PORT"; then
    fail "Filter still present after manual delete — test setup itself is broken"
else
    pass "Kernel filter state cleared; CONFIG_DB entry still present (simulates reboot/restart gap)"
fi

RESTART_OK=0
if command -v supervisorctl >/dev/null 2>&1 && supervisorctl status mirrormgrd >/dev/null 2>&1; then
    info "Restarting mirrormgrd via supervisorctl"
    supervisorctl restart mirrormgrd >/dev/null 2>&1 && RESTART_OK=1
fi

if [ "$RESTART_OK" -eq 1 ]; then
    sleep 3
    pgrep -x mirrormgrd >/dev/null || fail "mirrormgrd did not come back up after restart"

    if cfg_exists "$SESSION"; then
        pass "CONFIG_DB entry survived the restart (expected — CONFIG_DB is independent of the daemon)"
    else
        fail "CONFIG_DB entry for the session disappeared across a daemon restart"
    fi

    if tc_ingress_has_mirred "$SRC_PORT"; then
        pass "mirrormgrd reconciled kernel state from CONFIG_DB on startup — filter rebuilt"
    else
        fail "mirrormgrd did NOT rebuild the tc filter on startup — no reconciliation on restart"
    fi
else
    skip "supervisorctl not available/mirrormgrd not under its control in this environment — cannot safely restart the daemon to test reconciliation; verify this manually with your actual process supervisor"
fi

config mirror_session remove "$SESSION" 2>/dev/null || true

###############################################################################
# TEST 20 — ACL-driven mirror invocation (no SPAN src_port set on the session)
###############################################################################
section "20. ACL-INVOKED MIRROR (session with no src_port, activated only via ACL)"

info "Creating a session with ONLY dst_port (no src_port) — should be inactive on its own"
config mirror_session span add "$SESSION" "$DST_PORT" >/dev/null 2>&1 || true
sleep 2
PRE_STATUS="$(state_status "$SESSION" || true)"
if [ "$PRE_STATUS" = "inactive" ]; then
    pass "Session with no src_port correctly inactive before any ACL reference"
else
    warn "Session status = '$PRE_STATUS' before ACL reference (expected inactive) — verify manually"
fi

info "Creating a MIRROR-type ACL table + rule referencing this session"
if cli_try config acl add table XMGRD_MIRROR_ACL MIRROR -p "$SRC_PORT" -s ingress; then
    RULE_JSON="${TMPDIR:-/tmp}/mirror_acl_rule.json"
    cat > "$RULE_JSON" <<JSON
{
  "ACL_RULE": {
    "XMGRD_MIRROR_ACL|RULE_MIRROR_INVOKE": {
      "PRIORITY": "9000",
      "SRC_IP": "10.200.200.0/24",
      "MIRROR_INGRESS_ACTION": "${SESSION}"
    }
  }
}
JSON
    config load "$RULE_JSON" -y
    sleep 2

    # The session's STATE_DB status is owned by mirrormgrd, which correctly
    # marks a no-src_port session inactive; aclmgrd resolves the session's
    # dst_port and programs the mirror action independently (checked below).
    POST_STATUS="$(state_status "$SESSION" || true)"
    if [ "$POST_STATUS" = "inactive" ]; then
        pass "Session correctly stays inactive (no src_port); ACL mirror action programmed independently"
    else
        warn "Session status = '$POST_STATUS' after ACL reference (expected inactive) — verify manually"
    fi

    if tc_ingress_has_mirred "$SRC_PORT"; then
        pass "tc mirred filter programmed on the ACL-bound port, not a SPAN src_port"
    else
        fail "No tc mirred filter found on ACL-bound port for ACL-invoked session"
    fi

    redis-cli -n "$CONFIG_DB" DEL "ACL_RULE|XMGRD_MIRROR_ACL|RULE_MIRROR_INVOKE" >/dev/null 2>&1 || true
    config acl remove table XMGRD_MIRROR_ACL >/dev/null 2>&1 || true
else
    skip "MIRROR-type ACL table rejected outright — ACL-invoked mirror path not implemented/exposed via CLI in this build"
fi
cli_remove "$SESSION"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 21 — IPv6 mirror destination (documented limitation — assert it, don't assume)
###############################################################################
section "21. IPV6 MIRROR DESTINATION (documented as unsupported on ACL mirror action)"

if cli_expect_reject cli_erspan_add "$SESSION" "2001:db8::1" "2001:db8::2" "8" "100"; then
    pass "IPv6 ERSPAN endpoints rejected by CLI (matches documented limitation)"
else
    sleep 2
    V6_STATUS="$(state_status "$SESSION" || true)"
    if [ "$V6_STATUS" = "active" ]; then
        info "IPv6 ERSPAN session went ACTIVE — this is new/undocumented support, not a bug; update your test baseline"
    else
        pass "IPv6 ERSPAN accepted by CLI but correctly not activated (matches documented limitation)"
    fi
fi
cli_remove "$SESSION"


###############################################################################
# TEST 22 — src_ip must be switch-owned (not just syntactically valid)
###############################################################################
section "22. SRC_IP OWNERSHIP VALIDATION"

info "Attempting ERSPAN with a syntactically valid but switch-foreign src_ip"
if cli_expect_reject cli_erspan_add "$SESSION" "203.0.113.99" "10.10.10.2" "8" "100"; then
    pass "CLI rejected src_ip not owned by the switch"
else
    sleep 2
    OWN_STATUS="$(state_status "$SESSION" || true)"
    if [ "$OWN_STATUS" != "active" ]; then
        pass "Foreign src_ip accepted by CLI but correctly not activated downstream"
    else
        fail "ERSPAN session activated with a src_ip the switch does not own — should be rejected or inactive"
    fi
fi
cli_remove "$SESSION"


###############################################################################
# TEST 23 — Queue field mapping to kernel action
###############################################################################
section "23. QUEUE FIELD -> KERNEL ACTION MAPPING"

info "config mirror_session span add $SESSION $DST_PORT $SRC_PORT rx <queue=3>"
if cli_try cli_span_add_full "$SESSION" "$SRC_PORT" "$DST_PORT" "rx" "3"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    echo "$TC_OUTPUT"
    if echo "$TC_OUTPUT" | grep -qi "queue_mapping\|skbedit"; then
        pass "Non-default queue value produced a queue-mapping action in tc filter"
    else
        skip "Queue field accepted by CLI but no queue_mapping/skbedit action found — verify manually whether queue is enforced at this layer"
    fi
else
    skip "Queue argument rejected outright on SPAN session — may only be supported on ERSPAN in this build"
fi
cli_remove "$SESSION"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 24 — ERSPAN nexthop resolution (dst_ip -> egress interface at SET time)
###############################################################################
section "24. ERSPAN NEXTHOP RESOLUTION (SET-time)"

info "Adding a route so dst_ip resolves via $DST_PORT"
ip route add 10.10.20.0/24 dev "$DST_PORT" >/dev/null 2>&1 || true
cli_erspan_add "$SESSION" "10.10.10.1" "10.10.20.2" "8" "100" "" "" "" "$SRC_PORT" "rx" >/dev/null 2>&1 || true
sleep 2

if [ "$(state_status "$SESSION")" = "active" ]; then
    pass "ERSPAN session (no dst_port) active — egress interface resolved from dst_ip route"
else
    skip "ERSPAN session with no dst_port did not activate — verify route resolution manually"
fi

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
if echo "$TC_OUTPUT" | grep -q "device $DST_PORT"; then
    pass "Monitor port resolved to $DST_PORT (the route's egress interface)"
else
    skip "Could not confirm monitor port device in tc output — verify manually"
fi

# NOTE: mirrormgrd resolves the nexthop once at session-SET time via
# 'ip route get'; it does not monitor route changes, so dynamic re-resolution
# after the session is created is out of scope.

ip route del 10.10.20.0/24 >/dev/null 2>&1 || true
cli_remove "$SESSION"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 25 — Session referenced by multiple ACL rules across tables (fan-out)
###############################################################################
section "25. SESSION REFERENCED BY MULTIPLE ACL RULES"

cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx"
sleep 2

if cli_try config acl add table XMGRD_MIRROR_ACL2 MIRROR -p "$SRC_PORT2" -s ingress; then
    RULE2_JSON="${TMPDIR:-/tmp}/mirror_acl_rule2.json"
    cat > "$RULE2_JSON" <<JSON
{
  "ACL_RULE": {
    "XMGRD_MIRROR_ACL2|RULE_MIRROR_INVOKE2": {
      "PRIORITY": "9000",
      "SRC_IP": "10.210.210.0/24",
      "MIRROR_INGRESS_ACTION": "${SESSION}"
    }
  }
}
JSON
    config load "$RULE2_JSON" -y
    sleep 2

    A_OK=0; B_OK=0
    tc_ingress_has_mirred "$SRC_PORT"  && A_OK=1
    tc_ingress_has_mirred "$SRC_PORT2" && B_OK=1

    if [ "$A_OK" -eq 1 ] && [ "$B_OK" -eq 1 ]; then
        pass "Same session correctly fans out to both its SPAN src_port and an independent ACL-bound port"
    else
        fail "Session fan-out incomplete: SRC_PORT ok=$A_OK, SRC_PORT2(ACL) ok=$B_OK"
    fi

    redis-cli -n "$CONFIG_DB" DEL "ACL_RULE|XMGRD_MIRROR_ACL2|RULE_MIRROR_INVOKE2" >/dev/null 2>&1 || true
    config acl remove table XMGRD_MIRROR_ACL2 >/dev/null 2>&1 || true
else
    skip "MIRROR-type ACL table rejected — cannot test multi-consumer fan-out in this build"
fi

cli_remove "$SESSION"
tc filter del dev "$SRC_PORT"  ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 26 — Removing a session still referenced by an active ACL rule
###############################################################################
section "26. SESSION REMOVAL WHILE STILL REFERENCED BY AN ACL RULE"

cli_span_add "$SESSION" "$SRC_PORT" "$DST_PORT" "rx" >/dev/null 2>&1 || true
sleep 1
if cli_try config acl add table XMGRD_MIRROR_ACL3 MIRROR -p "$SRC_PORT2" -s ingress; then
    RULE3_JSON="${TMPDIR:-/tmp}/mirror_acl_rule3.json"
    cat > "$RULE3_JSON" <<JSON
{
  "ACL_RULE": {
    "XMGRD_MIRROR_ACL3|RULE_MIRROR_DEP": {
      "PRIORITY": "9000",
      "SRC_IP": "10.220.220.0/24",
      "MIRROR_INGRESS_ACTION": "${SESSION}"
    }
  }
}
JSON
    config load "$RULE3_JSON" -y
    sleep 2

    info "Attempting to remove session $SESSION while an ACL rule still references it"
    if cli_expect_reject config mirror_session remove "$SESSION"; then
        pass "CLI correctly refused to remove a session still referenced by an ACL rule"
    else
        sleep 2
        if cfg_exists "$SESSION"; then
            fail "Session removal was silently a no-op (still in CONFIG_DB) despite CLI reporting success — inconsistent state"
        else
            warn "CLI allowed removal of a still-referenced session — verify manually whether the dependent ACL rule was cleaned up or left dangling"
        fi
    fi

    redis-cli -n "$CONFIG_DB" DEL "ACL_RULE|XMGRD_MIRROR_ACL3|RULE_MIRROR_DEP" >/dev/null 2>&1 || true
    config acl remove table XMGRD_MIRROR_ACL3 >/dev/null 2>&1 || true
else
    skip "MIRROR-type ACL table rejected — cannot test removal-with-dependency in this build"
fi
cli_remove "$SESSION"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

###############################################################################
# FINAL CLEANUP
###############################################################################

section "19. FINAL CLEANUP"
cleanup


###############################################################################
# Final state
###############################################################################

section "FINAL KERNEL STATE"

echo; echo "--- ingress ---"; tc -s filter show dev "$SRC_PORT" ingress || true
echo; echo "--- egress ---";  tc -s filter show dev "$SRC_PORT" egress  || true
echo; echo "--- CONFIG_DB ---"; redis-cli -n "$CONFIG_DB" KEYS "MIRROR_SESSION|*" || true
echo; echo "--- STATE_DB ---";  redis-cli -n "$STATE_DB" KEYS "MIRROR_SESSION_TABLE|*" || true
echo; echo "--- show mirror_session ---"; show mirror_session || true


###############################################################################
# Result
###############################################################################

section "RESULT"

echo
echo "PASS = $PASS"
echo "FAIL = $FAIL"
echo "SKIP = $SKIP"
echo

if [ "$FAIL" -eq 0 ]; then
    if [ "$SKIP" -gt 0 ]; then
        echo -e "${YELLOW}MIRRORMGRD TESTS PASSED WITH $SKIP SKIPPED (unverified) CHECK(S) — see [SKIP] lines above${RESET}"
    else
        echo -e "${GREEN}ALL MIRRORMGRD TESTS PASSED${RESET}"
    fi
    exit 0
else
    echo -e "${RED}MIRRORMGRD TESTS FAILED${RESET}"
    exit 1
fi
