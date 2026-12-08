#!/usr/bin/env bash
# Install restic, create /etc/restic/restic.env and the dump directory.
set -euo pipefail
[ "$(id -u)" -eq 0 ] || { echo "Run as root: sudo $0" >&2; exit 1; }
ROOT="$(cd "$(dirname "$0")/.." && pwd)"

if ! command -v restic >/dev/null; then
  apt-get update -y
  apt-get install -y restic
fi
command -v docker >/dev/null || echo "WARNING: docker not found (needed for DB dumps)"

install -d -m 700 /etc/restic
if [ ! -f /etc/restic/restic.env ]; then
  install -m 600 "$ROOT/config/restic.env.example" /etc/restic/restic.env
  echo "Created /etc/restic/restic.env  <-- edit it now"
else
  echo "/etc/restic/restic.env already exists, left untouched"
fi
chmod 600 /etc/restic/restic.env

DUMP_DIR="$(grep -E '^DUMP_DIR=' /etc/restic/restic.env | cut -d= -f2- || true)"
install -d -m 700 "${DUMP_DIR:-/var/backups/restic-dumps}"

chmod +x "$ROOT"/scripts/*.sh
restic version
cat <<MSG

Next:
  1. sudo nano /etc/restic/restic.env
  2. sudo make init
  3. sudo make backup
  4. sudo make timers-install
MSG
