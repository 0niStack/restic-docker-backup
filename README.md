# restic-docker-backup

Encrypted, deduplicated, offsite backups of a Docker host with [restic](https://restic.net):

- **Bind mounts**: host paths backed up directly
- **Named volumes**: `/var/lib/docker/volumes/` (root), database volumes excluded
- **Databases**: Postgres / MariaDB / MySQL dumped first, because live database files make inconsistent snapshots
- **Schedule**: nightly backup + weekly prune/check as systemd timers
- Works with **any** restic backend (REST server, S3, SFTP, B2, local path)

```
.
├── Makefile                 make help
├── compose.yaml             optional: restic in a container
├── config/
│   ├── restic.env.example   all settings
│   └── excludes.txt         overlay2, caches, logs, DB data volumes
├── scripts/
│   ├── 00-install.sh        install restic, create /etc/restic/restic.env
│   ├── 01-init.sh           init repository (idempotent)
│   ├── 02-dump.sh           pg_dumpall / mariadb-dump to DUMP_DIR
│   ├── 03-backup.sh         dump -> backup -> delete dumps
│   ├── 04-prune.sh          forget --prune + partial check
│   ├── 05-check.sh          full check (--read-data)
│   ├── 06-restore-test.sh   restore dumps and verify them
│   └── restic.sh            restic with the env loaded
├── systemd/                 backup (daily) and prune (weekly) timers
└── demo/compose.yaml        throwaway Postgres + MariaDB + nginx to try it
```

## Try it first (demo, local repo, no cloud needed)

```bash
make demo-up            # starts postgres, mariadb, nginx; writes config/restic.env for a local repo
make demo-seed          # sample rows, a bind-mount file and a named-volume file
make demo-backup        # init + backup + list snapshots (sudo: volumes need root)
make demo-restore-test  # restores the dumps and loads Postgres into a throwaway container
make demo-down          # remove the demo stack and its volumes
```

## Real setup

```bash
sudo make install                 # installs restic, creates /etc/restic/restic.env (mode 600)
sudo nano /etc/restic/restic.env  # repository, password, paths, DB container names
sudo make init
sudo make backup
sudo make snapshots
sudo make restore-test
sudo make timers-install          # 02:30 nightly backup, Sunday 04:00 prune + check
```

Scripts read `/etc/restic/restic.env` first and fall back to `config/restic.env`.

### Repository examples

```bash
RESTIC_REPOSITORY=rest:https://user:TOKEN@host.example.com/        # restic REST server
RESTIC_REPOSITORY=s3:https://s3.example.com/bucket/docker-host     # + AWS_ACCESS_KEY_ID / AWS_SECRET_ACCESS_KEY
RESTIC_REPOSITORY=sftp:backup@nas.lan:/srv/restic/docker-host
```

**Back up `RESTIC_PASSWORD` somewhere other than this host.** Without it the repository cannot be read.

## What gets backed up

| Source | How |
|---|---|
| `BACKUP_PATHS` (bind mounts, compose files, `/etc`) | read directly |
| `/var/lib/docker/volumes` | read directly as root, DB volumes excluded by `config/excludes.txt` |
| `PG_CONTAINERS` | `docker exec <c> pg_dumpall -U postgres` |
| `MYSQL_CONTAINERS` | `mariadb-dump` / `mysqldump` run inside the container |

Dumps use fixed file names (`postgres_<container>.sql`, `mysql_<container>.sql`) so day-to-day deduplication works, are written `umask 077`, and are removed after the run.

**Check `config/excludes.txt` against `docker volume ls`.** The patterns match common DB volume names (`*pgdata*`, `*postgres*`, `*mariadb*`, `*mysql*`). If your DB volume is named differently, add it, otherwise you back up an inconsistent live copy next to the dump.

Skipped on purpose: `overlay2`, buildkit caches, logs, tmp.

## Running restic in a container (optional)

`compose.yaml` runs a pinned `restic/restic` image as a one-shot job:

```bash
make container-init
make container-backup     # host takes the DB dumps, container does the backup
make container-prune
```

Edit the `volumes:` list in `compose.yaml` to match `BACKUP_PATHS`. Host paths are mounted at the same path inside the container, so snapshots look identical to the host-installed version. It is one-shot (`restart: "no"`) because the systemd timer is the scheduler; if you prefer an always-on scheduler container, use a cron-style image and `restart: unless-stopped`, and keep prune in a separate container.

## Retention and prune

`04-prune.sh` runs `restic forget --prune` with `KEEP_DAILY/WEEKLY/MONTHLY/YEARLY`, then `restic check --read-data-subset=$CHECK_SUBSET`. It is a separate weekly job because prune locks the repository for minutes to hours. Run it from **one trusted machine**, not from every host you back up. If your backend supports append-only credentials, give the backed-up hosts append-only access and keep the delete-capable credentials only on that machine (then disable the prune timer on the others: `make timers-remove` and install only the backup timer there).

## Restore

```bash
sudo ./scripts/restic.sh snapshots
sudo ./scripts/restic.sh restore latest --tag docker --target /tmp/restore
```

**Files / bind mounts / volumes**: stop the containers that use them, restore, copy back:

```bash
sudo ./scripts/restic.sh restore latest --tag docker --target / --include /opt/appdata
# or a single named volume
sudo ./scripts/restic.sh restore latest --tag docker --target / --include /var/lib/docker/volumes/myapp_uploads
```

**Postgres**:

```bash
sudo ./scripts/restic.sh restore latest --tag docker --target /tmp/restore --include /var/backups/restic-dumps
docker exec -i postgres psql -U postgres < /tmp/restore/var/backups/restic-dumps/postgres_postgres.sql
```

**MariaDB / MySQL**:

```bash
docker exec -i mariadb sh -c 'MYSQL_PWD="${MARIADB_ROOT_PASSWORD:-$MYSQL_ROOT_PASSWORD}" "$(command -v mariadb || command -v mysql)" -u root' \
  < /tmp/restore/var/backups/restic-dumps/mysql_mariadb.sql
```

Then start the app and check it. Run `make restore-test` regularly (set `RESTORE_VERIFY_PG=true` to load Postgres dumps into a throwaway container).

## Security notes

- `/etc/restic/restic.env` is mode 600 and read by both the scripts and `compose.yaml` (`env_file:`), so credentials are not written into the compose file or visible via `docker inspect` of an `environment:` block.
- The MariaDB root password is read inside the container; it never appears on the host command line.
- Images are pinned (`restic/restic:0.17.3`). Bump deliberately.
- `/var/backups/restic-dumps` is mode 700 and emptied after every run (also on failure).
- The restic password protects the data: lose it and the backups are gone; leak it together with repository access and the backups are readable.

## Troubleshooting

| Symptom | Fix |
|---|---|
| `env file not found` | `sudo make install`, or create `config/restic.env` |
| `Fatal: unable to open config file` | run `make init` first |
| `permission denied` on volumes | run as root (`sudo make backup`) |
| `empty dump for <container>` | wrong container name, or DB not up; check `docker ps` |
| exit 3 / "some files could not be read" | files changed while reading; snapshot still created |
| `unable to create lock` | another prune/backup is running; wait or `restic unlock` |
| timer did not run | `systemctl list-timers 'restic-*'`, `journalctl -u restic-backup` |
