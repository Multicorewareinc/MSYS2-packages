#!/usr/bin/env bash
# Keep the runner's system drive from filling up: below MIN_FREE_GB (35) free,
# Windows on this machine starts shutting things down.
#
#   bash crossarm64/ci/disk-guard.sh [label]   check once; clean up, then fail
#                                              (exit 1) if still too little
#   bash crossarm64/ci/disk-guard.sh --watch   one check for the scheduled task
#                                              (cleans, logs, never fails)
#
# What it removes is always safe to lose: it can be rebuilt, and nothing a
# resumed run needs (packages, stage snapshots, the toolchain) is touched:
#   - test trash directories under $RUN
#   - src/ and pkg/ of recipes whose packages exist (the build tree only
#     matters while that recipe builds)
#   - the runner MSYS2's pacman package cache
# Everything is logged to $STATE/disk.log.
set -uo pipefail
STATE=${CI_STATE:-/c/ci-state}
RUN=$STATE/run
MIN=${MIN_FREE_GB:-35}
DRIVE=${DISK_GUARD_DRIVE:-/c}
REPO=${REPO:-$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." 2>/dev/null && pwd)}
LOG=$STATE/disk.log
mkdir -p "$STATE"

free_gb() { df -BG --output=avail "$DRIVE" | tail -1 | tr -dc 0-9; }
log() { echo "$(date '+%F %T') $*" | tee -a "$LOG"; }

cleanup() {
  log "below ${MIN} GB free ($(free_gb) GB): cleaning up"
  # git's test trash, bash/ssh test scratch
  find "$RUN" -maxdepth 3 -type d \( -name 'trash*' -o -name 'gt-rerun-*' \) -prune \
    -exec rm -rf {} + 2>/dev/null
  rm -rf "$RUN"/root/tmp/* 2>/dev/null
  log "  after test trash: $(free_gb) GB"
  # build trees of recipes that are finished (their packages are in $RUN/userland)
  if [[ -d $REPO ]]; then
    for d in "$REPO"/*/src; do
      r=$(dirname "$d"); n=$(basename "$r")
      ls "$RUN"/userland/"$n"-[0-9]*-aarch64.pkg.tar.zst >/dev/null 2>&1 || continue
      # a recipe that is building right now has a newer log than its package
      [[ -n $(find "$RUN/logs/$n.log" -newer "$(ls -t "$RUN"/userland/"$n"-[0-9]*.pkg.tar.zst | head -1)" 2>/dev/null) ]] && continue
      rm -rf "$r/src" "$r/pkg"
    done
    log "  after finished build trees: $(free_gb) GB"
  fi
  pacman -Scc --noconfirm >/dev/null 2>&1 || true
  log "  after pacman cache: $(free_gb) GB"
}

f=$(free_gb)
if [[ ${1:-} == --watch ]]; then
  log "watch: ${f} GB free"
  (( f >= MIN )) || cleanup
  exit 0
fi
label=${1:-check}
if (( f >= MIN )); then
  log "$label: ${f} GB free"
  exit 0
fi
cleanup
f=$(free_gb)
if (( f < MIN )); then
  log "$label: STOPPING, only ${f} GB free after cleanup (need ${MIN})"
  echo "::error::only ${f} GB free on $DRIVE after cleanup (need ${MIN} GB); free space, then re-run the failed jobs"
  exit 1
fi
log "$label: ${f} GB free after cleanup"
