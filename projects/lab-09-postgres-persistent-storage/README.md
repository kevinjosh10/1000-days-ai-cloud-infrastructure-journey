# Lab 9 — PostgreSQL Persistent Storage & Backup/Restore

Demonstrates Docker named volume persistence across container destruction/recreation, plus logical (`pg_dump`) and offline physical (`tar`) backup & restore workflows.

## Files

- `run_lab.sh` — Creates `pgdata`, runs `postgres-v1`, seeds `engineers`, destroys & recreates as `postgres-v2`, verifies rows persist, performs `pg_dump` and stopped tarball backup, restores into `pgdata_restore`, and verifies `postgres-restored`.

## Usage

Run on a Linux/Docker host:

```bash
chmod +x run_lab.sh
./run_lab.sh
```

## Verification Status

`docker` is not installed on this Windows host; live execution outputs remain `TBD` until run on a Docker-enabled host.

## Production Reminders

- Never tar a running PostgreSQL data directory; stop the DB cleanly or use `pg_basebackup`.
- Preserve UID/GID ownership and match PostgreSQL major versions during physical restores.
- Track RPO, RTO, retention, encryption, and periodic restore tests.
