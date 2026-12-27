#!/usr/bin/env bash
set -euo pipefail

cleanup() {
  echo "=== Cleanup ==="
  docker rm -f frontend reverse-proxy database >/dev/null 2>&1 || true
  docker network rm frontend-net backend-net >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "=== 1. Create Isolated Bridge Networks ==="
docker network create --driver bridge frontend-net
docker network create --driver bridge backend-net
docker network ls

echo "=== 2. Start Database (backend-net only, no published port) ==="
docker run -d \
  --name database \
  --network backend-net \
  -e POSTGRES_USER=admin \
  -e POSTGRES_PASSWORD=StrongLabPassword123 \
  -e POSTGRES_DB=production_db \
  postgres:17-alpine

echo "=== 3. Start Frontend (frontend-net only) ==="
docker run -d \
  --name frontend \
  --network frontend-net \
  alpine:3.21 \
  sleep infinity

echo "=== 4. Start Multi-Homed Reverse Proxy ==="
docker run -d \
  --name reverse-proxy \
  --network frontend-net \
  -p 127.0.0.1:8080:80 \
  nginx:alpine
docker network connect backend-net reverse-proxy

echo "=== 5. Test Frontend Isolation ==="
docker exec frontend apk add --no-cache bind-tools busybox-extras >/dev/null
docker exec frontend nslookup reverse-proxy
echo "--- Expecting failure resolving database from frontend ---"
docker exec frontend nslookup database || true
echo "--- Expecting failure connecting to database:5432 from frontend ---"
docker exec frontend nc -zvw3 database 5432 || true

echo "=== 6. Test Reverse Proxy Connectivity ==="
docker exec reverse-proxy apk add --no-cache bind-tools busybox-extras >/dev/null
docker exec reverse-proxy nslookup database
docker exec reverse-proxy nc -zvw3 database 5432

echo "=== 7. Inspect Networks ==="
docker network inspect frontend-net --format '{{range .Containers}}{{.Name}} {{end}}'
docker network inspect backend-net --format '{{range .Containers}}{{.Name}} {{end}}'
