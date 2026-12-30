# Lab 10 — PostgreSQL with Docker Compose v2

Declarative replacement for manual `docker network`, `docker volume`, and `docker run` commands.

## Files

- `compose.yaml` — PostgreSQL 17 with named volume `postgres_data`, custom bridge network `app_network`, loopback port binding `127.0.0.1:5432:5432`, `pg_isready` healthcheck, resource limits, and `restart: unless-stopped`.

## Usage

```bash
docker compose config
docker compose up -d
docker compose ps
docker compose logs -f db
docker compose exec db psql -U appuser -d appdb
docker compose down      # preserves volume
docker compose down -v   # deletes volume & data
```

## Verification Status

`docker` is not installed on this Windows host; `docker compose config` and live deployment outputs remain `TBD`.
