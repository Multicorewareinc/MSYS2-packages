#!/usr/bin/env bash
# Run the native Tier 1-5 checks in the ARM64 root and write one summary
# line per check, in the format crossarm64/ci/check-results.sh reads:
#   PASS t3-gnupg/detach-sign
#   FAIL t1-pcre2/large-file-count
# plus ERROR <test> when a script ends without its result line (a crash).
#
#   GFW_TESTS=/c/ci-state/run/gfw-tests bash run-tier-tests.sh <out> [test ...]
#
# Run it with the root's own bash (crossarm64/ci/run-in-root.ps1); GFW_TESTS
# comes from fixtures.sh.  Each test's output goes to <out>/<test>.out.
set -uo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
OUT=${1:?output folder}; shift
: "${GFW_TESTS:?set GFW_TESTS to the fixtures folder (fixtures.sh)}"
export GFW_TESTS LANG=C.UTF-8
TMO=${TMO:-900}
mkdir -p "$OUT"; : > "$OUT/summary.txt"

# name | command
T=(
  "t1-zstd|bash $HERE/test-t4.sh zstd"
  "t1-lz4|bash $HERE/test-t4.sh lz4"
  "t1-gzip|bash $HERE/test-t4.sh gzip"
  "t1-tar|bash $HERE/test-t4.sh tar"
  "t1-pcre2|bash $HERE/test-t5.sh pcre2"
  "t1-less|bash $HERE/test-t5.sh less"
  "t1-file|bash $HERE/test-t5.sh file"
  "t1-nano|bash $HERE/test-t5.sh nano"
  "t2-dash-rebase|bash $HERE/test-dash-rebase.sh"
  "t2-util-linux|bash $HERE/test-util-linux.sh"
  "t3-libs|bash $HERE/test-libs.sh"
  "t3-gnutls|bash $HERE/test-gnutls.sh"
  "t3-gnupg|bash $HERE/test-gnupg.sh"
  "t4-perl|bash $HERE/test-perl.sh"
  "t4-perl-modules|bash $HERE/test-perl-modules.sh"
  "t4-send-email|bash $HERE/test-send-email.sh"
  "t5-svn|bash $HERE/test-svn.sh"
)

for t in "${T[@]}"; do
  n=${t%%|*} c=${t#*|}
  if [[ $# -gt 0 && " $* " != *" $n "* ]]; then continue; fi
  echo "=== $(date +%T) $n"
  timeout "$TMO" bash -c "$c" > "$OUT/$n.out" 2>&1
  rc=$?
  echo "rc=$rc" >> "$OUT/$n.out"
  bash "$HERE/to-summary.sh" "$n" < "$OUT/$n.out" >> "$OUT/summary.txt"
  if ! grep -aqE '^(RESULT: |== .*passed, )' "$OUT/$n.out"; then
    echo "ERROR $n/no-result(rc=$rc)" >> "$OUT/summary.txt"
  fi
  grep -aE '^(RESULT: |== .*passed, )' "$OUT/$n.out" | tail -1
done
echo "=== $(date +%T) done: $(grep -c '^PASS' "$OUT/summary.txt") PASS, $(grep -cv '^PASS' "$OUT/summary.txt") not PASS"
