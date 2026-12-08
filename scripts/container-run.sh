#!/bin/sh
# Runs INSIDE the restic container: container-run.sh backup|prune|check|init
set -eu
cmd="${1:-backup}"
: "${BACKUP_TAG:=docker}" "${BACKUP_HOST:=docker-host}" "${DUMP_DIR:=/var/backups/restic-dumps}"
: "${KEEP_DAILY:=7}" "${KEEP_WEEKLY:=4}" "${KEEP_MONTHLY:=6}" "${KEEP_YEARLY:=1}" "${CHECK_SUBSET:=5%}"

case "$cmd" in
  init)
    restic cat config >/dev/null 2>&1 || restic init ;;
  backup)
    # shellcheck disable=SC2086
    set -- $BACKUP_PATHS
    if [ "${INCLUDE_DOCKER_VOLUMES:-true}" = true ]; then set -- "$@" /var/lib/docker/volumes; fi
    set -- "$@" "$DUMP_DIR"
    rc=0
    restic backup "$@" --tag "$BACKUP_TAG" --host "$BACKUP_HOST" \
      --exclude-caches --exclude-file /config/excludes.txt || rc=$?
    [ "$rc" -eq 0 ] || [ "$rc" -eq 3 ] || exit "$rc" ;;
  prune)
    restic forget --prune --group-by host,tags \
      --keep-daily "$KEEP_DAILY" --keep-weekly "$KEEP_WEEKLY" \
      --keep-monthly "$KEEP_MONTHLY" --keep-yearly "$KEEP_YEARLY"
    restic check --read-data-subset="$CHECK_SUBSET" ;;
  check)
    restic check --read-data-subset="$CHECK_SUBSET" ;;
  *)
    exec restic "$@" ;;
esac
