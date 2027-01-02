# Day 21 — Multi-App Production Compose Stack

Five-service Docker Compose stack combining Nginx TLS reverse proxy, dual-homed FastAPI API, async Redis worker, Redis with AOF persistence, and PostgreSQL with file-backed secrets and health-based startup ordering.

## Setup (Local)

```bash
mkdir -p secrets nginx/certs
printf '%s' 'replace_with_strong_password' > secrets/db_password.txt
openssl req -x509 -nodes -days 365 -newkey rsa:2048 \
  -keyout nginx/certs/server.key \
  -out nginx/certs/server.crt \
  -subj "/CN=localhost"
```

## Usage

```bash
docker compose config
docker compose build
docker compose up -d
docker compose ps
curl.exe -k https://localhost/api/health
curl.exe -k https://localhost/api/db-check
curl.exe -k -X POST https://localhost/api/jobs
docker compose logs -f worker
docker compose down      # preserves named volumes
```

## Verification Status

`docker` and `openssl` are not installed on this Windows host; live stack execution, TLS cert generation, network isolation checks, and persistence tests remain `TBD`.
