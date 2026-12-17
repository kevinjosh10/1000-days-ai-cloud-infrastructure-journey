#!/usr/bin/env bash

# ==============================================================================
# LAB 5 : local-registry-lab.sh
# DAY   : 291 / 1000 (Docker Day 5/30)
# USAGE : ./local-registry-lab.sh
# ==============================================================================

set -euo pipefail

REGISTRY_CONTAINER="local-registry"
REGISTRY_PORT="5000"

cleanup() {
    docker rm -f "$REGISTRY_CONTAINER" >/dev/null 2>&1 || true
}
trap cleanup EXIT

for cmd in docker curl; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        echo "[ERROR] Required command not found: $cmd" >&2
        exit 1
    fi
done

echo "=== 1. Starting Private Registry ($REGISTRY_CONTAINER on :$REGISTRY_PORT) ==="
docker run -d --name "$REGISTRY_CONTAINER" -p "${REGISTRY_PORT}:5000" registry:2 >/dev/null
sleep 2

echo "=== 2. Health Check /v2/ ==="
curl -fsS "http://localhost:${REGISTRY_PORT}/v2/" && echo ""

echo "=== 3. Pulling, Tagging & Pushing nginx:1.27 ==="
docker pull nginx:1.27
docker tag nginx:1.27 "localhost:${REGISTRY_PORT}/nginx:v1.27"
docker tag nginx:1.27 "localhost:${REGISTRY_PORT}/nginx:stable"
docker push "localhost:${REGISTRY_PORT}/nginx:v1.27"
docker push "localhost:${REGISTRY_PORT}/nginx:stable"

echo "=== 4. Querying Registry HTTP V2 API ==="
curl -fsS "http://localhost:${REGISTRY_PORT}/v2/_catalog" && echo ""
curl -fsS "http://localhost:${REGISTRY_PORT}/v2/nginx/tags/list" && echo ""

DIGEST=$(curl -sSI -H "Accept: application/vnd.docker.distribution.manifest.v2+json" \
    "http://localhost:${REGISTRY_PORT}/v2/nginx/manifests/v1.27" |
    awk -F': ' '/Docker-Content-Digest/ { gsub(/\r/, "", $2); print $2 }')

echo "Manifest Digest: ${DIGEST:-unavailable}"
if [[ -n "${DIGEST:-}" ]]; then
    docker image rm "localhost:${REGISTRY_PORT}/nginx:v1.27" >/dev/null 2>&1 || true
    docker pull "localhost:${REGISTRY_PORT}/nginx@${DIGEST}"
fi
