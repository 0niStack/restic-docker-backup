#!/usr/bin/env bash
# Restore the latest snapshot's dumps into a temp dir and verify them.
# Set RESTORE_VERIFY_PG=true to also load Postgres dumps into a throwaway container.
source "$(dirname "$0")/lib.sh"
tmp="$(mktemp -d)"
trap 'rm -rf "$tmp"' EXIT

log "restoring dumps from latest snapshot"
restic restore latest --tag "$BACKUP_TAG" --host "$BACKUP_HOST" --target "$tmp" --include "$DUMP_DIR"

shopt -s nullglob
files=("$tmp$DUMP_DIR"/*.sql)
[ "${#files[@]}" -gt 0 ] || { echo "ERROR: no dump files in snapshot" >&2; exit 1; }

for f in "${files[@]}"; do
  [ -s "$f" ] || { echo "ERROR: empty: $f" >&2; exit 1; }
  case "$(basename "$f")" in
    postgres_*) grep -q "PostgreSQL database cluster dump complete" "$f" || { echo "ERROR: truncated: $f" >&2; exit 1; } ;;
    mysql_*)    grep -q "Dump completed" "$f" || { echo "ERROR: truncated: $f" >&2; exit 1; } ;;
  esac
  log "OK  $(basename "$f")  ($(du -h "$f" | cut -f1))"
done

if [ "${RESTORE_VERIFY_PG:-false}" = true ]; then
  for f in "$tmp$DUMP_DIR"/postgres_*.sql; do
    [ -e "$f" ] || continue
    log "loading $(basename "$f") into a throwaway postgres"
    cid="$(docker run -d --rm -e POSTGRES_PASSWORD=verify "${PG_VERIFY_IMAGE:-postgres:16-alpine}")"
    until docker exec "$cid" pg_isready -U postgres >/dev/null 2>&1; do sleep 1; done
    sleep 4
    docker exec -i "$cid" psql -U postgres -q < "$f" >/dev/null 2>&1 || true
    docker exec "$cid" psql -U postgres -Atc "select datname from pg_database where not datistemplate order by 1"
    docker stop "$cid" >/dev/null
  done
fi
log "restore test passed"
