#!/usr/bin/env bash
set -uo pipefail
LAB_DIR=/home/mahmut/sonic_workspace/sonic-dev-lab/containerlab_test/containerlab-qos-test
OUT=/tmp/qos-20260906-results
mkdir -p "$OUT"
cd "$OUT" || exit 1
# Preserve same-process state and original run/cleanup behavior; only skip QOS-08.
# Do not create a pipeline/background logger inside the suite: its cases call wait.
eval "$(sed -e "s|^SCRIPT_DIR=.*|SCRIPT_DIR=\"$LAB_DIR\"|" -e 's/^run QOS-08 case_08$/echo "SKIP: QOS-08 (user deferred reconciliation)"/' "$LAB_DIR/run_qos_tests.sh")" > "$OUT/suite.log" 2>&1
