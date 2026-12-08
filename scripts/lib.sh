#!/usr/bin/env bash
# Shared helpers. Source this file, do not run it.
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
ENV_FILE="${RESTIC_ENV_FILE:-}"
if [ -z "$ENV_FILE" ]; then
  if [ -f /etc/restic/restic.env ]; then ENV_FILE=/etc/restic/restic.env
  else ENV_FILE="$ROOT/config/restic.env"; fi
fi
[ -f "$ENV_FILE" ] || { echo "ERROR: env file not found: $ENV_FILE (run: sudo make install)" >&2; exit 1; }

set -a
# shellcheck disable=SC1090
. "$ENV_FILE"
set +a

: "${RESTIC_REPOSITORY:?RESTIC_REPOSITORY is not set}"
BACKUP_HOST="${BACKUP_HOST:-$(hostname)}"
BACKUP_TAG="${BACKUP_TAG:-docker}"
BACKUP_PATHS="${BACKUP_PATHS:-}"
INCLUDE_DOCKER_VOLUMES="${INCLUDE_DOCKER_VOLUMES:-true}"
DUMP_DIR="${DUMP_DIR:-/var/backups/restic-dumps}"
PG_CONTAINERS="${PG_CONTAINERS:-}"
PG_USER="${PG_USER:-postgres}"
MYSQL_CONTAINERS="${MYSQL_CONTAINERS:-}"
KEEP_DAILY="${KEEP_DAILY:-7}"
KEEP_WEEKLY="${KEEP_WEEKLY:-4}"
KEEP_MONTHLY="${KEEP_MONTHLY:-6}"
KEEP_YEARLY="${KEEP_YEARLY:-1}"
CHECK_SUBSET="${CHECK_SUBSET:-5%}"

log() { printf '%s  %s\n' "$(date '+%F %T')" "$*"; }

clean_dumps() {
  if [ -n "$DUMP_DIR" ] && [ -d "$DUMP_DIR" ]; then
    rm -f "$DUMP_DIR"/*.sql "$DUMP_DIR"/*.tmp
  fi
}

lock() {  # lock <name>: one run at a time per job
  exec 9>"/var/lock/restic-$1.lock"
  flock -n 9 || { log "another $1 run is active, exiting"; exit 0; }
}
