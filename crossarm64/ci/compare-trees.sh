#!/usr/bin/env bash
# Compare two git test summaries (run-git-tests-gfw.ps1) from the same runner:
# ours (the ARM64 MSYS side) against the official Git for Windows release.
#
#   bash crossarm64/ci/compare-trees.sh <native/summary.txt> <official/summary.txt> [worse-list]
#
# A script is "worse" when it FAILs or TIMEOUTs on ours and PASSes or SKIPs on
# the official tree.  Those go to worse-list (one script name per line) and
# make the exit status 1.  Every other difference is reported only.
set -uo pipefail
nat=$1 off=$2 worse=${3:-/dev/null}
j=$(join <(awk '{print $2, $1}' "$nat" | sort) <(awk '{print $2, $1}' "$off" | sort))
diffs=$(awk '$2 != $3' <<<"$j")
bad=$(awk '$2 ~ /^(FAIL|TIMEOUT)$/ && $3 ~ /^(PASS|SKIP)$/ {print $1}' <<<"$j")
printf '%s\n' "$bad" | grep -v '^$' > "$worse"

summary=${GITHUB_STEP_SUMMARY:-/dev/null}
{
  echo "### ours vs official Git for Windows"
  echo
  echo "| | ours | official |"
  echo "|---|--:|--:|"
  for s in PASS SKIP FAIL TIMEOUT; do
    echo "| $s | $(awk -v s=$s '$1==s' "$nat" | wc -l) | $(awk -v s=$s '$1==s' "$off" | wc -l) |"
  done
  echo
  if [[ -n $diffs ]]; then
    echo "| script | ours | official |"; echo "|---|---|---|"
    awk '{printf "| %s | %s | %s |\n", $1, $2, $3}' <<<"$diffs"
  else
    echo "Same result for every script."
  fi
  echo
} >> "$summary"

echo "scripts with a different result: $(grep -c . <<<"$diffs" || true)"
[[ -z $diffs ]] || awk '{printf "  %-50s ours=%-8s official=%s\n", $1, $2, $3}' <<<"$diffs"
if [[ -n $bad ]]; then
  echo "worse on ours: $(tr '\n' ' ' <<<"$bad")"
  exit 1
fi
echo "nothing fails on ours that passes on the official release"
