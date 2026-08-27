#!/usr/bin/env bash
# Every check, in the order they get cheaper to fix.
set -uo pipefail
cd "$(dirname "${BASH_SOURCE[0]}")/.."
fail=0

echo "── manifest ────────────────────────────────"
if command -v omarchy-plugin-validate >/dev/null; then
  omarchy-plugin-validate . && echo "manifest OK" || fail=1
else
  echo "SKIP: omarchy-plugin-validate not installed"
fi

echo
echo "── pure logic ──────────────────────────────"
node tests/run.mjs || fail=1

echo
echo "── CLI contract ────────────────────────────"
node tests/cli-contract.mjs || fail=1

echo
echo "── QML load ────────────────────────────────"
bash tests/qml-load.sh || fail=1

echo
[[ $fail -eq 0 ]] && echo "ALL CHECKS PASSED" || echo "SOME CHECKS FAILED"
exit $fail
