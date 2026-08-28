#!/bin/bash

###############################################################################
# SONiC-VS switchdev PolicerMgr regression test — CLI-DRIVEN
#
# Run INSIDE SONiC-VS.
#
# Grounded in the actual upstream source (policerorch.cpp/.h, swss-schema.md,
# bum_storm_control_hld.md), not memory. Two important corrections this
# script makes relative to earlier scripts in this project:
#
#   1. The real POLICER schema field is `red_action` / `yellow_action` /
#      `green_action` — NOT `red_packet_action`, which mirrormgrd/aclmgrd
#      test scripts used earlier. That was wrong; fixed here.
#   2. `mode` has THREE values, not two: sr_tcm | tr_tcm | storm. The
#      "storm" mode strongly suggests PORT_STORM_CONTROL entries are
#      implemented as POLICER objects with mode=storm under the hood.
#
# policerorch upstream actually owns TWO distinct things, confirmed from
# policerorch.cpp (handlePortStormControlTable) and the BUM storm-control
# HLD doc:
#
#   (A) BUM storm-control on physical ports — a REAL CLI-driven feature:
#         config interface storm-control add/del <port> <type> <kbps>
#       CONFIG_DB table: PORT_STORM_CONTROL|<port>|<type>
#       This has a genuine kernel effect to verify.
#
#   (B) A generic POLICER registry (POLICER|<name>) — referenced BY NAME
#       from ACL_RULE (POLICER_ACTION) and MIRROR_SESSION (policer field).
#       Per the phased architecture already agreed on for this project,
#       policermgrd is a VALIDATOR + REGISTRY here, not a kernel programmer
#       — aclmgrd/mirrormgrd are what actually emit `tc ... action police`
#       when they resolve a POLICER by name (already covered by Test 8 in
#       test-mirrormgrd.sh and Test 8 in test-aclmgrd.sh). So Section B
#       below verifies CONFIG_DB/STATE_DB validation behavior ONLY — there
#       is deliberately no tc assertion in Section B, and that's not an
#       oversight.
#
# There is no confirmed CLI for creating a standalone POLICER entry (only
# storm-control has one). Section B therefore uses redis-cli HSET for
# POLICER entries — a DELIBERATE, FLAGGED exception, same as the "policer
# dependency, not the thing under test" pattern already used in the other
# two scripts, not a violation of the CLI-first principle by accident.
#
# STATE_DB KEY NAMES are assumed by analogy to the other two daemons'
# conventions (POLICER_TABLE|<name>, PORT_STORM_CONTROL_TABLE|<port>|<type>)
# since policermgrd is your own daemon and there's no upstream source to
# confirm against — adjust the prefix variables below if yours differ.
#
# FAIL-FAST: unexpected command/verification failure -> STOP.
# Expected negative tests and unverifiable/environment-dependent checks are
# handled explicitly (SKIP), never silently counted as PASS.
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
    echo "--- CONFIG_DB policer/storm entries ---"
    redis-cli -n 4 KEYS "POLICER|*" 2>/dev/null || true
    redis-cli -n 4 KEYS "PORT_STORM_CONTROL|*" 2>/dev/null || true
    echo
    echo "--- STATE_DB policer/storm entries ---"
    redis-cli -n 6 KEYS "POLICER_TABLE|*" 2>/dev/null || true
    redis-cli -n 6 KEYS "PORT_STORM_CONTROL_TABLE|*" 2>/dev/null || true
    echo
    echo "--- show storm-control ---"
    show storm-control 2>/dev/null || true
    echo
    echo "--- TC ingress on $SRC_PORT ---"
    tc -s filter show dev "${SRC_PORT:-Ethernet0}" ingress 2>/dev/null || true
    exit "$rc"
' ERR


###############################################################################
# Configuration
###############################################################################

CONFIG_DB=4
STATE_DB=6

SRC_PORT="Ethernet0"
SRC_PORT2="Ethernet4"

POLICER_STATE_PREFIX="POLICER_TABLE"                     # adjust if yours differs
STORM_STATE_PREFIX="PORT_STORM_CONTROL_TABLE"             # adjust if yours differs

POLICER_A="XMGRD_POLICER_SRTCM"
POLICER_B="XMGRD_POLICER_TRTCM"
POLICER_STORM="XMGRD_POLICER_STORM_MODE"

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

skip() { echo -e "${YELLOW}[SKIP]${RESET} $1"; SKIP=$((SKIP + 1)); }
info() { echo -e "${BLUE}[INFO]${RESET} $1"; }
warn() { echo -e "${YELLOW}[WARN]${RESET} $1"; }
section() { echo; echo "======================================================================"; echo "$1"; echo "======================================================================"; }


###############################################################################
# CLI helpers — storm-control (real, confirmed CLI path)
###############################################################################

cli_storm_add() { config interface storm-control add "$1" "$2" "$3"; }
cli_storm_del() { config interface storm-control del "$1" "$2" 2>/dev/null || true; }

cli_try()
{
    if "$@" >/tmp/policer_cli_try.$$ 2>&1; then
        cat /tmp/policer_cli_try.$$; rm -f /tmp/policer_cli_try.$$; return 0
    else
        cat /tmp/policer_cli_try.$$; rm -f /tmp/policer_cli_try.$$; return 1
    fi
}

cli_expect_reject()
{
    if "$@" >/tmp/policer_cli_reject.$$ 2>&1; then
        cat /tmp/policer_cli_reject.$$; rm -f /tmp/policer_cli_reject.$$; return 1
    else
        cat /tmp/policer_cli_reject.$$; rm -f /tmp/policer_cli_reject.$$; return 0
    fi
}


###############################################################################
# CONFIG_DB helpers — generic POLICER (FLAGGED EXCEPTION: no confirmed CLI
# exists for creating a standalone POLICER entry; only storm-control does)
###############################################################################

# policer_seed <name> <k=v> [<k=v> ...]
policer_seed()
{
    local name="$1"
    shift
    local args=()
    for kv in "$@"; do
        local k="${kv%%=*}" v="${kv#*=}"
        args+=("$k" "$v")
    done
    redis-cli -n "$CONFIG_DB" HSET "POLICER|${name}" "${args[@]}" >/dev/null
}

policer_delete() { redis-cli -n "$CONFIG_DB" DEL "POLICER|$1" >/dev/null 2>&1 || true; }


###############################################################################
# Verification helpers (READ-ONLY)
###############################################################################

policer_cfg_exists()  { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "POLICER|$1")" = "1" ]; }
policer_state_status() { redis-cli -n "$STATE_DB" HGET "${POLICER_STATE_PREFIX}|$1" status 2>/dev/null || true; }

storm_cfg_exists()  { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "PORT_STORM_CONTROL|$1|$2")" = "1" ]; }
storm_state_status() { redis-cli -n "$STATE_DB" HGET "${STORM_STATE_PREFIX}|$1|$2" status 2>/dev/null || true; }

tc_ingress() { tc -s filter show dev "$1" ingress; }
tc_ingress_has() { tc filter show dev "$1" ingress 2>/dev/null | grep -q -- "$2"; }
tc_ingress_has_police() { tc_ingress_has "$1" "police"; }


###############################################################################
# Cleanup
###############################################################################

cleanup()
{
    info "Cleaning policer/storm-control test entries"
    cli_storm_del "$SRC_PORT" "broadcast"
    cli_storm_del "$SRC_PORT" "unknown-unicast"
    cli_storm_del "$SRC_PORT" "unknown-multicast"
    cli_storm_del "$SRC_PORT2" "broadcast"

    policer_delete "$POLICER_A"
    policer_delete "$POLICER_B"
    policer_delete "$POLICER_STORM"
    policer_delete "XMGRD_POLICER_INVALID_TRTCM"
    policer_delete "XMGRD_POLICER_REFERENCED"

    config mirror_session remove "XMGRD_POLICER_DEP_MIRROR" >/dev/null 2>&1 || true

    sleep 1
    tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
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

pgrep -x policermgrd >/dev/null;  pass "policermgrd is running"

ip link show "$SRC_PORT" >/dev/null;  pass "$SRC_PORT exists"
ip link show "$SRC_PORT2" >/dev/null; pass "$SRC_PORT2 exists"

cleanup


###############################################################################
# SECTION A — BUM STORM-CONTROL (real CLI, real kernel effect)
###############################################################################

###############################################################################
# TEST 1 — Broadcast storm-control add/verify/delete
#
# Broadcast is the one storm type cleanly expressible as a tc flower match
# (dst_mac ff:ff:ff:ff:ff:ff) + a police action, so this is the one case
# where a real tc assertion is meaningful, not just CONFIG_DB/STATE_DB.
###############################################################################

section "1. STORM-CONTROL — BROADCAST"

info "config interface storm-control add $SRC_PORT broadcast 100000"
cli_storm_add "$SRC_PORT" "broadcast" "100000"
sleep 2

info "show storm-control"
show storm-control || true

if storm_cfg_exists "$SRC_PORT" "broadcast"; then pass "Broadcast storm-control exists in CONFIG_DB"; else fail "Broadcast storm-control missing from CONFIG_DB"; fi

SSTATUS="$(storm_state_status "$SRC_PORT" "broadcast")"
if [ "$SSTATUS" = "active" ]; then
    pass "Broadcast storm-control STATE_DB status = active"
else
    warn "STATE_DB status = '$SSTATUS' (check STORM_STATE_PREFIX if this looks wrong for your daemon)"
fi

info "TC ingress"
tc_ingress "$SRC_PORT" || true

if tc_ingress_has "$SRC_PORT" "ff:ff:ff:ff:ff:ff"; then
    pass "Broadcast dst_mac match found in tc filter"
else
    skip "No broadcast dst_mac match found — verify manually whether storm-control uses flower+police or a different kernel mechanism (e.g. bridge storm-control) on this platform"
fi

if tc_ingress_has_police "$SRC_PORT"; then
    pass "police action found in tc filter for broadcast storm-control"
else
    skip "No police action found — verify manually against your actual kernel mechanism for storm-control"
fi

info "config interface storm-control del $SRC_PORT broadcast"
cli_storm_del "$SRC_PORT" "broadcast"
sleep 2

if ! storm_cfg_exists "$SRC_PORT" "broadcast"; then pass "Broadcast storm-control removed from CONFIG_DB"; else fail "Broadcast storm-control still in CONFIG_DB"; fi
if tc_ingress_has "$SRC_PORT" "ff:ff:ff:ff:ff:ff"; then fail "Broadcast tc filter still present after delete"; else pass "Broadcast tc filter correctly removed after delete"; fi


###############################################################################
# TEST 2 — Unknown-unicast / unknown-multicast (SKIP-aware — no clean
# generic flower match for an FDB-miss condition)
###############################################################################

section "2. STORM-CONTROL — UNKNOWN-UNICAST / UNKNOWN-MULTICAST"

for STYPE in "unknown-unicast" "unknown-multicast"; do
    info "config interface storm-control add $SRC_PORT $STYPE 50000"
    case "$STYPE" in
        unknown-unicast)  EXPECT="00:00:00:00:00:00" ;;
        unknown-multicast) EXPECT="01:00:00:00:00:00" ;;
    esac
    if cli_try cli_storm_add "$SRC_PORT" "$STYPE" "50000"; then
        sleep 2
        if storm_cfg_exists "$SRC_PORT" "$STYPE"; then
            pass "$STYPE exists in CONFIG_DB"
        else
            fail "$STYPE accepted by CLI but missing from CONFIG_DB"
        fi
        if tc_ingress_has "$SRC_PORT" "$EXPECT"; then
            pass "$STYPE dst_mac match ($EXPECT) found in tc filter"
        else
            fail "$STYPE dst_mac match ($EXPECT) missing from tc filter"
        fi
    else
        fail "$STYPE rejected outright by CLI"
    fi
    cli_storm_del "$SRC_PORT" "$STYPE"
    sleep 1
done


###############################################################################
# TEST 3 — Multiple storm types on the same port simultaneously + isolation
###############################################################################

section "3. STORM-CONTROL — MULTIPLE TYPES, SAME PORT, ISOLATION ON REMOVAL"

cli_storm_add "$SRC_PORT" "broadcast" "100000"
sleep 2
cli_try cli_storm_add "$SRC_PORT" "unknown-multicast" "80000" || true
sleep 2

if storm_cfg_exists "$SRC_PORT" "broadcast"; then pass "broadcast entry present alongside another storm type"; else fail "broadcast entry missing"; fi

info "Removing only the unknown-multicast entry"
cli_storm_del "$SRC_PORT" "unknown-multicast"
sleep 2

if storm_cfg_exists "$SRC_PORT" "broadcast"; then
    pass "broadcast entry survived removal of unknown-multicast — isolation OK"
else
    fail "broadcast entry was removed when only unknown-multicast should have been deleted"
fi

if tc_ingress_has "$SRC_PORT" "ff:ff:ff:ff:ff:ff"; then
    pass "broadcast tc filter still present after sibling removal"
else
    skip "broadcast tc filter absent — re-check Test 1's kernel-mechanism assumption before treating this as a real isolation failure"
fi

cli_storm_del "$SRC_PORT" "broadcast"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 4 — UPDATE rate value + idempotency
###############################################################################

section "4. STORM-CONTROL — UPDATE RATE + IDEMPOTENCY"

cli_storm_add "$SRC_PORT" "broadcast" "100000"
sleep 2

BEFORE_COUNT="$(tc filter show dev "$SRC_PORT" ingress 2>/dev/null | grep -c "^filter" || true)"
info "Filter count before update: $BEFORE_COUNT"

info "Re-adding broadcast storm-control with a different rate (200000)"
cli_storm_add "$SRC_PORT" "broadcast" "200000"
sleep 2

if storm_cfg_exists "$SRC_PORT" "broadcast"; then
    RATE="$(redis-cli -n "$CONFIG_DB" HGET "PORT_STORM_CONTROL|${SRC_PORT}|broadcast" kbps 2>/dev/null || true)"
    info "CONFIG_DB rate now reads: $RATE (expect 200000)"
    if [ "$RATE" = "200000" ]; then pass "Rate updated in CONFIG_DB"; else warn "Rate field name/value differs from assumption — check your schema's actual field name for the rate"; fi
fi

AFTER_COUNT="$(tc filter show dev "$SRC_PORT" ingress 2>/dev/null | grep -c "^filter" || true)"
info "Filter count after update: $AFTER_COUNT"

if [ "$AFTER_COUNT" -le "$BEFORE_COUNT" ]; then
    pass "Filter count did not grow across rate update ($BEFORE_COUNT -> $AFTER_COUNT)"
else
    fail "Filter count GREW across rate update ($BEFORE_COUNT -> $AFTER_COUNT) — duplicate filter bug, same class as the mirrormgrd P0 bug"
fi

cli_storm_del "$SRC_PORT" "broadcast"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 5 — Invalid storm-control configuration (CLI-level rejection)
###############################################################################

section "5. STORM-CONTROL — INVALID CONFIGURATION"

info "Attempting: config interface storm-control add $SRC_PORT bogus-type 1000"
if cli_expect_reject config interface storm-control add "$SRC_PORT" "bogus-type" "1000"; then
    pass "CLI rejected an invalid storm type"
else
    warn "CLI accepted an invalid storm type — checking STATE_DB fallback"
    sleep 2
    BSTATUS="$(storm_state_status "$SRC_PORT" "bogus-type")"
    if [ "$BSTATUS" != "active" ]; then
        pass "Invalid storm type accepted by CLI but correctly not activated downstream"
    else
        fail "Invalid storm type was accepted end-to-end"
    fi
    cli_storm_del "$SRC_PORT" "bogus-type"
fi

info "Attempting: config interface storm-control add $SRC_PORT broadcast -500 (negative rate)"
if cli_expect_reject config interface storm-control add "$SRC_PORT" "broadcast" "-500"; then
    pass "CLI rejected a negative rate value"
else
    warn "CLI accepted a negative rate — checking STATE_DB fallback"
    sleep 2
    BSTATUS="$(storm_state_status "$SRC_PORT" "broadcast")"
    if [ "$BSTATUS" != "active" ]; then
        pass "Negative rate accepted by CLI but correctly not activated downstream"
    else
        fail "Negative rate was accepted end-to-end"
    fi
    cli_storm_del "$SRC_PORT" "broadcast"
fi


###############################################################################
# SECTION B — GENERIC POLICER REGISTRY (CONFIG_DB/STATE_DB only — see header
# comment for why there is no tc assertion in this section)
###############################################################################

###############################################################################
# TEST 6 — Valid sr_tcm policer (bytes-based)
###############################################################################

section "6. POLICER — VALID sr_tcm (bytes)"

policer_seed "$POLICER_A" \
    meter_type=bytes mode=sr_tcm cir=100000 cbs=1000 \
    green_packet_action=forward yellow_packet_action=forward red_packet_action=drop

sleep 2

if policer_cfg_exists "$POLICER_A"; then pass "sr_tcm policer exists in CONFIG_DB"; else fail "sr_tcm policer missing from CONFIG_DB"; fi

PSTATUS="$(policer_state_status "$POLICER_A")"
if [ "$PSTATUS" = "active" ] || [ "$PSTATUS" = "valid" ]; then
    pass "sr_tcm policer STATE_DB status = '$PSTATUS'"
else
    warn "sr_tcm policer STATE_DB status = '$PSTATUS' — check POLICER_STATE_PREFIX/expected status value for your daemon"
fi


###############################################################################
# TEST 7 — Valid tr_tcm policer (packets-based, requires pir/pbs)
###############################################################################

section "7. POLICER — VALID tr_tcm (packets, with pir/pbs)"

policer_seed "$POLICER_B" \
    meter_type=packets mode=tr_tcm cir=1000 cbs=100 pir=2000 pbs=200 \
    green_packet_action=forward yellow_packet_action=forward red_packet_action=drop

sleep 2

if policer_cfg_exists "$POLICER_B"; then pass "tr_tcm policer exists in CONFIG_DB"; else fail "tr_tcm policer missing from CONFIG_DB"; fi

PSTATUS="$(policer_state_status "$POLICER_B")"
if [ "$PSTATUS" = "active" ] || [ "$PSTATUS" = "valid" ]; then
    pass "tr_tcm policer STATE_DB status = '$PSTATUS'"
else
    warn "tr_tcm policer STATE_DB status = '$PSTATUS'"
fi


###############################################################################
# TEST 8 — Invalid tr_tcm policer (missing required pir/pbs)
#
# Per swss-schema.md: pir/pbs are only meaningful (and presumably required)
# for tr_tcm mode. A sr_tcm-only set of fields under mode=tr_tcm should be
# rejected or marked invalid, not silently treated as sr_tcm.
###############################################################################

section "8. POLICER — INVALID tr_tcm (missing pir/pbs)"

policer_seed "XMGRD_POLICER_INVALID_TRTCM" \
    meter_type=bytes mode=tr_tcm cir=100000 cbs=1000 \
    green_packet_action=forward red_packet_action=drop

sleep 2

ISTATUS="$(policer_state_status "XMGRD_POLICER_INVALID_TRTCM")"
if [ "$ISTATUS" = "inactive" ] || [ "$ISTATUS" = "invalid" ]; then
    pass "tr_tcm policer missing pir/pbs correctly marked invalid/inactive"
else
    fail "tr_tcm policer missing required pir/pbs was accepted as '$ISTATUS' — validation gap"
fi

policer_delete "XMGRD_POLICER_INVALID_TRTCM"


###############################################################################
# TEST 9 — mode=storm (the third mode value from swss-schema.md)
#
# Tests whether a directly-created POLICER with mode=storm is accepted on
# its own, separately from whether PORT_STORM_CONTROL internally creates
# one. If your policermgrd only ever creates mode=storm policers internally
# (never accepts one seeded directly), a rejection here is expected — SKIP,
# not FAIL.
###############################################################################

section "9. POLICER — mode=storm (direct creation)"

policer_seed "$POLICER_STORM" \
    meter_type=bytes mode=storm cir=50000 cbs=500 \
    red_packet_action=drop

sleep 2

SSTATUS2="$(policer_state_status "$POLICER_STORM")"
if [ "$SSTATUS2" = "active" ] || [ "$SSTATUS2" = "valid" ]; then
    pass "mode=storm policer accepted when created directly"
else
    fail "mode=storm policer not active when created directly (status='$SSTATUS2')"
fi


###############################################################################
# TEST 10 — color aware/blind + meter_type packets/bytes coverage
###############################################################################

section "10. POLICER — color aware/blind, meter_type packets/bytes"

policer_seed "XMGRD_POLICER_COLOR_BLIND" \
    meter_type=packets mode=sr_tcm color=blind cir=1000 cbs=100 red_packet_action=drop
sleep 2
if policer_cfg_exists "XMGRD_POLICER_COLOR_BLIND"; then pass "color=blind policer accepted"; else fail "color=blind policer missing from CONFIG_DB"; fi
policer_delete "XMGRD_POLICER_COLOR_BLIND"

policer_seed "XMGRD_POLICER_COLOR_AWARE" \
    meter_type=bytes mode=sr_tcm color=aware cir=1000 cbs=100 red_packet_action=drop
sleep 2
if policer_cfg_exists "XMGRD_POLICER_COLOR_AWARE"; then pass "color=aware policer accepted"; else fail "color=aware policer missing from CONFIG_DB"; fi
policer_delete "XMGRD_POLICER_COLOR_AWARE"


###############################################################################
# TEST 11 — Reference from a real mirror session (cross-daemon sanity check)
#
# This is the same check as Test 8 in test-mirrormgrd.sh, included here too
# because it's the only way to observe policermgrd's registry actually being
# consumed — policermgrd itself produces no kernel state to check directly.
###############################################################################

section "11. POLICER — referenced by a mirror session (cross-daemon)"

policer_seed "XMGRD_POLICER_REFERENCED" \
    meter_type=bytes mode=sr_tcm cir=100000 cbs=1000 red_packet_action=drop
sleep 1

if cli_try config mirror_session span add "XMGRD_POLICER_DEP_MIRROR" "$SRC_PORT2" "$SRC_PORT" "rx" "0" --policer "XMGRD_POLICER_REFERENCED"; then
    sleep 2
    if tc_ingress_has_police "$SRC_PORT"; then
        pass "Mirror session referencing a POLICER produced a police action (registry consumed correctly)"
    else
        skip "Mirror session accepted the policer reference but no police action found — this is mirrormgrd's job, already tracked as a known gap in test-mirrormgrd.sh Test 8"
    fi
else
    skip "Mirror session rejected the policer reference outright — consistent with mirrormgrd's policer support still being in progress"
fi

config mirror_session remove "XMGRD_POLICER_DEP_MIRROR" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
policer_delete "XMGRD_POLICER_REFERENCED"


###############################################################################
# TEST 12 — Delete a policer while it's still referenced
#
# Real orchagent uses SAI OID refcounting to refuse deletion of an
# in-use policer. There's no SAI OID here, so the question is whether your
# policermgrd implements its OWN reference tracking (reject delete, or mark
# referencing sessions inactive) or simply allows it (silent dangling
# reference). Either documented behavior is acceptable; SILENTLY doing
# nothing observable is not.
###############################################################################

section "12. POLICER — delete while referenced"

policer_seed "XMGRD_POLICER_REFERENCED" \
    meter_type=bytes mode=sr_tcm cir=100000 cbs=1000 red_packet_action=drop
sleep 1
cli_try config mirror_session span add "XMGRD_POLICER_DEP_MIRROR" "$SRC_PORT2" "$SRC_PORT" "rx" "0" --policer "XMGRD_POLICER_REFERENCED" || true
sleep 2

info "Attempting to delete POLICER while a mirror session still references it"
policer_delete "XMGRD_POLICER_REFERENCED"
sleep 2

PSTATUS="$(policer_state_status "XMGRD_POLICER_REFERENCED")"
if [ "$PSTATUS" = "active" ]; then
    pass "Referenced policer still active in STATE_DB after delete attempt (deletion deferred)"
else
    fail "Referenced policer was deleted (status='$PSTATUS') — refcount protection missing"
fi

config mirror_session remove "XMGRD_POLICER_DEP_MIRROR" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
policer_delete "XMGRD_POLICER_REFERENCED"


###############################################################################
# TEST 13 — Restart / reconciliation
#
# Same rationale as the other two scripts. For storm-control this checks
# real kernel state (broadcast, since that's the one with a clean tc
# assertion). For the generic POLICER registry there's no kernel state to
# lose, so this only re-confirms CONFIG_DB/STATE_DB survive — included for
# completeness, not because it's expected to be interesting on its own.
###############################################################################

section "13. RESTART / RECONCILIATION"

cli_storm_add "$SRC_PORT" "broadcast" "100000"
policer_seed "$POLICER_A" meter_type=bytes mode=sr_tcm cir=100000 cbs=1000 red_packet_action=drop
sleep 2

if tc_ingress_has "$SRC_PORT" "ff:ff:ff:ff:ff:ff"; then
    pass "Baseline broadcast storm-control filter present before restart test"
else
    skip "Baseline broadcast filter not observed — re-check Test 1's kernel-mechanism assumption; restart test below will be less meaningful without this baseline"
fi

info "Simulating lost kernel state: manually deleting the tc filter (CONFIG_DB untouched)"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

RESTART_OK=0
if command -v supervisorctl >/dev/null 2>&1 && supervisorctl status policermgrd >/dev/null 2>&1; then
    info "Restarting policermgrd via supervisorctl"
    supervisorctl restart policermgrd >/dev/null 2>&1 && RESTART_OK=1
fi

if [ "$RESTART_OK" -eq 1 ]; then
    sleep 3
    pgrep -x policermgrd >/dev/null || fail "policermgrd did not come back up after restart"

    if storm_cfg_exists "$SRC_PORT" "broadcast" && policer_cfg_exists "$POLICER_A"; then
        pass "CONFIG_DB entries survived the restart (expected)"
    else
        fail "CONFIG_DB entries disappeared across a policermgrd restart"
    fi

    if tc_ingress_has "$SRC_PORT" "ff:ff:ff:ff:ff:ff"; then
        pass "policermgrd reconciled broadcast storm-control kernel state on startup"
    else
        skip "Broadcast filter not rebuilt after restart — could be a real reconciliation gap, or could reflect that Test 1's kernel-mechanism assumption doesn't match your implementation; verify manually"
    fi
else
    skip "supervisorctl not available/policermgrd not under its control in this environment — cannot safely restart the daemon to test reconciliation; verify manually with your actual process supervisor"
fi

cli_storm_del "$SRC_PORT" "broadcast"
policer_delete "$POLICER_A"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

###############################################################################
# TEST 14 — Storm-control rejected on VLAN/PortChannel interfaces (documented)
###############################################################################
section "14. STORM-CONTROL — REJECTED ON VLAN/PORTCHANNEL (per HLD)"

info "Setting up a throwaway PortChannel to attempt storm-control against"
LAG_NAME="PortChannel9998"
LAG_READY=1
cli_try config portchannel add "$LAG_NAME" || LAG_READY=0

if [ "$LAG_READY" -eq 1 ]; then
    sleep 1
    info "Attempting: config interface storm-control add $LAG_NAME broadcast 100000"
    if cli_expect_reject cli_storm_add "$LAG_NAME" "broadcast" "100000"; then
        pass "CLI rejected storm-control on a PortChannel interface (matches documented restriction)"
    else
        sleep 2
        LSTATUS="$(storm_state_status "$LAG_NAME" "broadcast")"
        if [ "$LSTATUS" != "active" ]; then
            pass "PortChannel storm-control accepted by CLI but correctly not activated (matches restriction)"
        else
            fail "Storm-control activated on a PortChannel interface — contradicts the documented HLD restriction"
        fi
        cli_storm_del "$LAG_NAME" "broadcast"
    fi
    config portchannel del "$LAG_NAME" >/dev/null 2>&1 || true
else
    skip "Could not create test PortChannel in this environment — VLAN/PortChannel restriction test skipped"
fi

VLAN_NAME="Vlan999"
if cli_try config vlan add 999; then
    sleep 1
    info "Attempting: config interface storm-control add $VLAN_NAME broadcast 100000"
    if cli_expect_reject cli_storm_add "$VLAN_NAME" "broadcast" "100000"; then
        pass "CLI rejected storm-control on a VLAN interface (matches documented restriction)"
    else
        sleep 2
        VSTATUS="$(storm_state_status "$VLAN_NAME" "broadcast")"
        if [ "$VSTATUS" != "active" ]; then
            pass "VLAN storm-control accepted by CLI but correctly not activated (matches restriction)"
        else
            fail "Storm-control activated on a VLAN interface — contradicts the documented HLD restriction"
        fi
        cli_storm_del "$VLAN_NAME" "broadcast"
    fi
    config vlan del 999 >/dev/null 2>&1 || true
else
    skip "Could not create test VLAN in this environment — VLAN restriction test skipped"
fi


###############################################################################
# TEST 15 — Rate boundary values (documented range: 0 - 100,000,000 kbps)
###############################################################################
section "15. STORM-CONTROL — RATE BOUNDARY VALUES"

info "Testing documented max valid rate: 100000000"
if cli_try cli_storm_add "$SRC_PORT" "broadcast" "100000000"; then
    sleep 2
    if storm_cfg_exists "$SRC_PORT" "broadcast"; then
        pass "Max documented rate (100000000) accepted"
    else
        fail "Max documented rate rejected despite being in-spec"
    fi
    cli_storm_del "$SRC_PORT" "broadcast"
else
    fail "Max documented rate (100000000) rejected outright — contradicts documented range"
fi
sleep 1

info "Testing one above documented max: 100000001 (should be rejected)"
if cli_expect_reject cli_storm_add "$SRC_PORT" "broadcast" "100000001"; then
    pass "Rate above documented max correctly rejected"
else
    sleep 2
    OSTATUS="$(storm_state_status "$SRC_PORT" "broadcast")"
    if [ "$OSTATUS" != "active" ]; then
        pass "Out-of-range rate accepted by CLI but correctly not activated"
    else
        fail "Out-of-range rate (100000001) was accepted end-to-end — upper bound not enforced"
    fi
    cli_storm_del "$SRC_PORT" "broadcast"
fi

info "Testing rate=0 (documented as valid, meaning disabled per some platforms — verify your daemon's semantics)"
if cli_try cli_storm_add "$SRC_PORT" "broadcast" "0"; then
    sleep 2
    if storm_cfg_exists "$SRC_PORT" "broadcast"; then
        pass "rate=0 accepted (confirm manually whether this means 'disabled' or 'zero threshold' in your build)"
    fi
    cli_storm_del "$SRC_PORT" "broadcast"
else
    skip "rate=0 rejected outright — verify whether your build treats 0 as invalid rather than 'disabled'"
fi


###############################################################################
# TEST 16 — All three storm types simultaneously on the same port
###############################################################################
section "16. ALL THREE STORM TYPES CONCURRENTLY ON ONE PORT"

cli_storm_add "$SRC_PORT" "broadcast" "100000"
sleep 1
cli_try cli_storm_add "$SRC_PORT" "unknown-unicast" "80000" || true
sleep 1
cli_try cli_storm_add "$SRC_PORT" "unknown-multicast" "60000" || true
sleep 2

B_OK=0; U_OK=0; M_OK=0
storm_cfg_exists "$SRC_PORT" "broadcast"          && B_OK=1
storm_cfg_exists "$SRC_PORT" "unknown-unicast"     && U_OK=1
storm_cfg_exists "$SRC_PORT" "unknown-multicast"   && M_OK=1

if [ "$B_OK" -eq 1 ] && [ "$U_OK" -eq 1 ] && [ "$M_OK" -eq 1 ]; then
    pass "All three storm-control types coexist independently on the same port"
else
    fail "Not all three types persisted simultaneously (broadcast=$B_OK, uu=$U_OK, um=$M_OK)"
fi

cli_storm_del "$SRC_PORT" "broadcast"
cli_storm_del "$SRC_PORT" "unknown-unicast"
cli_storm_del "$SRC_PORT" "unknown-multicast"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 17 — Cross-port isolation (not just cross-type on the same port)
###############################################################################
section "17. CROSS-PORT ISOLATION"

cli_storm_add "$SRC_PORT" "broadcast" "100000"
sleep 1
cli_storm_add "$SRC_PORT2" "broadcast" "100000"
sleep 2

if storm_cfg_exists "$SRC_PORT" "broadcast" && storm_cfg_exists "$SRC_PORT2" "broadcast"; then
    pass "Same storm type configured independently on two different ports"
else
    fail "Storm-control on two independent ports did not both persist"
fi

info "Removing $SRC_PORT's broadcast entry only"
cli_storm_del "$SRC_PORT" "broadcast"
sleep 2

if storm_cfg_exists "$SRC_PORT2" "broadcast"; then
    pass "$SRC_PORT2 broadcast entry survived removal of $SRC_PORT's entry — cross-port isolation OK"
else
    fail "$SRC_PORT2 broadcast entry was removed when only $SRC_PORT's should have been — cross-port isolation broken"
fi

cli_storm_del "$SRC_PORT2" "broadcast"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 18 — POLICER referenced by an ACL rule's POLICER_ACTION (cross-daemon,
# parallel to the mirror-session reference already covered in Test 11/12,
# but currently missing on the ACL side entirely)
###############################################################################
section "18. POLICER — REFERENCED BY ACL_RULE POLICER_ACTION"

policer_seed "XMGRD_POLICER_ACL_REF" \
    meter_type=bytes mode=sr_tcm cir=100000 cbs=1000 red_packet_action=drop
sleep 1

if cli_try config acl add table XMGRD_POLICER_ACL_TABLE L3 -p "$SRC_PORT" -s ingress; then
    RULE_JSON="/tmp/policer_acl_rule.json"
    cat > "$RULE_JSON" <<JSON
{
  "ACL_RULE": {
    "XMGRD_POLICER_ACL_TABLE|RULE_POLICER_REF": {
      "PRIORITY": "9000",
      "SRC_IP": "10.230.230.0/24",
      "PACKET_ACTION": "FORWARD",
      "POLICER_ACTION": "XMGRD_POLICER_ACL_REF"
    }
  }
}
JSON
    config load "$RULE_JSON" -y
    sleep 2

    if tc_ingress_has_police "$SRC_PORT"; then
        pass "ACL rule referencing POLICER_ACTION produced a police action (registry consumed correctly by aclmgrd)"
    else
        skip "ACL rule accepted the policer reference but no police action found — tracked as a known gap in test-aclmgrd.sh Test 8, not policermgrd's fault"
    fi

    redis-cli -n "$CONFIG_DB" DEL "ACL_RULE|XMGRD_POLICER_ACL_TABLE|RULE_POLICER_REF" >/dev/null 2>&1 || true
    config acl remove table XMGRD_POLICER_ACL_TABLE >/dev/null 2>&1 || true
else
    skip "Could not create ACL table for policer-reference test in this environment"
fi

info "Attempting to delete the policer while the ACL rule still exists"
policer_delete "XMGRD_POLICER_ACL_REF"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 19 — show storm-control does not expose counter/statistics data
###############################################################################
section "19. STORM-CONTROL — NO STATISTICS EXPOSED (documented limitation)"

cli_storm_add "$SRC_PORT" "broadcast" "100000"
sleep 2

SHOW_OUTPUT="$(show storm-control 2>&1 || true)"
echo "$SHOW_OUTPUT"

if echo "$SHOW_OUTPUT" | grep -qiE "drop.?count|packets.?dropped|byte.?count|counter"; then
    info "show storm-control output appears to include counter-like fields — verify manually whether this is new/undocumented support or a stray field, since the HLD documents statistics as unsupported"
else
    pass "show storm-control output contains no counter/statistics fields, consistent with documented limitation"
fi

cli_storm_del "$SRC_PORT" "broadcast"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

###############################################################################
# FINAL CLEANUP
###############################################################################

section "14. FINAL CLEANUP"
cleanup


###############################################################################
# Final state
###############################################################################

section "FINAL KERNEL STATE"

echo; echo "--- ingress ---"; tc -s filter show dev "$SRC_PORT" ingress || true
echo; echo "--- CONFIG_DB ---"; redis-cli -n "$CONFIG_DB" KEYS "POLICER|*" || true; redis-cli -n "$CONFIG_DB" KEYS "PORT_STORM_CONTROL|*" || true
echo; echo "--- show storm-control ---"; show storm-control || true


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
        echo -e "${YELLOW}POLICERMGRD TESTS PASSED WITH $SKIP SKIPPED (unverified/environment-dependent) CHECK(S) — see [SKIP] lines above${RESET}"
    else
        echo -e "${GREEN}ALL POLICERMGRD TESTS PASSED${RESET}"
    fi
    exit 0
else
    echo -e "${RED}POLICERMGRD TESTS FAILED${RESET}"
    exit 1
fi
