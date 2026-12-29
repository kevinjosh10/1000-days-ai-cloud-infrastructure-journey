#!/usr/bin/env bash
set -euo pipefail

BACKUP_DIR="$(pwd)/backups"

cleanup() {
  echo "=== Cleanup ==="
  docker rm -f postgres-v1 postgres-v2 postgres-restored >/dev/null 2>&1 || true
  docker volume rm pgdata pgdata_restore >/dev/null 2>&1 || true
  rm -rf "${BACKUP_DIR}" cloud_db_backup.sql
}
trap cleanup EXIT

echo "=== 1. Create Named Volume & Start postgres-v1 ==="
docker volume create pgdata
docker run -d \
  --name postgres-v1 \
  -e POSTGRES_USER=cloudadmin \
  -e POSTGRES_PASSWORD=CloudLab123 \
  -e POSTGRES_DB=cloud_db \
  -p 127.0.0.1:5432:5432 \
  --mount type=volume,src=pgdata,dst=/var/lib/postgresql/data \
  postgres:17

echo "=== Waiting for PostgreSQL ==="
until docker exec postgres-v1 pg_isready -U cloudadmin -d cloud_db >/dev/null 2>&1; do sleep 1; done

echo "=== 2. Seed Data ==="
docker exec postgres-v1 psql -U cloudadmin -d cloud_db -c "
CREATE TABLE engineers (id SERIAL PRIMARY KEY, name VARCHAR(100), specialization VARCHAR(100));
INSERT INTO engineers (name, specialization) VALUES
  ('Kevin', 'Cloud Infrastructure'),
  ('Alex', 'DevOps Engineering'),
  ('John', 'Distributed Systems');
SELECT * FROM engineers;"

echo "=== 3. Destroy Container & Recreate postgres-v2 ==="
docker rm -f postgres-v1
docker run -d \
  --name postgres-v2 \
  -e POSTGRES_USER=cloudadmin \
  -e POSTGRES_PASSWORD=CloudLab123 \
  -e POSTGRES_DB=cloud_db \
  -p 127.0.0.1:5432:5432 \
  --mount type=volume,src=pgdata,dst=/var/lib/postgresql/data \
  postgres:17
until docker exec postgres-v2 pg_isready -U cloudadmin -d cloud_db >/dev/null 2>&1; do sleep 1; done
docker exec postgres-v2 psql -U cloudadmin -d cloud_db -c "SELECT * FROM engineers;"

echo "=== 4. Logical Backup (pg_dump) ==="
docker exec postgres-v2 pg_dump -U cloudadmin -d cloud_db > cloud_db_backup.sql
ls -lh cloud_db_backup.sql

echo "=== 5. Offline Physical Backup (tar) & Restore ==="
docker stop postgres-v2
mkdir -p "${BACKUP_DIR}"
docker run --rm --volumes-from postgres-v2 -v "${BACKUP_DIR}:/backup" alpine \
  tar -czf /backup/pgdata-backup.tar.gz -C /var/lib/postgresql/data .

docker volume create pgdata_restore
docker run --rm -v pgdata_restore:/restore -v "${BACKUP_DIR}:/backup:ro" alpine \
  tar -xzf /backup/pgdata-backup.tar.gz -C /restore

docker run -d \
  --name postgres-restored \
  -e POSTGRES_USER=cloudadmin \
  -e POSTGRES_PASSWORD=CloudLab123 \
  -e POSTGRES_DB=cloud_db \
  -p 127.0.0.1:5433:5432 \
  --mount type=volume,src=pgdata_restore,dst=/var/lib/postgresql/data \
  postgres:17
until docker exec postgres-restored pg_isready -U cloudadmin -d cloud_db >/dev/null 2>&1; do sleep 1; done
docker exec postgres-restored psql -U cloudadmin -d cloud_db -c "SELECT * FROM engineers;"
