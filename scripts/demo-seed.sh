#!/usr/bin/env bash
# Put some data into the demo stack so there is something to back up and restore.
set -euo pipefail
cd "$(dirname "$0")/.."

echo "waiting for databases..."
until docker exec postgres pg_isready -U postgres >/dev/null 2>&1; do sleep 1; done
until docker exec mariadb sh -c 'MYSQL_PWD=demo "$(command -v mariadb || command -v mysql)" -u root -e "select 1"' >/dev/null 2>&1; do sleep 2; done

docker exec -i postgres psql -U postgres -q <<'SQL'
create table if not exists notes(id serial primary key, body text);
insert into notes(body) values ('hello from postgres');
SQL

docker exec -i mariadb sh -c 'MYSQL_PWD=demo "$(command -v mariadb || command -v mysql)" -u root shop' <<'SQL'
create table if not exists items(id int auto_increment primary key, name varchar(50));
insert into items(name) values ('widget');
SQL

mkdir -p demo/data
echo "bind mount file $(date -Iseconds)" > demo/data/note.txt
docker exec web sh -c 'echo "named volume file" > /uploads/hello.txt'
echo "seeded: postgres notes, mariadb items, demo/data/note.txt, volume file /uploads/hello.txt"
