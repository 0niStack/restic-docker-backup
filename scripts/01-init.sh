#!/usr/bin/env bash
# Initialise the repository (idempotent).
source "$(dirname "$0")/lib.sh"
if restic cat config >/dev/null 2>&1; then
  log "repository already initialised: $RESTIC_REPOSITORY"
else
  restic init
  log "repository initialised. Store RESTIC_PASSWORD somewhere safe: without it the backups are unreadable."
fi
