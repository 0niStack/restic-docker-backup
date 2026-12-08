#!/usr/bin/env bash
# Retention + prune + integrity check. Weekly, separate from the backup job:
# prune locks the repository for minutes to hours.
# Best run from ONE trusted machine, not from every host you back up.
source "$(dirname "$0")/lib.sh"
lock prune

log "forget + prune (keep d$KEEP_DAILY w$KEEP_WEEKLY m$KEEP_MONTHLY y$KEEP_YEARLY)"
restic forget --prune \
  --group-by host,tags \
  --keep-daily "$KEEP_DAILY" \
  --keep-weekly "$KEEP_WEEKLY" \
  --keep-monthly "$KEEP_MONTHLY" \
  --keep-yearly "$KEEP_YEARLY"

log "check (structure + $CHECK_SUBSET of data)"
restic check --read-data-subset="$CHECK_SUBSET"
log "prune finished"
