#!/usr/bin/env bash

# ==============================================================================
# LAB 4 : overlayfs-cow-lab.sh
# DAY   : 290 / 1000 (Docker Day 4/30)
# USAGE : ./overlayfs-cow-lab.sh
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DEMO_DIR="$(dirname "$SCRIPT_DIR")/overlay-demo"
CONTAINER_NAME="cow-lab"
IMAGE_NAME="overlay-demo:v1"

cleanup() {
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
    docker rmi "$IMAGE_NAME" >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker CLI is not installed on this host." >&2
    exit 1
fi

echo "=== 1. Building $IMAGE_NAME with lower-layer files ==="
docker build -t "$IMAGE_NAME" "$DEMO_DIR"

echo ""
echo "=== 2. Starting $CONTAINER_NAME ==="
docker run -d --name "$CONTAINER_NAME" "$IMAGE_NAME" >/dev/null
docker exec "$CONTAINER_NAME" ls -lh /opt/demo

echo ""
echo "=== 3. Triggering Copy-on-Write on lower-layer file ==="
docker exec "$CONTAINER_NAME" bash -c "echo 'Modified in container' >> /opt/demo/original.txt"
docker exec "$CONTAINER_NAME" cat /opt/demo/original.txt
echo "UpperDir: $(docker inspect "$CONTAINER_NAME" --format '{{.GraphDriver.Data.UpperDir}}')"

echo ""
echo "=== 4. Triggering Whiteout Deletion ==="
docker exec "$CONTAINER_NAME" rm /opt/demo/original.txt
docker exec "$CONTAINER_NAME" ls -la /opt/demo

echo ""
echo "=== 5. Container Writable-Layer Size ==="
docker ps -s --filter "name=$CONTAINER_NAME"
