# Lab 12 — Three API Replicas Behind Nginx

Scales a stateless FastAPI `worker` service to 3 replicas on an internal `backend` network behind an `nginx:alpine` reverse proxy with Docker DNS resolution, forwarded headers, WebSocket headers, and rate limiting.

## Architecture

```text
Client -> Nginx (127.0.0.1:8080 -> 80)
             |
        backend (internal)
       /     |     \
  worker-1 worker-2 worker-3
```

## Usage

```bash
docker compose build
docker compose up -d --scale worker=3
docker compose ps
docker compose exec nginx nginx -t
docker compose exec nginx nslookup worker 127.0.0.11
docker compose down
```

## Distribution Test (PowerShell)

```powershell
1..30 | ForEach-Object {
  (curl.exe -s http://localhost:8080/ | ConvertFrom-Json).worker
} | Group-Object | Format-Table Count, Name
```

## Verification Status

`docker` is not installed on this Windows host; live scaling, DNS, and request distribution outputs remain `TBD`.
