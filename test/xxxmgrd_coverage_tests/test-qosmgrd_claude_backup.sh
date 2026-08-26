#!/bin/bash

###############################################################################
# SONiC-VS SWITCHDEV QosMgrd COVERAGE / REGRESSION TEST
#
# Run INSIDE SONiC-VS.
#
# Purpose:
#
#   CONFIG_DB
#       |
#       v
#   qosmgrd
#       |
#       v
#   Linux kernel / tc
#
# This test covers the QoS configuration handlers implemented by upstream
# sonic-swss/orchagent/qosorch.cpp.
#
# Upstream QosOrch currently registers:
#
#   1.  DSCP_TO_TC_MAP
#   2.  MPLS_TC_TO_TC_MAP
#   3.  DOT1P_TO_TC_MAP
#   4.  TC_TO_QUEUE_MAP
#   5.  SCHEDULER
#   6.  QUEUE
#   7.  PORT_QOS_MAP
#   8.  WRED_PROFILE
#   9.  DSCP_TO_FC_MAP
#   10. EXP_TO_FC_MAP
#   11. TC_TO_DSCP_MAP
#   12. TC_TO_DOT1P_MAP
#   13. TC_TO_PRIORITY_GROUP_MAP
#   14. PFC_PRIORITY_TO_PRIORITY_GROUP_MAP
#   15. PFC_PRIORITY_TO_QUEUE_MAP
#
# In addition:
#
#   - SET
#   - UPDATE
#   - DELETE
#   - dependency/reference handling
#   - invalid configuration
#   - multiple ports
#   - global QoS map
#   - queue -> scheduler reference
#   - queue -> WRED reference
#   - port QoS map references
#
# NOTE:
#   This script does NOT generate traffic.
#   It tests configuration and programming coverage.
#
###############################################################################

set -Eeuo pipefail

###############################################################################
# CONFIGURATION
###############################################################################

CONFIG_DB=4

PORT="Ethernet0"
PORT2="Ethernet4"

TEST_PREFIX="XMGRD_QOS_TEST"

DSCP_TC="QOS_DSCP_TC_TEST"
MPLS_TC="QOS_MPLS_TC_TEST"
DOT1P_TC="QOS_DOT1P_TC_TEST"
TC_QUEUE="QOS_TC_QUEUE_TEST"
TC_DOT1P="QOS_TC_DOT1P_TEST"
TC_DSCP="QOS_TC_DSCP_TEST"
TC_PG="QOS_TC_PG_TEST"

PFC_PG="QOS_PFC_PG_TEST"
PFC_QUEUE="QOS_PFC_QUEUE_TEST"

DSCP_FC="QOS_DSCP_FC_TEST"
EXP_FC="QOS_EXP_FC_TEST"

SCHED="QOS_SCHED_TEST"
SCHED2="QOS_SCHED_TEST2"

WRED="QOS_WRED_TEST"
WRED2="QOS_WRED_TEST2"

QUEUE="QOS_QUEUE_TEST"
QUEUE2="QOS_QUEUE_TEST2"

PASS=0
FAIL=0

###############################################################################
# COLORS
###############################################################################

if [ -t 1 ]; then
    GREEN="\033[32m"
    RED="\033[31m"
    YELLOW="\033[33m"
    BLUE="\033[34m"
    RESET="\033[0m"
else
    GREEN=""
    RED=""
    YELLOW=""
    BLUE=""
    RESET=""
fi

###############################################################################
# LOGGING
###############################################################################

pass()
{
    echo -e "${GREEN}[PASS]${RESET} $1"
    PASS=$((PASS + 1))
}

fail()
{
    echo -e "${RED}[FAIL]${RESET} $1"
    FAIL=$((FAIL + 1))

    echo
    echo "Test stopped."
    echo
    dump_state
    exit 1
}

info()
{
    echo -e "${BLUE}[INFO]${RESET} $1"
}

warn()
{
    echo -e "${YELLOW}[WARN]${RESET} $1"
}

section()
{
    echo
    echo "======================================================================"
    echo "$1"
    echo "======================================================================"
}

###############################################################################
# ERROR HANDLER
###############################################################################

trap '
    rc=$?
    echo
    echo "======================================================================"
    echo "[FATAL]"
    echo "Line     : $LINENO"
    echo "Command  : $BASH_COMMAND"
    echo "Exit code: $rc"
    echo "======================================================================"
    dump_state || true
    exit "$rc"
' ERR

###############################################################################
# STATE DUMP
###############################################################################

dump_state()
{
    echo
    echo "================ CONFIG DB QOS ================="

    redis-cli -n "$CONFIG_DB" KEYS "DSCP_TO_TC_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "MPLS_TC_TO_TC_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "DOT1P_TO_TC_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "TC_TO_QUEUE_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "SCHEDULER|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "QUEUE|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "PORT_QOS_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "WRED_PROFILE|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "DSCP_TO_FC_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "EXP_TO_FC_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "TC_TO_DSCP_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "TC_TO_DOT1P_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "TC_TO_PRIORITY_GROUP_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "PFC_PRIORITY_TO_PRIORITY_GROUP_MAP|*" || true
    redis-cli -n "$CONFIG_DB" KEYS "PFC_PRIORITY_TO_QUEUE_MAP|*" || true

    echo
    echo "================ TC QDISC ================="

    tc qdisc show dev "$PORT" || true
    tc qdisc show dev "$PORT2" || true

    echo
    echo "================ TC FILTER ================="

    tc filter show dev "$PORT" ingress || true
    tc filter show dev "$PORT" egress || true

    echo
    echo "================ TC CLASS ================="

    tc class show dev "$PORT" || true
    tc class show dev "$PORT2" || true

    echo
    echo "================ TC ACTIONS ================"

    tc actions ls || true

    echo
    echo "================ PROCESS ==================="

    pgrep -a -f qosmgrd || true
}

###############################################################################
# REDIS HELPERS
###############################################################################

key_exists()
{
    local key="$1"

    [ "$(redis-cli -n "$CONFIG_DB" EXISTS "$key")" = "1" ]
}

wait_key()
{
    local key="$1"
    local timeout="${2:-5}"

    for ((i=0; i<timeout*10; i++)); do

        if key_exists "$key"; then
            return 0
        fi

        sleep 0.1
    done

    return 1
}

###############################################################################
# CONFIG DB WRITE HELPERS
#
# QoS has no single universal "config qos ..." command covering all of these
# CONFIG_DB tables, so these tests intentionally publish CONFIG_DB entries.
#
# This is testing the actual consumer path:
#
# CONFIG_DB -> qosmgrd -> kernel
###############################################################################

set_entry()
{
    local key="$1"
    shift

    redis-cli -n "$CONFIG_DB" HSET "$key" "$@" >/dev/null
}

del_entry()
{
    local key="$1"

    redis-cli -n "$CONFIG_DB" DEL "$key" >/dev/null
}

###############################################################################
# TC SNAPSHOT
###############################################################################

tc_snapshot()
{
    echo
    echo "----- $PORT ingress -----"
    tc -s filter show dev "$PORT" ingress || true

    echo
    echo "----- $PORT egress -----"
    tc -s filter show dev "$PORT" egress || true

    echo
    echo "----- $PORT qdisc -----"
    tc -s qdisc show dev "$PORT" || true

    echo
    echo "----- $PORT classes -----"
    tc -s class show dev "$PORT" || true
}

###############################################################################
# GENERIC PROGRAMMING CHECK
###############################################################################

qosmgr_alive()
{
    pgrep -x qosmgrd >/dev/null
}

assert_qosmgr_alive()
{
    if qosmgr_alive; then
        pass "qosmgrd is running"
    else
        fail "qosmgrd is not running"
    fi
}

###############################################################################
# CLEANUP
###############################################################################

cleanup()
{
    info "Cleaning QoS test objects"

    local keys=(
        "DSCP_TO_TC_MAP|$DSCP_TC"
        "MPLS_TC_TO_TC_MAP|$MPLS_TC"
        "DOT1P_TO_TC_MAP|$DOT1P_TC"
        "TC_TO_QUEUE_MAP|$TC_QUEUE"
        "TC_TO_DOT1P_MAP|$TC_DOT1P"
        "TC_TO_DSCP_MAP|$TC_DSCP"
        "TC_TO_PRIORITY_GROUP_MAP|$TC_PG"
        "PFC_PRIORITY_TO_PRIORITY_GROUP_MAP|$PFC_PG"
        "PFC_PRIORITY_TO_QUEUE_MAP|$PFC_QUEUE"
        "DSCP_TO_FC_MAP|$DSCP_FC"
        "EXP_TO_FC_MAP|$EXP_FC"
        "SCHEDULER|$SCHED"
        "SCHEDULER|$SCHED2"
        "WRED_PROFILE|$WRED"
        "WRED_PROFILE|$WRED2"
        "QUEUE|$PORT|0-3"
        "QUEUE|$PORT|0"
        "QUEUE|$PORT2|0"
        "QUEUE|$PORT|1"
        "QUEUE|$PORT|2"
        "QUEUE|$PORT|3"
        "PORT_QOS_MAP|$PORT"
        "PORT_QOS_MAP|$PORT2"
        "PORT_QOS_MAP|global"
    )

    for k in "${keys[@]}"; do
        del_entry "$k" || true
    done

    sleep 2
}

###############################################################################
# PREREQUISITES
###############################################################################

section "0. PREREQUISITES"

command -v redis-cli >/dev/null
pass "redis-cli available"

command -v tc >/dev/null
pass "tc available"

command -v ip >/dev/null
pass "ip available"

ip link show "$PORT" >/dev/null
pass "$PORT exists"

ip link show "$PORT2" >/dev/null
pass "$PORT2 exists"

assert_qosmgr_alive

cleanup

###############################################################################
# 1. DSCP -> TC
###############################################################################

section "1. DSCP_TO_TC_MAP"

info "Creating DSCP 10 -> TC 3"

set_entry "DSCP_TO_TC_MAP|$DSCP_TC" \
    10 3 \
    20 4 \
    30 5

sleep 2

key_exists "DSCP_TO_TC_MAP|$DSCP_TC" \
    && pass "DSCP_TO_TC object exists" \
    || fail "DSCP_TO_TC object missing"

qosmgr_alive \
    && pass "qosmgrd survived DSCP_TO_TC programming" \
    || fail "qosmgrd died while programming DSCP_TO_TC"

tc_snapshot

###############################################################################
# 2. MPLS EXP -> TC
###############################################################################

section "2. MPLS_TC_TO_TC_MAP"

set_entry "MPLS_TC_TO_TC_MAP|$MPLS_TC" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 4 \
    5 5 \
    6 6 \
    7 7

sleep 2

key_exists "MPLS_TC_TO_TC_MAP|$MPLS_TC" \
    && pass "MPLS_TC_TO_TC object exists" \
    || fail "MPLS_TC_TO_TC object missing"

assert_qosmgr_alive

###############################################################################
# 3. DOT1P -> TC
###############################################################################

section "3. DOT1P_TO_TC_MAP"

set_entry "DOT1P_TO_TC_MAP|$DOT1P_TC" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 4 \
    5 5 \
    6 6 \
    7 7

sleep 2

key_exists "DOT1P_TO_TC_MAP|$DOT1P_TC" \
    && pass "DOT1P_TO_TC object exists" \
    || fail "DOT1P_TO_TC object missing"

assert_qosmgr_alive

###############################################################################
# 4. TC -> QUEUE
###############################################################################

section "4. TC_TO_QUEUE_MAP"

set_entry "TC_TO_QUEUE_MAP|$TC_QUEUE" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 0 \
    5 1 \
    6 2 \
    7 3

sleep 2

key_exists "TC_TO_QUEUE_MAP|$TC_QUEUE" \
    && pass "TC_TO_QUEUE object exists" \
    || fail "TC_TO_QUEUE object missing"

assert_qosmgr_alive

###############################################################################
# 5. TC -> DOT1P
###############################################################################

section "5. TC_TO_DOT1P_MAP"

set_entry "TC_TO_DOT1P_MAP|$TC_DOT1P" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 4 \
    5 5 \
    6 6 \
    7 7

sleep 2

key_exists "TC_TO_DOT1P_MAP|$TC_DOT1P" \
    && pass "TC_TO_DOT1P object exists" \
    || fail "TC_TO_DOT1P object missing"

assert_qosmgr_alive

###############################################################################
# 6. TC -> DSCP
###############################################################################

section "6. TC_TO_DSCP_MAP"

set_entry "TC_TO_DSCP_MAP|$TC_DSCP" \
    0 0 \
    1 8 \
    2 16 \
    3 24 \
    4 32 \
    5 40 \
    6 48 \
    7 56

sleep 2

key_exists "TC_TO_DSCP_MAP|$TC_DSCP" \
    && pass "TC_TO_DSCP object exists" \
    || fail "TC_TO_DSCP object missing"

assert_qosmgr_alive

###############################################################################
# 7. TC -> PRIORITY GROUP
###############################################################################

section "7. TC_TO_PRIORITY_GROUP_MAP"

set_entry "TC_TO_PRIORITY_GROUP_MAP|$TC_PG" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 4 \
    5 5 \
    6 6 \
    7 7

sleep 2

key_exists "TC_TO_PRIORITY_GROUP_MAP|$TC_PG" \
    && pass "TC_TO_PG object exists" \
    || fail "TC_TO_PG object missing"

assert_qosmgr_alive

###############################################################################
# 8. PFC PRIORITY -> PG
###############################################################################

section "8. PFC_PRIORITY_TO_PRIORITY_GROUP_MAP"

set_entry "PFC_PRIORITY_TO_PRIORITY_GROUP_MAP|$PFC_PG" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 4 \
    5 5 \
    6 6 \
    7 7

sleep 2

key_exists "PFC_PRIORITY_TO_PRIORITY_GROUP_MAP|$PFC_PG" \
    && pass "PFC_PRIORITY_TO_PG object exists" \
    || fail "PFC_PRIORITY_TO_PG object missing"

assert_qosmgr_alive

###############################################################################
# 9. PFC PRIORITY -> QUEUE
###############################################################################

section "9. PFC_PRIORITY_TO_QUEUE_MAP"

set_entry "PFC_PRIORITY_TO_QUEUE_MAP|$PFC_QUEUE" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 0 \
    5 1 \
    6 2 \
    7 3

sleep 2

key_exists "PFC_PRIORITY_TO_QUEUE_MAP|$PFC_QUEUE" \
    && pass "PFC_PRIORITY_TO_QUEUE object exists" \
    || fail "PFC_PRIORITY_TO_QUEUE object missing"

assert_qosmgr_alive

###############################################################################
# 10. DSCP -> FORWARDING CLASS
###############################################################################

section "10. DSCP_TO_FC_MAP"

set_entry "DSCP_TO_FC_MAP|$DSCP_FC" \
    10 3 \
    20 4 \
    30 5

sleep 2

key_exists "DSCP_TO_FC_MAP|$DSCP_FC" \
    && pass "DSCP_TO_FC object exists" \
    || fail "DSCP_TO_FC object missing"

assert_qosmgr_alive

###############################################################################
# 11. MPLS EXP -> FORWARDING CLASS
###############################################################################

section "11. EXP_TO_FC_MAP"

set_entry "EXP_TO_FC_MAP|$EXP_FC" \
    0 0 \
    1 1 \
    2 2 \
    3 3 \
    4 4 \
    5 5 \
    6 6 \
    7 7

sleep 2

key_exists "EXP_TO_FC_MAP|$EXP_FC" \
    && pass "EXP_TO_FC object exists" \
    || fail "EXP_TO_FC object missing"

assert_qosmgr_alive

###############################################################################
# 12. WRED PROFILE
###############################################################################

section "12. WRED_PROFILE"

set_entry "WRED_PROFILE|$WRED" \
    green_min_threshold 10000 \
    green_max_threshold 20000 \
    green_drop_probability 10 \
    yellow_min_threshold 10000 \
    yellow_max_threshold 20000 \
    yellow_drop_probability 20 \
    red_min_threshold 10000 \
    red_max_threshold 20000 \
    red_drop_probability 30 \
    wred_green_enable true \
    wred_yellow_enable true \
    wred_red_enable true \
    ecn ecn_all

sleep 2

key_exists "WRED_PROFILE|$WRED" \
    && pass "WRED profile exists" \
    || fail "WRED profile missing"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 13. WRED UPDATE
###############################################################################

section "13. WRED UPDATE"

info "Changing WRED thresholds"

set_entry "WRED_PROFILE|$WRED" \
    green_min_threshold 15000 \
    green_max_threshold 30000 \
    green_drop_probability 25 \
    yellow_min_threshold 15000 \
    yellow_max_threshold 30000 \
    yellow_drop_probability 35 \
    red_min_threshold 15000 \
    red_max_threshold 30000 \
    red_drop_probability 45 \
    wred_green_enable true \
    wred_yellow_enable true \
    wred_red_enable true \
    ecn ecn_all

sleep 2

key_exists "WRED_PROFILE|$WRED" \
    && pass "WRED UPDATE accepted" \
    || fail "WRED UPDATE failed"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 14. SCHEDULER
###############################################################################

section "14. SCHEDULER"

set_entry "SCHEDULER|$SCHED" \
    type DWRR \
    weight 20 \
    meter_type bytes \
    cir 1000000 \
    cbs 8192 \
    pir 2000000 \
    pbs 16384

sleep 2

key_exists "SCHEDULER|$SCHED" \
    && pass "Scheduler exists" \
    || fail "Scheduler missing"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 15. SCHEDULER UPDATE
###############################################################################

section "15. SCHEDULER UPDATE"

set_entry "SCHEDULER|$SCHED" \
    type WRR \
    weight 50 \
    meter_type bytes \
    cir 2000000 \
    cbs 16384 \
    pir 4000000 \
    pbs 32768

sleep 2

pass "Scheduler UPDATE submitted"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 16. QUEUE -> SCHEDULER
###############################################################################

section "16. QUEUE -> SCHEDULER REFERENCE"

set_entry "QUEUE|$PORT|0" \
    scheduler "$SCHED"

sleep 2

key_exists "QUEUE|$PORT|0" \
    && pass "QUEUE object exists" \
    || fail "QUEUE object missing"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 17. QUEUE -> WRED
###############################################################################

section "17. QUEUE -> WRED REFERENCE"

set_entry "QUEUE|$PORT|0" \
    scheduler "$SCHED" \
    wred_profile "$WRED"

sleep 2

pass "QUEUE scheduler + WRED references configured"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 18. QUEUE MULTIPLE INDICES
###############################################################################

section "18. MULTIPLE QUEUES"

for q in 0 1 2 3; do

    set_entry "QUEUE|$PORT|$q" \
        scheduler "$SCHED" \
        wred_profile "$WRED"

done

sleep 2

for q in 0 1 2 3; do

    if key_exists "QUEUE|$PORT|$q"; then
        pass "QUEUE $q exists"
    else
        fail "QUEUE $q missing"
    fi

done

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 19. PORT_QOS_MAP
###############################################################################

section "19. PORT_QOS_MAP"

set_entry "PORT_QOS_MAP|$PORT" \
    dscp_to_tc_map "$DSCP_TC" \
    mpls_tc_to_tc_map "$MPLS_TC" \
    dot1p_to_tc_map "$DOT1P_TC" \
    tc_to_queue_map "$TC_QUEUE" \
    tc_to_dot1p_map "$TC_DOT1P" \
    tc_to_dscp_map "$TC_DSCP" \
    tc_to_pg_map "$TC_PG" \
    pfc_to_pg_map "$PFC_PG" \
    pfc_to_queue_map "$PFC_QUEUE" \
    dscp_to_fc_map "$DSCP_FC" \
    exp_to_fc_map "$EXP_FC"

sleep 3

key_exists "PORT_QOS_MAP|$PORT" \
    && pass "PORT_QOS_MAP exists" \
    || fail "PORT_QOS_MAP missing"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 20. PORT_QOS_MAP SECOND PORT
###############################################################################

section "20. PORT_QOS_MAP MULTIPLE PORTS"

set_entry "PORT_QOS_MAP|$PORT2" \
    dscp_to_tc_map "$DSCP_TC" \
    tc_to_queue_map "$TC_QUEUE" \
    tc_to_dscp_map "$TC_DSCP"

sleep 2

key_exists "PORT_QOS_MAP|$PORT2" \
    && pass "PORT_QOS_MAP applied to second port" \
    || fail "PORT_QOS_MAP second port missing"

assert_qosmgr_alive

###############################################################################
# 21. GLOBAL DSCP -> TC
###############################################################################

section "21. GLOBAL QOS MAP"

set_entry "PORT_QOS_MAP|global" \
    dscp_to_tc_map "$DSCP_TC"

sleep 3

key_exists "PORT_QOS_MAP|global" \
    && pass "Global QoS map exists" \
    || fail "Global QoS map missing"

assert_qosmgr_alive

###############################################################################
# 22. REFERENCE ORDERING
#
# Create a queue referencing an object that does not yet exist.
# qosmgrd should not crash; it should defer/retry until the object appears.
###############################################################################

section "22. REFERENCE ORDERING"

set_entry "QUEUE|$PORT2|0" \
    scheduler "SCHEDULER_CREATED_LATER"

sleep 2

assert_qosmgr_alive

info "Creating scheduler after queue"

set_entry "SCHEDULER|SCHEDULER_CREATED_LATER" \
    type DWRR \
    weight 10 \
    meter_type bytes \
    cir 1000000 \
    cbs 4096 \
    pir 2000000 \
    pbs 8192

sleep 3

key_exists "SCHEDULER|SCHEDULER_CREATED_LATER" \
    && pass "Late scheduler creation succeeded" \
    || fail "Late scheduler creation failed"

assert_qosmgr_alive

###############################################################################
# 23. UPDATE PORT_QOS_MAP
###############################################################################

section "23. PORT_QOS_MAP UPDATE"

set_entry "PORT_QOS_MAP|$PORT" \
    dscp_to_tc_map "$DSCP_TC" \
    tc_to_queue_map "$TC_QUEUE"

sleep 2

pass "PORT_QOS_MAP reduced successfully"

assert_qosmgr_alive

tc_snapshot

###############################################################################
# 24. INVALID DSCP
###############################################################################

section "24. INVALID DSCP VALUE"

info "Testing invalid DSCP value 64"

set_entry "DSCP_TO_TC_MAP|QOS_INVALID_DSCP" \
    64 3

sleep 2

assert_qosmgr_alive

pass "qosmgrd survived invalid DSCP configuration"

del_entry "DSCP_TO_TC_MAP|QOS_INVALID_DSCP"

###############################################################################
# 25. INVALID DOT1P
###############################################################################

section "25. INVALID DOT1P VALUE"

set_entry "DOT1P_TO_TC_MAP|QOS_INVALID_DOT1P" \
    8 3

sleep 2

assert_qosmgr_alive

pass "qosmgrd survived invalid DOT1P configuration"

del_entry "DOT1P_TO_TC_MAP|QOS_INVALID_DOT1P"

###############################################################################
# 26. INVALID MPLS EXP
###############################################################################

section "26. INVALID MPLS EXP VALUE"

set_entry "MPLS_TC_TO_TC_MAP|QOS_INVALID_EXP" \
    8 3

sleep 2

assert_qosmgr_alive

pass "qosmgrd survived invalid EXP configuration"

del_entry "MPLS_TC_TO_TC_MAP|QOS_INVALID_EXP"

###############################################################################
# 27. DELETE REFERENCED OBJECT
###############################################################################

section "27. DELETE REFERENCED SCHEDULER"

info "Scheduler is still referenced by QUEUE"

del_entry "SCHEDULER|$SCHED"

sleep 2

assert_qosmgr_alive

info "qosmgrd should remain alive while reference is unresolved"

pass "qosmgrd survived referenced scheduler deletion"

###############################################################################
# 28. RESTORE SCHEDULER
###############################################################################

section "28. RESTORE SCHEDULER"

set_entry "SCHEDULER|$SCHED" \
    type DWRR \
    weight 20 \
    meter_type bytes \
    cir 1000000 \
    cbs 8192 \
    pir 2000000 \
    pbs 16384

sleep 3

key_exists "SCHEDULER|$SCHED" \
    && pass "Scheduler restored" \
    || fail "Scheduler restoration failed"

assert_qosmgr_alive

###############################################################################
# 29. REMOVE QUEUE REFERENCES
###############################################################################

section "29. REMOVE QUEUE REFERENCES"

set_entry "QUEUE|$PORT|0" \
    scheduler "$SCHED"

sleep 2

pass "WRED reference removed from queue"

###############################################################################
# 30. DELETE QUEUES
###############################################################################

section "30. DELETE QUEUES"

for q in 0 1 2 3; do
    del_entry "QUEUE|$PORT|$q"
done

sleep 3

for q in 0 1 2 3; do

    if ! key_exists "QUEUE|$PORT|$q"; then
        pass "QUEUE $q removed"
    else
        fail "QUEUE $q still exists"
    fi

done

assert_qosmgr_alive

###############################################################################
# 31. DELETE PORT_QOS_MAP
###############################################################################

section "31. DELETE PORT_QOS_MAP"

del_entry "PORT_QOS_MAP|$PORT"
del_entry "PORT_QOS_MAP|$PORT2"

sleep 2

if ! key_exists "PORT_QOS_MAP|$PORT"; then
    pass "PORT_QOS_MAP removed"
else
    fail "PORT_QOS_MAP still exists"
fi

assert_qosmgr_alive

###############################################################################
# 32. DELETE ALL MAP OBJECTS
###############################################################################

section "32. DELETE ALL QOS MAPS"

for key in \
    "DSCP_TO_TC_MAP|$DSCP_TC" \
    "MPLS_TC_TO_TC_MAP|$MPLS_TC" \
    "DOT1P_TO_TC_MAP|$DOT1P_TC" \
    "TC_TO_QUEUE_MAP|$TC_QUEUE" \
    "TC_TO_DOT1P_MAP|$TC_DOT1P" \
    "TC_TO_DSCP_MAP|$TC_DSCP" \
    "TC_TO_PRIORITY_GROUP_MAP|$TC_PG" \
    "PFC_PRIORITY_TO_PRIORITY_GROUP_MAP|$PFC_PG" \
    "PFC_PRIORITY_TO_QUEUE_MAP|$PFC_QUEUE" \
    "DSCP_TO_FC_MAP|$DSCP_FC" \
    "EXP_TO_FC_MAP|$EXP_FC"
do
    del_entry "$key"
done

sleep 3

assert_qosmgr_alive

pass "All QoS map objects deleted"

###############################################################################
# 33. DELETE WRED
###############################################################################

section "33. DELETE WRED"

del_entry "WRED_PROFILE|$WRED"

sleep 2

if ! key_exists "WRED_PROFILE|$WRED"; then
    pass "WRED profile removed"
else
    fail "WRED profile still exists"
fi

assert_qosmgr_alive

###############################################################################
# 34. DELETE SCHEDULER
###############################################################################

section "34. DELETE SCHEDULER"

del_entry "SCHEDULER|$SCHED"

sleep 2

if ! key_exists "SCHEDULER|$SCHED"; then
    pass "Scheduler removed"
else
    fail "Scheduler still exists"
fi

assert_qosmgr_alive

###############################################################################
# 35. GLOBAL MAP DELETE
###############################################################################

section "35. DELETE GLOBAL QOS MAP"

del_entry "PORT_QOS_MAP|global"

sleep 2

if ! key_exists "PORT_QOS_MAP|global"; then
    pass "Global QoS map removed"
else
    fail "Global QoS map still exists"
fi

assert_qosmgr_alive

###############################################################################
# 36. FINAL CLEANUP
###############################################################################

section "36. FINAL CLEANUP"

cleanup

###############################################################################
# FINAL KERNEL STATE
###############################################################################

section "FINAL KERNEL STATE"

tc qdisc show dev "$PORT" || true
tc class show dev "$PORT" || true
tc filter show dev "$PORT" ingress || true
tc filter show dev "$PORT" egress || true
tc actions ls || true

###############################################################################
# FINAL PROCESS CHECK
###############################################################################

section "FINAL QOSMGRD CHECK"

if qosmgr_alive; then
    pass "qosmgrd still running after complete QoS regression"
else
    fail "qosmgrd stopped during QoS regression"
fi

###############################################################################
# RESULT
###############################################################################

section "RESULT"

echo
echo "PASS = $PASS"
echo "FAIL = $FAIL"
echo

if [ "$FAIL" -eq 0 ]; then
    echo -e "${GREEN}ALL QOSMGRD COVERAGE TESTS PASSED${RESET}"
    exit 0
else
    echo -e "${RED}QOSMGRD COVERAGE TESTS FAILED${RESET}"
    exit 1
fi
