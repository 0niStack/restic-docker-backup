#!/usr/bin/env bash
# Same as 03-backup.sh, but restic itself runs in a container (compose.yaml).
# Dumps need the host docker CLI, so they are taken here first.
source "$(dirname "$0")/lib.sh"
lock backup
trap clean_dumps EXIT
"$ROOT/scripts/02-dump.sh"
cd "$ROOT"
docker compose run --rm restic backup
