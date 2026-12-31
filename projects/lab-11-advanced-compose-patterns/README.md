# Lab 11 — Advanced Docker Compose Patterns

Multi-environment Compose stack demonstrating YAML anchors, profiles, Compose Watch, and file-backed secrets.

## Setup

Before running, create your local secret file (ignored by Git):

```bash
mkdir -p secrets
printf '%s' 'replace_with_strong_password' > secrets/db_password.txt
```

## Usage

```bash
# Development (auto-loads compose.override.yaml)
docker compose config
docker compose up -d --build
docker compose up --watch

# Optional profiles
docker compose --profile debug up -d
docker compose --profile monitoring up -d

# Production (explicitly excludes compose.override.yaml)
docker compose -f compose.yaml -f compose.prod.yaml config
docker compose -f compose.yaml -f compose.prod.yaml up -d
```

## Verification Status

`docker` is not installed on this Windows host; `docker compose config` and live deployment outputs remain `TBD`.
