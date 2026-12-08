#!/usr/bin/env bash
# dump -> restic backup (bind mounts + named volumes + dumps) -> remove dumps
source "$(dirname "$0")/lib.sh"
lock backup
trap clean_dumps EXIT

"$ROOT/scripts/02-dump.sh"

# shellcheck disable=SC2206
paths=($BACKUP_PATHS)
[ "$INCLUDE_DOCKER_VOLUMES" = true ] && paths+=(/var/lib/docker/volumes)
paths+=("$DUMP_DIR")

log "backing up: ${paths[*]}"
rc=0
restic backup "${paths[@]}" \
  --tag "$BACKUP_TAG" \
  --host "$BACKUP_HOST" \
  --exclude-caches \
  --exclude-file "$ROOT/config/excludes.txt" || rc=$?

# exit 3 = snapshot created but some files were unreadable (e.g. changed while running)
if [ "$rc" -eq 3 ]; then log "WARNING: some files could not be read, snapshot still created"
elif [ "$rc" -ne 0 ]; then log "ERROR: restic backup failed (exit $rc)"; exit "$rc"; fi
log "backup finished"
