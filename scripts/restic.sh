#!/usr/bin/env bash
# restic with the repository env loaded: ./scripts/restic.sh snapshots
source "$(dirname "$0")/lib.sh"
exec restic "$@"
