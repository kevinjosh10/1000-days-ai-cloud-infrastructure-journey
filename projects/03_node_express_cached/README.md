# 03_node_express_cached — Dependency-First Cached Express API

**Journey:** Day 295 / 1000 | **Track:** Mastering Docker (Day 9/30)

## Highlights

- Dependency-first layer ordering (`COPY package.json package-lock.json ./` + `npm ci --omit=dev`) so editing `server.js` reuses the cached dependency layer.
- Strict `.dockerignore` excluding `.git`, `.env`, `node_modules`, logs, and IDE files.
- Non-root runtime (`USER node`) with `COPY --chown=node:node` and HTTP `HEALTHCHECK`.

## Build & Run

```bash
# Generate package-lock.json first if not present:
npm install --package-lock-only

docker build -t node-express-cached:v1 .
docker run -d --name cached-api -p 3000:3000 node-express-cached:v1
curl http://localhost:3000/health
```
