# 04_go_static_binary — Multi-Stage Go Microservice (`FROM scratch`)

**Journey:** Day 296 / 1000 | **Track:** Mastering Docker (Day 10/30)

## Build Targets

```bash
docker build --target test -t go-microservice:test .
docker build --target production -t go-microservice:v1 .
docker run -d --name go-app -p 8080:8080 go-microservice:v1
curl http://localhost:8080
```
