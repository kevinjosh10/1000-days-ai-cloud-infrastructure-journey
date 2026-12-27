# Lab 7 — Isolated Multi-Network Architecture

Implements a three-tier Docker bridge networking setup where `frontend` cannot directly reach `database`, while a multi-homed `reverse-proxy` bridges both networks.

## Architecture

```text
                  INTERNET
                     |
                     v
               reverse-proxy (nginx:alpine, 127.0.0.1:8080 -> 80)
                  /     \
                 /       \
                v         v
         frontend-net   backend-net
              |              |
              v              v
          frontend       database
        (alpine:3.21) (postgres:17-alpine)
```

## Network Topology

| Container | `frontend-net` | `backend-net` | Published Port |
|---|---|---|---|
| `frontend` | Connected | Not connected | None |
| `reverse-proxy` | Connected | Connected | `127.0.0.1:8080:80` |
| `database` | Not connected | Connected | None |

## Running the Lab

Run on a Linux/Docker host:

```bash
chmod +x run_lab.sh
./run_lab.sh
```

## Expected Test Results

- `frontend` -> `nslookup reverse-proxy`: succeeds via `127.0.0.11`.
- `frontend` -> `nslookup database`: fails (no shared network).
- `frontend` -> `nc -zvw3 database 5432`: fails.
- `reverse-proxy` -> `nslookup database`: succeeds.
- `reverse-proxy` -> `nc -zvw3 database 5432`: `open`.

## Verification Status

`docker` is not installed on this Windows host; live outputs are `TBD` until executed on a Docker-enabled host.

## Security Note

Network segmentation restricts direct connectivity but is not a full authorization or firewall layer. A compromised multi-homed reverse proxy can reach services on both attached networks.
