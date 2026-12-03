#!/bin/sh
# Run git's test suite the way Git for Windows' CI does (git-for-windows/git
# .github/workflows/main.yml "win test" -> ci/run-test-slice.sh -> ci/lib.sh ->
# t/Makefile "prove" target), but against an installed Git for Windows tree,
# so the tree's own usr/bin (bash, perl, coreutils, ...) is what gets tested.
#
# Started by run-git-tests-gfw.ps1, which sets up a clean environment and runs
# this with the tree's own sh.exe.
#
#   git-tests-gfw.sh <gitbuild> <out> <jobs> <timeout-s> [t0000-basic.sh ...]
#
# Same as GfW CI:
#   GIT_TEST_OPTS  = --verbose-log -x --no-chain-lint --no-bin-wrappers
#   GIT_PROVE_OPTS = --timer --jobs N
#   DEVELOPER=1 GIT_TEST_CLONE_2GB=true SKIP_DASHED_BUILT_INS=YesPlease
#   GIT_TEST_EXT_CHAIN_LINT=0 (the Makefile's CHAINLINTSUPPRESS)
#   prove --exec ./run-test.sh $GIT_PROVE_OPTS <tests> <unit tests>
# Different on purpose (see crossarm64/test/README-git-tests-gfw.md):
#   - GIT_TEST_INSTALLED: the tree's released git.exe is tested, not a fresh build
#   - one prove run with --jobs N instead of 10 VMs with one slice each
#   - each script is killed after <timeout-s> (t1517 hangs at git citool)
#   - the test-lint/chainlint make targets are not run (they only check t/*.sh)
set -u
G=$1 OUT=$2 JOBS=$3 TMO=$4; shift 4

export DEVELOPER=1 GIT_TEST_CLONE_2GB=true SKIP_DASHED_BUILT_INS=YesPlease
export GIT_TEST_OPTS="--verbose-log -x --no-chain-lint --no-bin-wrappers --root=$OUT/trash"
export GIT_PROVE_OPTS="--timer --jobs $JOBS"
export GIT_TEST_EXT_CHAIN_LINT=0
export TEST_OUTPUT_DIRECTORY=$OUT TEST_SHELL_PATH=/usr/bin/sh TEST_OPTIONS="$GIT_TEST_OPTS"

cd "$G/t" || exit 2
if [ $# -gt 0 ]; then T="$*"; else T=$(ls t[0-9]*.sh); fi
U=$(ls unit-tests/bin/*.exe 2>/dev/null)

# run-test.sh under a per-script timeout (prove has none)
W=$OUT/run-test-timeout.sh
cat > "$W" <<EOF
#!/bin/sh
timeout -k 30 $TMO ./run-test.sh "\$@"
rc=\$?
case \$rc in 124|137) echo "\$1" >> "$OUT/timeouts.txt" ;; esac
exit \$rc
EOF
chmod +x "$W"

mkdir -p "$OUT/trash"
echo "$(echo $T | wc -w) scripts + $(echo $U | wc -w) unit-test programs, $JOBS jobs, ${TMO}s each"
echo "git under test: $(git --version) ($GIT_TEST_INSTALLED)"
start=$(date +%s)
prove --exec "$W" $GIT_PROVE_OPTS $T $U > "$OUT/prove.txt" 2>&1
rc=$?
echo "prove rc=$rc, $(( ($(date +%s) - start) / 60 )) min"

# One line per script, from the TAP in test-results/<name>.out and .exit (test-lib writes no .counts under prove).
R=$OUT/test-results
{
for t in $T; do
  n=${t%.sh}; o=$R/$n.out
  rc=$(cat "$R/$n.exit" 2>/dev/null)
  ok=$(grep -c '^ok ' "$o" 2>/dev/null); nok=$(grep -c '^not ok ' "$o" 2>/dev/null)
  sk=$(grep -c '^ok .* # skip' "$o" 2>/dev/null); brk=$(grep -c '^not ok .* # TODO' "$o" 2>/dev/null)
  ok=$(( ${ok:-0} - ${sk:-0} )); fail=$(( ${nok:-0} - ${brk:-0} ))
  if grep -qx "$t" "$OUT/timeouts.txt" 2>/dev/null; then s=TIMEOUT
  elif grep -q '^1\.\.0 # SKIP' "$o" 2>/dev/null; then s=SKIP
  elif [ "$rc" = 0 ] && [ $fail -eq 0 ]; then s=PASS
  else s=FAIL; fi
  printf '%-7s %-52s ok=%s fail=%s skip=%s known_broken=%s rc=%s\n' $s $n $ok $fail ${sk:-0} ${brk:-0} "${rc:-none}"
done
for u in $U; do
  b=$(basename "$u")
  if grep -q " $u \.* ok " "$OUT/prove.txt"; then s=PASS; else s=FAIL; fi
  printf '%-7s %-52s (unit tests)\n' $s "$b"
done
} > "$OUT/summary.txt"

# GfW CI: print-test-failures + upload the failed tests' trash directories
mkdir -p "$OUT/failed"
grep -E '^(FAIL|TIMEOUT)' "$OUT/summary.txt" | while read -r s n rest; do
  cp "$R/$n.out" "$OUT/failed/" 2>/dev/null
  [ -d "$OUT/trash/trash directory.$n" ] && tar -C "$OUT/trash" -czf "$OUT/failed/$n.trash.tar.gz" "trash directory.$n" 2>/dev/null
done
awk '{print $1}' "$OUT/summary.txt" | sort | uniq -c
exit 0
