#!/usr/bin/env bash
# Turn the "PASS: <check>" / "FAIL: <check> -- <why>" lines of the native
# test scripts into summary lines for crossarm64/ci/check-results.sh and
# compare-trees.sh:  PASS <prefix>/<check-name>
# The check's name loses its varying part (after " (", ": " or " -- ").
#
#   bash to-summary.sh <prefix> < test-output >> summary.txt
prefix=${1:?prefix}
grep -aE '^(PASS|FAIL):? ' | while IFS= read -r l; do
  r=${l%%[: ]*}; m=${l#*[: ]}; m=${m# }
  n=$(sed -E -e 's/ -- .*//' -e 's/ \(.*//' -e 's/: .*//' -e 's/[^A-Za-z0-9._+-]+/-/g' \
              -e 's/^-+//' -e 's/-+$//' <<<"$m")
  echo "$r $prefix/$n"
done
