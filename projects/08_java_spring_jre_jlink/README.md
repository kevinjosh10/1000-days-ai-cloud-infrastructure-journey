# 08_java_spring_jre_jlink — Minimal Java Spring Boot Runtime with `jlink` & `hadolint`

**Journey:** Day 299 / 1000 | **Track:** Mastering Docker (Day 13/30)

## Highlights

- Multi-stage build compiling with `maven:3.9.9-eclipse-temurin-21` and generating a custom stripped JRE via `jlink`.
- Ships only `/opt/java` (custom JRE) and `/app/app.jar` into `ubuntu:24.04` running as non-root `USER 10001:10001`.
- Static Dockerfile linting enforced with `.hadolint.yaml` (`failure-threshold: warning`).

## Lint, Build & Run

```bash
hadolint --config .hadolint.yaml Dockerfile
docker build -t java-jlink-demo:1.0 .
docker run -d --name java-jlink-demo -p 8080:8080 java-jlink-demo:1.0
curl http://localhost:8080/health
```
