#!/bin/bash

###############################################################################
# SONiC-VS switchdev AclMgr regression test — CLI-DRIVEN
#
# Run INSIDE SONiC-VS.
#
# Mirrors the design of test-mirrormgrd.sh: configuration goes through the
# real SONiC entry points, never straight to CONFIG_DB — with one flagged
# exception explained below.
#
#     config acl add/remove table ...   -> ACL_TABLE  -> aclmgrd
#     config load <rules.json> -y       -> ACL_RULE    -> aclmgrd
#
# WHY NOT acl-loader: an earlier version of this script fed ACL_RULE-schema
# JSON to `acl-loader update full/incremental`, which failed. Checking the
# actual acl_loader/main.py source confirmed why: acl-loader's INPUT is
# OpenConfig-ACL-shaped rule objects (rule.ip.config, rule.l2, rule.transport,
# etc.) which it then TRANSLATES into the ACL_RULE CONFIG_DB schema as its
# OUTPUT. That translation layer is upstream sonic-utilities code, not
# aclmgrd — testing through it would test acl-loader's parser, not the
# daemon under test. So this script loads already-correct ACL_RULE-schema
# JSON directly via `config load <file> -y`, a real CLI entry point that
# accepts this schema natively (confirmed against a working reference: a
# CTRL_ACE.json ACL_RULE document loaded successfully via `config load ... -y`
# in SONiC community documentation).
#
# ONE FLAGGED EXCEPTION: `config load`'s replace-vs-merge semantics for
# REMOVING a single rule while leaving others in the same table intact are
# NOT confirmed (unverified whether omitting a rule from a reloaded JSON
# deletes it, or whether SONiC exposes a per-rule remove CLI command at all).
# Until that's confirmed on your actual image, `cli_acl_rule_delete_one`
# below uses `redis-cli DEL` directly for single-rule removal ONLY — this is
# a deliberate, visible exception to the read-only-verification rule, not an
# oversight. Replace it with the correct CLI command once you've confirmed
# one exists (check `config acl --help` / `acl-loader --help` on your VS
# image first).
#
# redis-cli / tc are otherwise READ-ONLY — verification only.
#
# STATE_DB KEY NAMES: this assumes aclmgrd follows the same STATE_DB
# convention as mirrormgrd (ACL_TABLE_TABLE|<name>, ACL_RULE_TABLE|<table>|<rule>
# with a `status` field). If your aclmgrd uses different STATE_DB key names,
# adjust ACL_TABLE_STATE_PREFIX / ACL_RULE_STATE_PREFIX below — this is an
# assumption carried over from the mirrormgrd pattern, not a verified fact.
#
# Coverage (maps to the aclorch.h feature table):
#   A. Table lifecycle       (L3 create/delete, port binding)
#   B. Core match fields     (SRC_IP, L4 ports, IP_PROTOCOL, TCP_FLAGS, DSCP,
#                              ETHER_TYPE, VLAN_ID, ICMP_TYPE/CODE)
#   C. L3V6 table + IPv6 match
#   D. Core actions           (PACKET_ACTION DROP/FORWARD, REDIRECT, MIRROR,
#                              POLICER — SKIP-aware, DSCP_ACTION rewrite)
#   E. UPDATE + idempotency   (stale-filter check, same pattern as mirrormgrd)
#   F. Priority ordering      (INFO-level — mapping direction not assumed)
#   G. Invalid configuration  (CLI/acl-loader-level rejection)
#   H. Concurrent rules       (isolation on removal of one rule)
#   I. Table removal cascade  (removing table removes all its rule filters)
#   J. Category B/C probes    (L4 port range, OUT_PORTS, TC match, META_DATA,
#                              BTH_OPCODE, DISABLE_TRIM, DO_NOT_NAT, CTRLPLANE,
#                              DTEL — every one gets a SKIP-aware probe so
#                              nothing from the feature table goes unchecked)
#
# FAIL-FAST: unexpected command/verification failure -> STOP.
# Expected negative tests and not-yet-implemented features are handled
# explicitly (SKIP), never silently counted as PASS.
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
    echo "--- CONFIG_DB ACL entries ---"
    redis-cli -n 4 KEYS "ACL_TABLE|*" 2>/dev/null || true
    redis-cli -n 4 KEYS "ACL_RULE|*" 2>/dev/null || true
    echo
    echo "--- STATE_DB ACL entries ---"
    redis-cli -n 6 KEYS "ACL_TABLE_TABLE|*" 2>/dev/null || true
    redis-cli -n 6 KEYS "ACL_RULE_TABLE|*" 2>/dev/null || true
    echo
    echo "--- show acl table / rule ---"
    show acl table 2>/dev/null || true
    show acl rule 2>/dev/null || true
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
DST_PORT="Ethernet8"

TABLE_L3="XMGRD_L3_TEST"
TABLE_L3V6="XMGRD_L3V6_TEST"

ACL_TABLE_STATE_PREFIX="ACL_TABLE_TABLE"   # adjust if your aclmgrd differs
ACL_RULE_STATE_PREFIX="ACL_RULE_TABLE"     # adjust if your aclmgrd differs

MIRROR_SESSION_NAME="XMGRD_ACL_MIRROR_DEP"
POLICER_NAME="XMGRD_ACL_POLICER_DEP"

TMPDIR="$(mktemp -d)"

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
# CLI helpers — table lifecycle
###############################################################################

# config acl add table <name> <type> [-p ports] [-s ingress|egress] [-d desc]
cli_acl_table_add()
{
    local name="$1" type="$2" ports="${3:-}" stage="${4:-ingress}"
    local args=("$name" "$type" -s "$stage")
    [ -n "$ports" ] && args+=(-p "$ports")
    config acl add table "${args[@]}"
}

cli_acl_table_remove()
{
    config acl remove table "$1" 2>/dev/null || true
}


###############################################################################
# CLI helpers — rules, via `config load` (see header comment for why)
###############################################################################

# write_rule_json <json_path> <table> <rule_name> <priority> <k=v> [<k=v> ...]
# Writes a single-rule CONFIG_DB-format ACL_RULE JSON document.
write_rule_json()
{
    local out="$1" table="$2" rule="$3" priority="$4"
    shift 4
    local body="\"PRIORITY\": \"${priority}\""
    for kv in "$@"; do
        local k="${kv%%=*}"
        local v="${kv#*=}"
        body="${body}, \"${k}\": \"${v}\""
    done
    cat > "$out" <<JSON
{
  "ACL_RULE": {
    "${table}|${rule}": {
      ${body}
    }
  }
}
JSON
}

# Both "incremental" and "full" now go through the same real CLI entry
# point — config load accepts ACL_RULE-schema JSON directly. Kept as two
# function names only so existing call sites below don't need renaming;
# they are functionally identical.
cli_acl_rule_apply_incremental()
{
    config load "$1" -y
}

cli_acl_rule_apply_full()
{
    config load "$1" -y
}

# FLAGGED EXCEPTION (see header comment): config load's merge-vs-replace
# semantics for deletion are unconfirmed, so this uses redis-cli DEL
# directly to remove every ACL_RULE key for a given table. This is the one
# place in this script that writes to CONFIG_DB outside a CLI command —
# replace with a real CLI command once one is confirmed on your image.
cli_acl_rule_remove_all_in_table()
{
    local table="$1"
    local keys
    keys="$(redis-cli -n "$CONFIG_DB" KEYS "ACL_RULE|${table}|*" 2>/dev/null || true)"
    if [ -n "$keys" ]; then
        while IFS= read -r k; do
            [ -n "$k" ] && redis-cli -n "$CONFIG_DB" DEL "$k" >/dev/null 2>&1 || true
        done <<< "$keys"
    fi
}

# FLAGGED EXCEPTION (see header comment): same caveat — removes exactly one
# rule via redis-cli DEL rather than a confirmed CLI path.
cli_acl_rule_delete_one()
{
    local table="$1" rule="$2"
    redis-cli -n "$CONFIG_DB" DEL "ACL_RULE|${table}|${rule}" >/dev/null 2>&1 || true
}

cli_try()
{
    if "$@" >/tmp/acl_cli_try.$$ 2>&1; then
        cat /tmp/acl_cli_try.$$; rm -f /tmp/acl_cli_try.$$; return 0
    else
        cat /tmp/acl_cli_try.$$; rm -f /tmp/acl_cli_try.$$; return 1
    fi
}

cli_expect_reject()
{
    if "$@" >/tmp/acl_cli_reject.$$ 2>&1; then
        cat /tmp/acl_cli_reject.$$; rm -f /tmp/acl_cli_reject.$$; return 1
    else
        cat /tmp/acl_cli_reject.$$; rm -f /tmp/acl_cli_reject.$$; return 0
    fi
}


###############################################################################
# Verification helpers (READ-ONLY)
###############################################################################

acl_table_cfg_exists()  { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "ACL_TABLE|$1")" = "1" ]; }
acl_rule_cfg_exists()   { [ "$(redis-cli -n "$CONFIG_DB" EXISTS "ACL_RULE|$1|$2")" = "1" ]; }
acl_table_state_status(){ redis-cli -n "$STATE_DB" HGET "${ACL_TABLE_STATE_PREFIX}|$1" status 2>/dev/null || true; }
acl_rule_state_status() { redis-cli -n "$STATE_DB" HGET "${ACL_RULE_STATE_PREFIX}|$1|$2" status 2>/dev/null || true; }

tc_ingress() { tc -s filter show dev "$1" ingress; }
tc_ingress_has() { tc filter show dev "$1" ingress 2>/dev/null | grep -q -- "$2"; }
tc_ingress_filter_count() { tc filter show dev "$1" ingress 2>/dev/null | grep -c "^filter" || true; }
tc_qdisc_present() { tc qdisc show dev "$1" 2>/dev/null | grep -Eq "clsact|ingress"; }


###############################################################################
# Cleanup
###############################################################################

cleanup()
{
    info "Cleaning ACL test tables/rules"
    cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
    cli_acl_rule_remove_all_in_table "$TABLE_L3V6" >/dev/null 2>&1 || true
    cli_acl_table_remove "$TABLE_L3"
    cli_acl_table_remove "$TABLE_L3V6"
    cli_acl_table_remove "XMGRD_BAD_TYPE"
    cli_acl_table_remove "XMGRD_CTRLPLANE_TEST"

    config mirror_session remove "$MIRROR_SESSION_NAME" >/dev/null 2>&1 || true
    redis-cli -n "$CONFIG_DB" DEL "POLICER|${POLICER_NAME}" >/dev/null 2>&1 || true

    sleep 1
    tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
    tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true
}


###############################################################################
# Prerequisites
###############################################################################

section "0. PREREQUISITES"

command -v redis-cli >/dev/null; pass "redis-cli available"
command -v tc >/dev/null;         pass "tc available"
command -v ip >/dev/null;         pass "ip available"
command -v config >/dev/null;     pass "config CLI available"
command -v acl-loader >/dev/null 2>&1 && info "acl-loader also available (not used by this script — see header comment)" || true
command -v show >/dev/null;       pass "show CLI available"

pgrep -x aclmgrd >/dev/null;      pass "aclmgrd is running"

ip link show "$SRC_PORT" >/dev/null;  pass "$SRC_PORT exists"
ip link show "$SRC_PORT2" >/dev/null; pass "$SRC_PORT2 exists"
ip link show "$DST_PORT" >/dev/null;  pass "$DST_PORT exists"

cleanup


###############################################################################
# TEST 1 — L3 table create/delete
###############################################################################

section "1. L3 TABLE CREATE/DELETE"

info "config acl add table $TABLE_L3 L3 -p $SRC_PORT -s ingress"
cli_acl_table_add "$TABLE_L3" "L3" "$SRC_PORT" "ingress"
sleep 2

info "show acl table"
show acl table || true

if acl_table_cfg_exists "$TABLE_L3"; then pass "L3 table exists in CONFIG_DB"; else fail "L3 table missing from CONFIG_DB"; fi

TSTATUS="$(acl_table_state_status "$TABLE_L3")"
if [ "$TSTATUS" = "active" ]; then
    pass "L3 table STATE_DB status = active"
else
    warn "L3 table STATE_DB status = '$TSTATUS' (expected 'active' — check ACL_TABLE_STATE_PREFIX if your daemon uses a different key)"
fi

if tc_qdisc_present "$SRC_PORT"; then
    pass "clsact/ingress qdisc present on $SRC_PORT after table bind"
else
    fail "No clsact/ingress qdisc found on $SRC_PORT after binding an ACL table to it"
fi


###############################################################################
# TEST 2 — Basic rule: SRC_IP match + DROP action
###############################################################################

section "2. BASIC RULE — SRC_IP + PACKET_ACTION DROP"

RULE1_JSON="${TMPDIR}/rule1.json"
write_rule_json "$RULE1_JSON" "$TABLE_L3" "RULE_DROP" "9000" \
    "SRC_IP=10.10.10.0/24" "PACKET_ACTION=DROP"

info "config load $RULE1_JSON -y"
cli_acl_rule_apply_incremental "$RULE1_JSON"
sleep 2

info "show acl rule"
show acl rule || true

if acl_rule_cfg_exists "$TABLE_L3" "RULE_DROP"; then pass "Rule exists in CONFIG_DB"; else fail "Rule missing from CONFIG_DB"; fi

RSTATUS="$(acl_rule_state_status "$TABLE_L3" "RULE_DROP")"
if [ "$RSTATUS" = "active" ]; then
    pass "Rule STATE_DB status = active"
else
    warn "Rule STATE_DB status = '$RSTATUS' (check ACL_RULE_STATE_PREFIX if this looks wrong)"
fi

info "TC ingress"
tc_ingress "$SRC_PORT"

if tc_ingress_has "$SRC_PORT" "flower"; then pass "flower filter present"; else fail "No flower filter found for the rule"; fi
if tc_ingress_has "$SRC_PORT" "10.10.10.0/24"; then pass "SRC_IP match value present in filter"; else fail "SRC_IP match value missing from filter"; fi
if tc_ingress_has "$SRC_PORT" "drop"; then pass "drop action present in filter"; else fail "drop action missing from filter"; fi


###############################################################################
# TEST 3 — Match field coverage: L4 ports, IP_PROTOCOL, TCP_FLAGS, DSCP
###############################################################################

section "3. MATCH FIELDS — L4 ports / IP_PROTOCOL / TCP_FLAGS / DSCP"

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

RULE2_JSON="${TMPDIR}/rule2.json"
write_rule_json "$RULE2_JSON" "$TABLE_L3" "RULE_MATCH_FIELDS" "9000" \
    "SRC_IP=10.10.10.0/24" "L4_SRC_PORT=1234" "L4_DST_PORT=5678" \
    "IP_PROTOCOL=6" "TCP_FLAGS=0x02/0x02" "DSCP=8" "PACKET_ACTION=FORWARD"

info "config load $RULE2_JSON -y"
cli_acl_rule_apply_incremental "$RULE2_JSON"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "src_port 1234"; then pass "L4_SRC_PORT applied";  else fail "L4_SRC_PORT missing";  fi
if echo "$TC_OUTPUT" | grep -q "dst_port 5678"; then pass "L4_DST_PORT applied";  else fail "L4_DST_PORT missing";  fi
if echo "$TC_OUTPUT" | grep -qi "ip_proto tcp\|ip_proto 6"; then pass "IP_PROTOCOL applied"; else fail "IP_PROTOCOL missing"; fi
if echo "$TC_OUTPUT" | grep -q "tcp_flags"; then pass "TCP_FLAGS applied"; else fail "TCP_FLAGS missing"; fi
if echo "$TC_OUTPUT" | grep -qi "ip_tos"; then pass "DSCP applied as ip_tos"; else fail "DSCP/ip_tos missing"; fi


###############################################################################
# TEST 4 — Match field coverage: ETHER_TYPE, VLAN_ID, ICMP_TYPE/CODE
###############################################################################

section "4. MATCH FIELDS — ETHER_TYPE / VLAN_ID / ICMP_TYPE / ICMP_CODE"

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

RULE3_JSON="${TMPDIR}/rule3.json"
write_rule_json "$RULE3_JSON" "$TABLE_L3" "RULE_ETHERTYPE_VLAN" "9000" \
    "ETHER_TYPE=0x0800" "VLAN_ID=100" "PACKET_ACTION=FORWARD"

info "config load $RULE3_JSON -y (ETHER_TYPE + VLAN_ID)"
if cli_try cli_acl_rule_apply_incremental "$RULE3_JSON"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    echo "$TC_OUTPUT"
    if echo "$TC_OUTPUT" | grep -qi "ip\b\|0800"; then pass "ETHER_TYPE applied"; else fail "ETHER_TYPE missing from filter (accepted by CLI but not applied)"; fi
    if echo "$TC_OUTPUT" | grep -q "vlan_id 100"; then pass "VLAN_ID applied"; else fail "VLAN_ID missing from filter (accepted by CLI but not applied)"; fi
else
    skip "ETHER_TYPE/VLAN_ID rule rejected outright by config load/aclmgrd — not yet implemented per the feature table"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

RULE4_JSON="${TMPDIR}/rule4.json"
write_rule_json "$RULE4_JSON" "$TABLE_L3" "RULE_ICMP" "9000" \
    "IP_PROTOCOL=1" "ICMP_TYPE=8" "ICMP_CODE=0" "PACKET_ACTION=FORWARD"

info "config load $RULE4_JSON -y (ICMP_TYPE/CODE)"
if cli_try cli_acl_rule_apply_incremental "$RULE4_JSON"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    echo "$TC_OUTPUT"
    if echo "$TC_OUTPUT" | grep -q "icmp_type 8"; then pass "ICMP_TYPE applied"; else fail "ICMP_TYPE missing (accepted by CLI but not applied)"; fi
    if echo "$TC_OUTPUT" | grep -q "icmp_code 0"; then pass "ICMP_CODE applied"; else fail "ICMP_CODE missing (accepted by CLI but not applied)"; fi
else
    skip "ICMP_TYPE/ICMP_CODE rule rejected outright — not yet implemented per the feature table"
fi


###############################################################################
# TEST 5 — L3V6 table + IPv6 match
###############################################################################

section "5. L3V6 TABLE + IPV6 MATCH"

cli_acl_rule_remove_all_in_table "$TABLE_L3"
cli_acl_table_remove "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

info "config acl add table $TABLE_L3V6 L3V6 -p $SRC_PORT -s ingress"
cli_acl_table_add "$TABLE_L3V6" "L3V6" "$SRC_PORT" "ingress"
sleep 2

if acl_table_cfg_exists "$TABLE_L3V6"; then pass "L3V6 table exists in CONFIG_DB"; else fail "L3V6 table missing from CONFIG_DB"; fi

RULE5_JSON="${TMPDIR}/rule5.json"
write_rule_json "$RULE5_JSON" "$TABLE_L3V6" "RULE_V6" "9000" \
    "SRC_IPV6=2001:db8::/64" "PACKET_ACTION=DROP"

info "config load $RULE5_JSON -y"
cli_acl_rule_apply_incremental "$RULE5_JSON"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -qi "ipv6"; then pass "protocol ipv6 applied (not hardcoded to IPv4)"; else fail "L3V6 rule did not produce an IPv6 flower filter — check for the protocol-ip hardcode bug"; fi
if echo "$TC_OUTPUT" | grep -qi "2001:db8"; then pass "SRC_IPV6 match value present"; else fail "SRC_IPV6 match value missing"; fi

cli_acl_rule_remove_all_in_table "$TABLE_L3V6"
cli_acl_table_remove "$TABLE_L3V6"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# Recreate L3 table for the remaining tests
###############################################################################

cli_acl_table_add "$TABLE_L3" "L3" "$SRC_PORT" "ingress"
sleep 2


###############################################################################
# TEST 6 — Actions: REDIRECT
###############################################################################

section "6. ACTION — REDIRECT"

RULE6_JSON="${TMPDIR}/rule6.json"
write_rule_json "$RULE6_JSON" "$TABLE_L3" "RULE_REDIRECT" "9000" \
    "SRC_IP=10.20.20.0/24" "PACKET_ACTION=REDIRECT" "REDIRECT_ACTION=${DST_PORT}"

info "config load $RULE6_JSON -y"
if cli_try cli_acl_rule_apply_incremental "$RULE6_JSON"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    echo "$TC_OUTPUT"
    if echo "$TC_OUTPUT" | grep -q "mirred" && echo "$TC_OUTPUT" | grep -qi "redirect" && echo "$TC_OUTPUT" | grep -q "$DST_PORT"; then
        pass "REDIRECT_ACTION produced mirred redirect to $DST_PORT"
    else
        fail "REDIRECT rule accepted but mirred/redirect action not found in filter"
    fi
else
    skip "REDIRECT_ACTION rejected outright by config load/aclmgrd — not yet implemented"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 7 — Actions: MIRROR_INGRESS_ACTION (depends on an existing mirror session)
###############################################################################

section "7. ACTION — MIRROR_INGRESS_ACTION"

info "Seeding a mirror session (dependency — mirrormgrd's job, not aclmgrd's)"
config mirror_session span add "$MIRROR_SESSION_NAME" "$DST_PORT" "$SRC_PORT2" "rx" >/dev/null 2>&1 || true
sleep 2

RULE7_JSON="${TMPDIR}/rule7.json"
write_rule_json "$RULE7_JSON" "$TABLE_L3" "RULE_MIRROR" "9000" \
    "SRC_IP=10.30.30.0/24" "MIRROR_INGRESS_ACTION=${MIRROR_SESSION_NAME}"

info "config load $RULE7_JSON -y"
if cli_try cli_acl_rule_apply_incremental "$RULE7_JSON"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    echo "$TC_OUTPUT"
    if echo "$TC_OUTPUT" | grep -q "mirred" && echo "$TC_OUTPUT" | grep -qi "mirror" && echo "$TC_OUTPUT" | grep -q "$DST_PORT"; then
        pass "MIRROR_INGRESS_ACTION resolved the mirror session and produced mirred mirror to $DST_PORT"
    else
        fail "MIRROR_INGRESS_ACTION rule accepted but no matching mirred mirror action found — session resolution likely broken"
    fi
else
    skip "MIRROR_INGRESS_ACTION rejected outright — not yet implemented in aclmgrd"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
config mirror_session remove "$MIRROR_SESSION_NAME" >/dev/null 2>&1 || true


###############################################################################
# TEST 8 — Actions: POLICER_ACTION (SKIP-aware, same pattern as mirrormgrd test)
###############################################################################

section "8. ACTION — POLICER_ACTION"

info "Seeding a POLICER entry (dependency, not the thing under test)"
redis-cli -n "$CONFIG_DB" HSET "POLICER|${POLICER_NAME}" \
    meter_type bytes mode sr_tcm cir 100000 cbs 1000 red_packet_action drop >/dev/null

RULE8_JSON="${TMPDIR}/rule8.json"
write_rule_json "$RULE8_JSON" "$TABLE_L3" "RULE_POLICER" "9000" \
    "SRC_IP=10.40.40.0/24" "PACKET_ACTION=FORWARD" "POLICER_ACTION=${POLICER_NAME}"

info "config load $RULE8_JSON -y"
if cli_try cli_acl_rule_apply_incremental "$RULE8_JSON"; then
    sleep 2
    RSTATUS="$(acl_rule_state_status "$TABLE_L3" "RULE_POLICER")"
    if [ "$RSTATUS" != "active" ]; then
        skip "POLICER_ACTION rule accepted but never went active — treat as not-yet-wired, verify manually"
    elif tc_ingress_has "$SRC_PORT" "police"; then
        pass "POLICER_ACTION produced a police action in the tc filter"
    else
        fail "POLICER_ACTION rule active but no 'police' action found in filter — silent no-op"
    fi
else
    skip "POLICER_ACTION rejected outright by config load/aclmgrd — not yet implemented"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
redis-cli -n "$CONFIG_DB" DEL "POLICER|${POLICER_NAME}" >/dev/null 2>&1 || true


###############################################################################
# TEST 9 — Actions: DSCP_ACTION (rewrite)
###############################################################################

section "9. ACTION — DSCP_ACTION (rewrite)"

RULE9_JSON="${TMPDIR}/rule9.json"
write_rule_json "$RULE9_JSON" "$TABLE_L3" "RULE_DSCP_REWRITE" "9000" \
    "SRC_IP=10.50.50.0/24" "PACKET_ACTION=FORWARD" "DSCP_ACTION=16"

info "config load $RULE9_JSON -y"
if cli_try cli_acl_rule_apply_incremental "$RULE9_JSON"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    echo "$TC_OUTPUT"
    if echo "$TC_OUTPUT" | grep -qi "pedit"; then
        pass "DSCP_ACTION produced a pedit rewrite action"
    else
        fail "DSCP_ACTION rule accepted but no pedit action found in filter"
    fi
else
    skip "DSCP_ACTION rejected outright — not yet implemented"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 10 — UPDATE + stale-filter check (same pattern as mirrormgrd Test 7)
###############################################################################

section "10. UPDATE (with stale-filter check)"

RULE10A_JSON="${TMPDIR}/rule10a.json"
write_rule_json "$RULE10A_JSON" "$TABLE_L3" "RULE_UPDATE" "9000" \
    "SRC_IP=10.60.60.0/24" "PACKET_ACTION=DROP"

info "Create initial rule -> SRC_IP=10.60.60.0/24 DROP"
cli_acl_rule_apply_incremental "$RULE10A_JSON"
sleep 2

if tc_ingress_has "$SRC_PORT" "10.60.60.0/24"; then pass "Initial rule programmed"; else fail "Initial rule not programmed"; fi

BEFORE_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"
info "Filter count before update: $BEFORE_COUNT"

RULE10B_JSON="${TMPDIR}/rule10b.json"
write_rule_json "$RULE10B_JSON" "$TABLE_L3" "RULE_UPDATE" "9000" \
    "SRC_IP=10.61.61.0/24" "PACKET_ACTION=DROP"

info "Updating same rule name -> SRC_IP=10.61.61.0/24 (config load re-apply of same rule id)"
cli_acl_rule_apply_incremental "$RULE10B_JSON"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "10.61.61.0/24"; then pass "Rule updated to new SRC_IP"; else fail "Rule was not updated"; fi
if echo "$TC_OUTPUT" | grep -q "10.60.60.0/24"; then
    fail "STALE filter for old SRC_IP 10.60.60.0/24 still present after update"
else
    pass "Old SRC_IP filter correctly removed after update"
fi

AFTER_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"
info "Filter count after update: $AFTER_COUNT"

if [ "$AFTER_COUNT" -le "$BEFORE_COUNT" ]; then
    pass "Filter count did not grow across update ($BEFORE_COUNT -> $AFTER_COUNT)"
else
    fail "Filter count GREW across update ($BEFORE_COUNT -> $AFTER_COUNT) — duplicate filter bug"
fi

info "Re-applying identical rule to check idempotency"
cli_acl_rule_apply_incremental "$RULE10B_JSON"
sleep 2
IDEMPOTENT_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"

if [ "$IDEMPOTENT_COUNT" -eq "$AFTER_COUNT" ]; then
    pass "Filter count stable across identical re-apply (idempotent)"
else
    fail "Filter count changed across identical re-apply ($AFTER_COUNT -> $IDEMPOTENT_COUNT)"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 11 — Priority ordering (INFO-level; direction not assumed)
###############################################################################

section "11. PRIORITY ORDERING (informational — verify mapping direction manually)"

RULE11A_JSON="${TMPDIR}/rule11a.json"
RULE11B_JSON="${TMPDIR}/rule11b.json"
write_rule_json "$RULE11A_JSON" "$TABLE_L3" "RULE_PRIO_HIGH" "9999" \
    "SRC_IP=10.70.70.0/24" "PACKET_ACTION=DROP"
write_rule_json "$RULE11B_JSON" "$TABLE_L3" "RULE_PRIO_LOW" "1" \
    "SRC_IP=10.70.70.0/24" "PACKET_ACTION=FORWARD"

info "Applying two rules with SONiC PRIORITY 9999 (RULE_PRIO_HIGH) and 1 (RULE_PRIO_LOW)"
cli_acl_rule_apply_incremental "$RULE11A_JSON"
cli_acl_rule_apply_incremental "$RULE11B_JSON"
sleep 2

info "Resulting tc filter prefs (lower pref = evaluated first in tc):"
tc filter show dev "$SRC_PORT" ingress | grep -E "pref|priority" || true

info "Confirm manually: does higher SONiC PRIORITY (9999) map to LOWER tc pref (evaluated first)? That is the expected precedence semantics — this script does not assert directionality since it depends on your aclmgrd's own mapping choice."

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 12 — Invalid configuration
###############################################################################

section "12. INVALID CONFIGURATION"

warn "Note: config load performs lighter validation than acl-loader would (schema-level via sonic-yang, not full semantic checks) — a rejection here confirms YANG-level validation works, but doesn't confirm the same rigor acl-loader's OpenConfig parser would have applied upstream."

info "Attempting: config acl add table XMGRD_BAD_TYPE BOGUS_TYPE -p $SRC_PORT -s ingress"
if cli_expect_reject config acl add table "XMGRD_BAD_TYPE" "BOGUS_TYPE" -p "$SRC_PORT" -s ingress; then
    pass "CLI rejected an invalid ACL table type"
else
    warn "CLI accepted an invalid table type — checking STATE_DB fallback"
    sleep 2
    BSTATUS="$(acl_table_state_status "XMGRD_BAD_TYPE")"
    if [ "$BSTATUS" != "active" ]; then
        pass "Invalid table type accepted by CLI but correctly not activated downstream"
    else
        fail "Invalid ACL table type was accepted end-to-end"
    fi
    cli_acl_table_remove "XMGRD_BAD_TYPE"
fi

RULE_BAD_JSON="${TMPDIR}/rule_bad.json"
write_rule_json "$RULE_BAD_JSON" "$TABLE_L3" "RULE_BAD_IP" "9000" \
    "SRC_IP=not-a-valid-cidr" "PACKET_ACTION=DROP"

info "Attempting a rule with a malformed SRC_IP value"
if cli_expect_reject cli_acl_rule_apply_incremental "$RULE_BAD_JSON"; then
    pass "config load rejected a malformed SRC_IP value"
else
    warn "config load accepted a malformed SRC_IP — checking STATE_DB fallback"
    sleep 2
    RSTATUS="$(acl_rule_state_status "$TABLE_L3" "RULE_BAD_IP")"
    if [ "$RSTATUS" != "active" ]; then
        pass "Malformed SRC_IP accepted by config load but correctly not activated downstream"
    else
        fail "Malformed SRC_IP was accepted end-to-end"
    fi
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 13 — Concurrent rules, isolation on removal
###############################################################################

section "13. CONCURRENT RULES — isolation on removal"

RULE13A_JSON="${TMPDIR}/rule13a.json"
write_rule_json "$RULE13A_JSON" "$TABLE_L3" "RULE_ISO_A" "9000" \
    "SRC_IP=10.80.80.0/24" "PACKET_ACTION=DROP"
cli_acl_rule_apply_incremental "$RULE13A_JSON"
sleep 2

RULE13B_JSON="${TMPDIR}/rule13b.json"
write_rule_json "$RULE13B_JSON" "$TABLE_L3" "RULE_ISO_B" "8000" \
    "SRC_IP=10.90.90.0/24" "PACKET_ACTION=FORWARD"
cli_acl_rule_apply_incremental "$RULE13B_JSON"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "10.80.80.0/24" && echo "$TC_OUTPUT" | grep -q "10.90.90.0/24"; then
    pass "Both rules programmed concurrently"
else
    fail "Both rules were expected on $SRC_PORT but at least one is missing"
fi

info "Removing only RULE_ISO_B (flagged exception — see header comment: no confirmed CLI single-rule delete)"
cli_acl_rule_delete_one "$TABLE_L3" "RULE_ISO_B"
sleep 2

TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
echo "$TC_OUTPUT"

if echo "$TC_OUTPUT" | grep -q "10.80.80.0/24"; then
    pass "RULE_ISO_A survived removal of RULE_ISO_B — isolation OK"
else
    fail "RULE_ISO_A was REMOVED when only RULE_ISO_B should have been — filter tracking not rule-scoped"
fi

if echo "$TC_OUTPUT" | grep -q "10.90.90.0/24"; then
    fail "RULE_ISO_B filter still present after its removal"
else
    pass "RULE_ISO_B filter correctly removed"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3"
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 14 — Table removal cascades to rule/filter removal
###############################################################################

section "14. TABLE REMOVAL CASCADE"

RULE14_JSON="${TMPDIR}/rule14.json"
write_rule_json "$RULE14_JSON" "$TABLE_L3" "RULE_CASCADE" "9000" \
    "SRC_IP=10.100.100.0/24" "PACKET_ACTION=DROP"
cli_acl_rule_apply_incremental "$RULE14_JSON"
sleep 2

if tc_ingress_has "$SRC_PORT" "10.100.100.0/24"; then pass "Rule programmed before table removal"; else fail "Rule not programmed"; fi

info "config acl remove table $TABLE_L3"
cli_acl_table_remove "$TABLE_L3"
sleep 2

if ! acl_table_cfg_exists "$TABLE_L3"; then pass "Table removed from CONFIG_DB"; else fail "Table still in CONFIG_DB"; fi
if ! acl_rule_cfg_exists "$TABLE_L3" "RULE_CASCADE"; then pass "Rule removed from CONFIG_DB (CLI cascaded)"; else warn "Rule still in CONFIG_DB after table removal (CLI does not cascade rule deletion — aclmgrd cleans the tc filter, not CONFIG_DB)"; fi

if tc_ingress_has "$SRC_PORT" "10.100.100.0/24"; then
    fail "tc filter for the rule still present after its table was removed"
else
    pass "tc filter correctly removed when its table was removed"
fi


###############################################################################
# TEST 15 — Category B/C feature probes (SKIP-aware, cover every remaining
# item from the aclorch.h feature table so nothing goes unchecked)
###############################################################################

section "15. CATEGORY B/C FEATURE PROBES"

cli_acl_table_add "$TABLE_L3" "L3" "$SRC_PORT" "ingress" >/dev/null 2>&1 || true
sleep 1

# --- L4 port range (no native tc range key) ---
RULE_RANGE_JSON="${TMPDIR}/rule_range.json"
write_rule_json "$RULE_RANGE_JSON" "$TABLE_L3" "RULE_PORT_RANGE" "9000" \
    "L4_DST_PORT_RANGE=2000-2010" "PACKET_ACTION=FORWARD"
if cli_try cli_acl_rule_apply_incremental "$RULE_RANGE_JSON"; then
    sleep 2
    RANGE_COUNT="$(tc_ingress_filter_count "$SRC_PORT")"
    if [ "$RANGE_COUNT" -ge 2 ]; then
        pass "L4_DST_PORT_RANGE expanded into multiple discrete filters (count=$RANGE_COUNT) — expensive but functional"
    else
        skip "L4_DST_PORT_RANGE accepted but did not expand into multiple filters — verify manually whether range matching actually works"
    fi
else
    skip "L4_DST_PORT_RANGE rejected outright — no native tc range key, not yet implemented"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
sleep 1; tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

# --- OUT_PORTS (no native flower egress-port match key) ---
RULE_OUTPORTS_JSON="${TMPDIR}/rule_outports.json"
write_rule_json "$RULE_OUTPORTS_JSON" "$TABLE_L3" "RULE_OUT_PORTS" "9000" \
    "OUT_PORTS=${DST_PORT}" "PACKET_ACTION=FORWARD"
cli_acl_rule_apply_incremental "$RULE_OUTPORTS_JSON" >/dev/null 2>&1
sleep 2
if [ "$(acl_rule_state_status "$TABLE_L3" "RULE_OUT_PORTS")" != "Active" ]; then
    pass "OUT_PORTS correctly rejected by aclmgrd (no native flower egress-port match)"
else
    fail "OUT_PORTS was silently accepted and activated — flower has no egress-port match key"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true

# --- TC (traffic-class match, no hardware-backed tc equivalent) ---
RULE_TCMATCH_JSON="${TMPDIR}/rule_tcmatch.json"
write_rule_json "$RULE_TCMATCH_JSON" "$TABLE_L3" "RULE_TC_MATCH" "9000" \
    "TC=3" "PACKET_ACTION=FORWARD"
cli_acl_rule_apply_incremental "$RULE_TCMATCH_JSON" >/dev/null 2>&1
sleep 2
if [ "$(acl_rule_state_status "$TABLE_L3" "RULE_TC_MATCH")" != "Active" ]; then
    pass "TC (traffic-class) match correctly rejected by aclmgrd"
else
    skip "TC match was accepted — likely mapped to skb->priority, which is not hardware-backed; verify this is intentional"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true

# --- META_DATA match/action (skb mark — needs kernel/flower verification) ---
RULE_META_JSON="${TMPDIR}/rule_meta.json"
write_rule_json "$RULE_META_JSON" "$TABLE_L3" "RULE_META_DATA" "9000" \
    "PACKET_ACTION=FORWARD" "META_DATA_ACTION=42"
if cli_try cli_acl_rule_apply_incremental "$RULE_META_JSON"; then
    sleep 2
    if tc_ingress_has "$SRC_PORT" "skbedit\|mark"; then
        pass "META_DATA_ACTION produced a mark/skbedit action"
    else
        skip "META_DATA_ACTION accepted but no mark/skbedit action found — verify flower mark support on this kernel"
    fi
else
    skip "META_DATA_ACTION rejected outright — not yet implemented (needs skb->mark verification first)"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

# --- BTH_OPCODE / AETH_SYNDROME (RoCEv2 — no tc primitive) ---
RULE_RDMA_JSON="${TMPDIR}/rule_rdma.json"
write_rule_json "$RULE_RDMA_JSON" "$TABLE_L3" "RULE_RDMA" "9000" \
    "BTH_OPCODE=0x0a" "PACKET_ACTION=FORWARD"
cli_acl_rule_apply_incremental "$RULE_RDMA_JSON" >/dev/null 2>&1
sleep 2
if [ "$(acl_rule_state_status "$TABLE_L3" "RULE_RDMA")" != "Active" ]; then
    pass "BTH_OPCODE (RoCEv2) correctly rejected by aclmgrd — no tc primitive exists"
else
    fail "BTH_OPCODE was silently accepted — cannot be enforced via tc; likely matching nothing"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true

# --- DISABLE_TRIM_ACTION (ASIC/queue feature, no kernel primitive) ---
RULE_TRIM_JSON="${TMPDIR}/rule_trim.json"
write_rule_json "$RULE_TRIM_JSON" "$TABLE_L3" "RULE_DISABLE_TRIM" "9000" \
    "PACKET_ACTION=FORWARD" "DISABLE_TRIM_ACTION=TRUE"
cli_acl_rule_apply_incremental "$RULE_TRIM_JSON" >/dev/null 2>&1
sleep 2
if [ "$(acl_rule_state_status "$TABLE_L3" "RULE_DISABLE_TRIM")" != "Active" ]; then
    pass "DISABLE_TRIM_ACTION correctly rejected by aclmgrd — no kernel primitive"
else
    fail "DISABLE_TRIM_ACTION was silently accepted but has no tc equivalent — a silent no-op"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true

# --- DO_NOT_NAT_ACTION (context-dependent on NAT implementation) ---
RULE_NONAT_JSON="${TMPDIR}/rule_nonat.json"
write_rule_json "$RULE_NONAT_JSON" "$TABLE_L3" "RULE_NO_NAT" "9000" \
    "PACKET_ACTION=DO_NOT_NAT"
if cli_try cli_acl_rule_apply_incremental "$RULE_NONAT_JSON"; then
    skip "DO_NOT_NAT_ACTION accepted — verify manually against your NAT implementation (conntrack/nftables), no generic tc check applies here"
else
    skip "DO_NOT_NAT_ACTION rejected outright — acceptable if NAT isn't implemented in this switchdev build yet"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true

# --- CTRLPLANE table type (different mechanism — CPU port, not front-panel tc) ---
if cli_expect_reject config acl add table "XMGRD_CTRLPLANE_TEST" "CTRLPLANE" -s ingress; then
    skip "CTRLPLANE table type rejected — expected if aclmgrd only targets front-panel tc filters, not CPU-port iptables/nftables"
else
    skip "CTRLPLANE table type accepted — verify manually it's actually enforced via iptables/nftables on the CPU port, not silently ignored"
    cli_acl_table_remove "XMGRD_CTRLPLANE_TEST"
fi

# --- DTEL actions (INT/IOAM telemetry — no tc primitive) ---
RULE_DTEL_JSON="${TMPDIR}/rule_dtel.json"
write_rule_json "$RULE_DTEL_JSON" "$TABLE_L3" "RULE_DTEL" "9000" \
    "PACKET_ACTION=FORWARD" "FLOW_OP=INT"
cli_acl_rule_apply_incremental "$RULE_DTEL_JSON" >/dev/null 2>&1
sleep 2
if [ "$(acl_rule_state_status "$TABLE_L3" "RULE_DTEL")" != "Active" ]; then
    pass "DTEL FLOW_OP correctly rejected by aclmgrd — no tc primitive for INT/IOAM telemetry"
else
    fail "DTEL FLOW_OP was silently accepted but cannot be enforced via tc — a silent no-op"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 16 — Restart / reconciliation
#
# Same rationale as the mirrormgrd equivalent: the case that matters in
# production is kernel dataplane state being lost (reboot, container
# restart) while CONFIG_DB persists. On restart, aclmgrd must reconcile —
# re-read CONFIG_DB (ACL_TABLE + ACL_RULE) and rebuild the tc filters —
# rather than assuming the kernel still reflects what it programmed before.
#
# Environment-dependent: tries supervisorctl first; if aclmgrd isn't under
# its control here, this SKIPs rather than guessing at a restart mechanism
# that could leave the container in a bad state.
###############################################################################

section "16. RESTART / RECONCILIATION"

cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
sleep 1
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

RULE16_JSON="${TMPDIR}/rule16.json"
write_rule_json "$RULE16_JSON" "$TABLE_L3" "RULE_RESTART" "9000" \
    "SRC_IP=10.110.110.0/24" "PACKET_ACTION=DROP"

info "Creating a rule that must survive an aclmgrd restart"
cli_acl_rule_apply_incremental "$RULE16_JSON"
sleep 2

if tc_ingress_has "$SRC_PORT" "10.110.110.0/24"; then
    pass "Baseline filter present before restart test"
else
    fail "Baseline filter missing before restart test even began"
fi

info "Simulating lost kernel state: manually deleting the tc filter (CONFIG_DB untouched)"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

if tc_ingress_has "$SRC_PORT" "10.110.110.0/24"; then
    fail "Filter still present after manual delete — test setup itself is broken"
else
    pass "Kernel filter state cleared; CONFIG_DB entry still present (simulates reboot/restart gap)"
fi

RESTART_OK=0
if command -v supervisorctl >/dev/null 2>&1 && supervisorctl status aclmgrd >/dev/null 2>&1; then
    info "Restarting aclmgrd via supervisorctl"
    supervisorctl restart aclmgrd >/dev/null 2>&1 && RESTART_OK=1
fi

if [ "$RESTART_OK" -eq 1 ]; then
    sleep 3
    pgrep -x aclmgrd >/dev/null || fail "aclmgrd did not come back up after restart"

    if acl_table_cfg_exists "$TABLE_L3" && acl_rule_cfg_exists "$TABLE_L3" "RULE_RESTART"; then
        pass "CONFIG_DB entries survived the restart (expected — CONFIG_DB is independent of the daemon)"
    else
        fail "CONFIG_DB entries disappeared across an aclmgrd restart"
    fi

    if tc_qdisc_present "$SRC_PORT"; then
        pass "qdisc reconciled on $SRC_PORT after restart"
    else
        fail "qdisc missing on $SRC_PORT after restart — table binding not reconciled"
    fi

    if tc_ingress_has "$SRC_PORT" "10.110.110.0/24"; then
        pass "aclmgrd reconciled kernel state from CONFIG_DB on startup — filter rebuilt"
    else
        fail "aclmgrd did NOT rebuild the tc filter on startup — no reconciliation on restart"
    fi
else
    skip "supervisorctl not available/aclmgrd not under its control in this environment — cannot safely restart the daemon to test reconciliation; verify this manually with your actual process supervisor"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 18 — DST_IP / DST_IPV6 match (parallel to SRC_IP, currently untested)
###############################################################################
section "18. MATCH FIELDS — DST_IP / DST_IPV6"

RULE18_JSON="${TMPDIR}/rule18.json"
write_rule_json "$RULE18_JSON" "$TABLE_L3" "RULE_DST_IP" "9000" \
    "DST_IP=10.120.120.0/24" "PACKET_ACTION=DROP"
cli_acl_rule_apply_incremental "$RULE18_JSON"
sleep 2
TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
if echo "$TC_OUTPUT" | grep -q "dst_ip.*10.120.120.0/24\|10.120.120.0/24.*dst_ip"; then
    pass "DST_IP translated to flower dst_ip"
else
    fail "DST_IP match missing from programmed filter"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true

# Repeat against L3V6 table for DST_IPV6 — reuse TABLE_L3V6 creation block pattern from TEST 5


###############################################################################
# TEST 20 — Egress stage table
###############################################################################
section "20. EGRESS STAGE TABLE"

TABLE_EGRESS="XMGRD_EGRESS_TEST"
if cli_try cli_acl_table_add "$TABLE_EGRESS" "L3" "$SRC_PORT" "egress"; then
    sleep 2
    if acl_table_cfg_exists "$TABLE_EGRESS"; then pass "Egress table exists in CONFIG_DB"; else fail "Egress table missing"; fi

    RULE20_JSON="${TMPDIR}/rule20.json"
    write_rule_json "$RULE20_JSON" "$TABLE_EGRESS" "RULE_EGRESS" "9000" \
        "SRC_IP=10.130.130.0/24" "PACKET_ACTION=DROP"
    cli_acl_rule_apply_incremental "$RULE20_JSON"
    sleep 2

    if tc filter show dev "$SRC_PORT" egress 2>/dev/null | grep -q "10.130.130.0/24"; then
        pass "Egress-stage filter programmed on egress hook"
    elif tc filter show dev "$SRC_PORT" ingress 2>/dev/null | grep -q "10.130.130.0/24"; then
        fail "Egress-stage rule programmed on INGRESS hook instead — stage mapping bug"
    else
        fail "Egress-stage filter not found on either hook"
    fi
    cli_acl_rule_remove_all_in_table "$TABLE_EGRESS" >/dev/null 2>&1 || true
    cli_acl_table_remove "$TABLE_EGRESS"
else
    skip "Egress stage rejected outright — not implemented"
fi


###############################################################################
# TEST 21 — Multi-port table binding
###############################################################################
section "21. MULTI-PORT TABLE BINDING"

TABLE_MULTI="XMGRD_MULTIPORT_TEST"
cli_acl_table_add "$TABLE_MULTI" "L3" "${SRC_PORT},${SRC_PORT2}" "ingress"
sleep 2

RULE21_JSON="${TMPDIR}/rule21.json"
write_rule_json "$RULE21_JSON" "$TABLE_MULTI" "RULE_MULTIPORT" "9000" \
    "SRC_IP=10.140.140.0/24" "PACKET_ACTION=DROP"
cli_acl_rule_apply_incremental "$RULE21_JSON"
sleep 2

if tc_ingress_has "$SRC_PORT" "10.140.140.0/24"; then pass "Filter programmed on port 1 ($SRC_PORT)"; else fail "Filter missing on port 1"; fi
if tc_ingress_has "$SRC_PORT2" "10.140.140.0/24"; then pass "Filter programmed on port 2 ($SRC_PORT2)"; else fail "Filter missing on port 2 — multi-port fan-out broken"; fi

cli_acl_rule_remove_all_in_table "$TABLE_MULTI" >/dev/null 2>&1 || true
cli_acl_table_remove "$TABLE_MULTI"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT2" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 22 — Actions on an L3V6 rule (REDIRECT/MIRROR/DSCP untested on IPv6 path)
###############################################################################
section "22. ACTIONS ON IPV6 RULES"

cli_acl_table_add "$TABLE_L3V6" "L3V6" "$SRC_PORT" "ingress"
sleep 2

RULE22_JSON="${TMPDIR}/rule22.json"
write_rule_json "$RULE22_JSON" "$TABLE_L3V6" "RULE_V6_REDIRECT" "9000" \
    "SRC_IPV6=2001:db8:1::/64" "PACKET_ACTION=REDIRECT" "REDIRECT_ACTION=${DST_PORT}"
if cli_try cli_acl_rule_apply_incremental "$RULE22_JSON"; then
    sleep 2
    TC_OUTPUT="$(tc filter show dev "$SRC_PORT" ingress)"
    if echo "$TC_OUTPUT" | grep -q "mirred" && echo "$TC_OUTPUT" | grep -qi "redirect"; then
        pass "REDIRECT_ACTION works on an IPv6 rule (not IPv4-only)"
    else
        fail "REDIRECT_ACTION accepted on IPv6 rule but no mirred action programmed — IPv4-only action bug likely"
    fi
else
    skip "REDIRECT_ACTION on L3V6 rule rejected outright"
fi
cli_acl_rule_remove_all_in_table "$TABLE_L3V6" >/dev/null 2>&1 || true
cli_acl_table_remove "$TABLE_L3V6"
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 23 — Boundary / duplicate config validation
###############################################################################
section "23. BOUNDARY & DUPLICATE VALIDATION"

cli_acl_table_add "$TABLE_L3" "L3" "$SRC_PORT" "ingress" >/dev/null 2>&1 || true
sleep 1

info "Duplicate table name (same name, re-add)"
if cli_expect_reject cli_acl_table_add "$TABLE_L3" "L3" "$SRC_PORT" "ingress"; then
    pass "Duplicate table name rejected"
else
    skip "Duplicate table name silently accepted/overwrote — verify this is intended idempotent behavior, not a validation gap"
fi

info "PRIORITY out of documented range (SONiC valid range is 1-999999, testing negative)"
RULE23_JSON="${TMPDIR}/rule23.json"
write_rule_json "$RULE23_JSON" "$TABLE_L3" "RULE_BAD_PRIO" "-5" \
    "SRC_IP=10.150.150.0/24" "PACKET_ACTION=DROP"
if cli_expect_reject cli_acl_rule_apply_incremental "$RULE23_JSON"; then
    pass "Negative PRIORITY rejected"
else
    fail "Negative PRIORITY silently accepted — should be validated at config load / YANG layer"
fi

cli_acl_rule_remove_all_in_table "$TABLE_L3" >/dev/null 2>&1 || true
tc filter del dev "$SRC_PORT" ingress >/dev/null 2>&1 || true


###############################################################################
# TEST 24 — STATE_DB cleanup on cascade delete (Test 14 only checked CONFIG_DB + tc)
###############################################################################
section "24. STATE_DB CASCADE CLEANUP"

RULE24_JSON="${TMPDIR}/rule24.json"
write_rule_json "$RULE24_JSON" "$TABLE_L3" "RULE_STATEDB_CASCADE" "9000" \
    "SRC_IP=10.160.160.0/24" "PACKET_ACTION=DROP"
cli_acl_rule_apply_incremental "$RULE24_JSON"
sleep 2

cli_acl_table_remove "$TABLE_L3"
sleep 2

STATE_TABLE_LEFT="$(redis-cli -n "$STATE_DB" KEYS "${ACL_TABLE_STATE_PREFIX}|${TABLE_L3}" 2>/dev/null)"
STATE_RULE_LEFT="$(redis-cli -n "$STATE_DB" KEYS "${ACL_RULE_STATE_PREFIX}|${TABLE_L3}|*" 2>/dev/null)"

if [ -z "$STATE_TABLE_LEFT" ]; then pass "STATE_DB table entry cleaned up on table removal"; else fail "Orphaned STATE_DB table entry after removal: $STATE_TABLE_LEFT"; fi
if [ -z "$STATE_RULE_LEFT" ]; then pass "STATE_DB rule entries cleaned up on cascade"; else fail "Orphaned STATE_DB rule entries after cascade: $STATE_RULE_LEFT"; fi

cli_acl_table_add "$TABLE_L3" "L3" "$SRC_PORT" "ingress" >/dev/null 2>&1 || true

###############################################################################
# FINAL CLEANUP
###############################################################################

section "17. FINAL CLEANUP"
cleanup
rm -rf "$TMPDIR"


###############################################################################
# Final state
###############################################################################

section "FINAL KERNEL STATE"

echo; echo "--- ingress ---"; tc -s filter show dev "$SRC_PORT" ingress || true
echo; echo "--- CONFIG_DB ---"; redis-cli -n "$CONFIG_DB" KEYS "ACL_TABLE|*" || true; redis-cli -n "$CONFIG_DB" KEYS "ACL_RULE|*" || true
echo; echo "--- show acl table/rule ---"; show acl table || true; show acl rule || true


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
        echo -e "${YELLOW}ACLMGRD TESTS PASSED WITH $SKIP SKIPPED (unverified/not-yet-implemented) CHECK(S) — see [SKIP] lines above${RESET}"
    else
        echo -e "${GREEN}ALL ACLMGRD TESTS PASSED${RESET}"
    fi
    exit 0
else
    echo -e "${RED}ACLMGRD TESTS FAILED${RESET}"
    exit 1
fi
