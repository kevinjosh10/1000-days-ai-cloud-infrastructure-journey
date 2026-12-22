# =================================
# STAGE 1: BUILDER
# =================================
FROM golang:1.23-alpine AS builder

WORKDIR /app

COPY go.mod ./
COPY main.go ./

# Compile static Linux binary with stripped symbols
RUN CGO_ENABLED=0 GOOS=linux \
    go build -trimpath -ldflags="-s -w" \
    -o /app/bin/app .

# =================================
# STAGE 2: TEST (CI Target)
# =================================
FROM builder AS test

RUN go test ./...

# =================================
# STAGE 3: PRODUCTION (Zero-Bloat)
# =================================
FROM scratch AS production

COPY --from=builder /app/bin/app /app

USER 65532:65532

EXPOSE 8080

ENTRYPOINT ["/app"]
