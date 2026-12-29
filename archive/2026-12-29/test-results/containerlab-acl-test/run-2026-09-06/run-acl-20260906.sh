#!/usr/bin/env bash
set -uo pipefail
LAB_DIR=/home/mahmut/sonic_workspace/sonic-dev-lab/containerlab_test/containerlab-acl-test
OUT=/tmp/acl-20260906-results
mkdir -p "$OUT"
cd "$OUT" || exit 1
if [[ ${1:-} == case ]]; then
    # Load original definitions, not the fail-fast top-level invocation list.
    eval "$(sed '/^run ACL-/,$d' "$LAB_DIR/run_acl_tests.sh" | sed "s|^SCRIPT_DIR=.*|SCRIPT_DIR=\"$LAB_DIR\"|")"
    run "$2" "$3"
    exit 0
fi
failures=0
while read -r name function; do
    echo "START $name"
    timeout 180 bash "$0" case "$name" "$function" > "$OUT/$name.log" 2>&1
    rc=$?
    if ((rc != 0)) || grep -qE '^\[FAIL\]|^FAIL:' "$OUT/$name.log"; then
        echo "$name FAIL exit=$rc" | tee -a "$OUT/summary.txt"
        failures=$((failures+1))
    else
        echo "$name PASS (script assertions) exit=$rc" | tee -a "$OUT/summary.txt"
    fi
done < <(sed -n 's/^run \(ACL-[0-9]*\) \(case_[0-9]*\)$/\1 \2/p' "$LAB_DIR/run_acl_tests.sh")
echo "Failures: $failures; disabled in original: ACL-13 ACL-14 ACL-16 ACL-18" | tee -a "$OUT/summary.txt"
((failures == 0))
