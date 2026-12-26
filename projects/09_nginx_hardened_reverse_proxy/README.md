# 09_nginx_hardened_reverse_proxy — Custom Hardened Non-Root Nginx

**Journey:** Day 300 / 1000 | **Track:** Mastering Docker (Day 14/30)

## Features

- Custom multi-stage Nginx compilation with SHA-256 verification and unused HTTP modules stripped.
- Non-root execution (`USER nginx`) on unprivileged port `8080` with `STOPSIGNAL SIGQUIT`.
- Read-only rootfs compatible (`/tmp/nginx.pid`, `/tmp/client_temp`, `/tmp/proxy_temp`, logs to `stdout`/`stderr`).

## Build & Run

```bash
docker build --build-arg NGINX_VERSION=1.28.0 --build-arg NGINX_SHA256=<verified-sha256> -t nginx-hardened:1.0 .
docker run --rm --read-only --tmpfs /tmp:rw,noexec,nosuid,size=64m -p 8080:8080 nginx-hardened:1.0
```
