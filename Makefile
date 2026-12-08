ROOT := $(CURDIR)
.DEFAULT_GOAL := help
.PHONY: help install init dump backup prune check snapshots restore-test timers-install timers-remove \
	    container-init container-backup container-prune demo-env demo-up demo-seed demo-backup demo-restore-test demo-down

help: ## Show this help
	@grep -E '^[a-zA-Z_-]+:.*## ' $(MAKEFILE_LIST) | awk -F':.*## ' '{printf "  %-20s %s\n", $$1, $$2}'

install: ## Install restic, create /etc/restic/restic.env (run with sudo)
	./scripts/00-install.sh

init: ## Initialise the restic repository
	./scripts/01-init.sh

dump: ## Dump Postgres/MariaDB containers only
	./scripts/02-dump.sh

backup: ## Dump databases, then back up bind mounts + volumes + dumps
	./scripts/03-backup.sh

prune: ## Apply retention, prune and run a partial check
	./scripts/04-prune.sh

check: ## Full integrity check (reads all data)
	./scripts/05-check.sh

snapshots: ## List snapshots
	./scripts/restic.sh snapshots

restore-test: ## Restore latest dumps to a temp dir and verify them
	./scripts/06-restore-test.sh

timers-install: ## Install nightly backup + weekly prune systemd timers
	sudo sh -c 'for u in restic-backup restic-prune; do for e in service timer; do sed "s|@ROOT@|$(ROOT)|g" systemd/$$u.$$e > /etc/systemd/system/$$u.$$e; done; done'
	sudo systemctl daemon-reload
	sudo systemctl enable --now restic-backup.timer restic-prune.timer
	systemctl list-timers 'restic-*'

timers-remove: ## Remove the systemd timers
	-sudo systemctl disable --now restic-backup.timer restic-prune.timer
	sudo rm -f /etc/systemd/system/restic-backup.* /etc/systemd/system/restic-prune.*
	sudo systemctl daemon-reload

container-init: ## Init repository using the restic container
	docker compose run --rm restic init

container-backup: ## Same as backup, but restic runs in a container
	./scripts/03-backup-container.sh

container-prune: ## Retention + prune in a container
	docker compose run --rm restic prune

demo-env: ## Create config/restic.env pointing at a local demo repo
	mkdir -p config demo/data demo/repo
	@echo 'RESTIC_REPOSITORY=$(ROOT)/demo/repo' > config/restic.env
	@echo 'RESTIC_PASSWORD=demo-password-change-me' >> config/restic.env
	@echo 'BACKUP_HOST=demo-host' >> config/restic.env
	@echo 'BACKUP_TAG=docker' >> config/restic.env
	@echo 'BACKUP_PATHS=$(ROOT)/demo/data' >> config/restic.env
	@echo 'INCLUDE_DOCKER_VOLUMES=true' >> config/restic.env
	@echo 'DUMP_DIR=/var/backups/restic-dumps' >> config/restic.env
	@echo 'PG_CONTAINERS=postgres' >> config/restic.env
	@echo 'MYSQL_CONTAINERS=mariadb' >> config/restic.env
	@echo 'RESTORE_VERIFY_PG=true' >> config/restic.env
	chmod 600 config/restic.env
	@echo "wrote config/restic.env (demo)"

demo-up: demo-env ## Start the demo stack (postgres, mariadb, nginx)
	docker compose -f demo/compose.yaml up -d

demo-seed: ## Put sample data in the demo stack
	./scripts/demo-seed.sh

demo-backup: ## Init + back up the demo stack (needs root to read volumes)
	sudo ./scripts/01-init.sh
	sudo ./scripts/03-backup.sh
	sudo ./scripts/restic.sh snapshots

demo-restore-test: ## Verify the demo backup restores
	sudo ./scripts/06-restore-test.sh

demo-down: ## Stop the demo stack and delete its volumes
	docker compose -f demo/compose.yaml down -v
