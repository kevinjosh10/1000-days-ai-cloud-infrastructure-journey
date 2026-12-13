#!/usr/bin/env bash

# ==============================================================================
# LAB 2 : oom-experiment.sh
# DAY   : 287 / 1000 (Docker Day 1/30)
# USAGE : ./oom-experiment.sh
# ==============================================================================

set -euo pipefail

CONTAINER_NAME="oom-lab"

cleanup() {
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker CLI is not installed on this host." >&2
    exit 1
fi

echo "[+] Running 64MB memory-limited container allocating 256MB..."
docker run \
    --name "$CONTAINER_NAME" \
    --memory=64m \
    --memory-swap=64m \
    python:3.12-alpine \
    python -c "x = bytearray(256 * 1024 * 1024); print('Allocation successful')" || true

echo "[+] Inspecting OOMKilled & ExitCode:"
docker inspect "$CONTAINER_NAME" \
    --format 'OOMKilled={{.State.OOMKilled}} ExitCode={{.State.ExitCode}} Status={{.State.Status}}'
