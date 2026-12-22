# 05_react_nginx_spa — Multi-Stage React/Vite + Nginx SPA

**Journey:** Day 296 / 1000 | **Track:** Mastering Docker (Day 10/30)

## Highlights

- Builder stage (`node:22-alpine`) compiles `dist/` using `npm ci` + `npm run build`.
- Production stage (`nginx:alpine`) ships **only** static assets and custom `nginx.conf` (SPA `try_files` fallback + immutable asset caching) — no Node.js or npm in production.

## Build & Run

```bash
docker build -t react-nginx:v1 .
docker run -d --name react-frontend -p 8081:80 react-nginx:v1
```
