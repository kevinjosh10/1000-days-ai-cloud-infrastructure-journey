# 07_python_ml_buildkit — Python ML Service with BuildKit & Multi-Stage Wheels

**Journey:** Day 298 / 1000 | **Track:** Mastering Docker (Day 12/30)

## Build & Run

```bash
docker build -t python-ml-buildkit:v1 .
docker run -d --name ml-api -p 8000:8000 python-ml-buildkit:v1
curl http://localhost:8000/predict/10
```

## Multi-Platform Build (AMD64 + ARM64 / AWS Graviton)

```bash
docker buildx build --platform linux/amd64,linux/arm64 -t <username>/python-ml-buildkit:v1 --push .
```
