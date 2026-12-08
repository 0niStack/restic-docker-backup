#!/usr/bin/env bash
# Dump Postgres / MariaDB / MySQL containers to $DUMP_DIR.
# Fixed file names so restic can deduplicate day to day.
source "$(dirname "$0")/lib.sh"
umask 077
mkdir -p "$DUMP_DIR"

for c in $PG_CONTAINERS; do
  out="$DUMP_DIR/postgres_${c}.sql"
  log "dumping postgres container: $c"
  docker exec "$c" pg_dumpall -U "$PG_USER" > "$out.tmp"
  [ -s "$out.tmp" ] || { echo "ERROR: empty dump for $c" >&2; exit 1; }
  mv "$out.tmp" "$out"
done

for c in $MYSQL_CONTAINERS; do
  out="$DUMP_DIR/mysql_${c}.sql"
  log "dumping mysql/mariadb container: $c"
  # The root password is read INSIDE the container from its own env, so it never
  # appears in host process lists or on this script's command line.
  docker exec "$c" sh -c '
    export MYSQL_PWD="${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}"
    dump="$(command -v mariadb-dump || command -v mysqldump)"
    exec "$dump" -u root --all-databases --single-transaction --routines --events
  ' > "$out.tmp"
  [ -s "$out.tmp" ] || { echo "ERROR: empty dump for $c" >&2; exit 1; }
  mv "$out.tmp" "$out"
done
log "dumps done: $(ls "$DUMP_DIR" 2>/dev/null | tr '\n' ' ')"
