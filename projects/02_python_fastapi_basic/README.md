# 02_python_fastapi_basic — Production FastAPI Microservice

**Journey:** Day 294 / 1000 | **Track:** Mastering Docker (Day 8/30)

## Highlights

- `WORKDIR /app` with `PYTHONDONTWRITEBYTECODE=1` and `PYTHONUNBUFFERED=1`.
- Dependency-first layer caching (`COPY requirements.txt .` before `COPY app/ ./app/`).
- Non-root runtime execution (`USER appuser`).
- Built-in `HEALTHCHECK` polling `http://127.0.0.1:8080/health`.
- Exec-form `CMD` so `uvicorn` runs directly as PID 1 for predictable `SIGTERM` delivery.

## Build & Run

```bash
docker build -t fastapi-production:v1 .
docker run -d --name fastapi-service -p 8080:8080 -e APP_ENV=production fastapi-production:v1
curl http://localhost:8080/health
```
