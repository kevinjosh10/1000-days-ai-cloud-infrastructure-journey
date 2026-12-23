# 06_rust_or_go_distroless — Go Distroless vs Scratch Comparison

**Journey:** Day 297 / 1000 | **Track:** Mastering Docker (Day 11/30)

## Build & Compare

```bash
docker build -t distroless-demo:v1 .
docker build -f Dockerfile.scratch -t scratch-demo:v1 .

docker run -d -p 8080:8080 --name distroless-app distroless-demo:v1
docker run -d -p 8081:8080 --name scratch-app scratch-demo:v1

dive distroless-demo:v1
```
