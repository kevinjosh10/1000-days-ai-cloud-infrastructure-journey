#!/usr/bin/env bash

# ==============================================================================
# LAB 3 : pid1-experiment.sh
# DAY   : 289 / 1000 (Docker Day 3/30)
# USAGE : ./pid1-experiment.sh
# ==============================================================================

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_DIR="$(dirname "$SCRIPT_DIR")"

cleanup() {
    docker rm -f pid1-bad pid1-fixed graceful-container >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker CLI is not installed on this host." >&2
    exit 1
fi

echo "=== Part A & B: Reproducing PID 1 10s Shutdown Delay ==="
docker run -d --name pid1-bad python:3.12-alpine \
    python -c "import time; print('Application started as PID 1', flush=True); time.sleep(3600)" >/dev/null
time docker stop pid1-bad

echo ""
echo "=== Part C: Fixing with Docker --init (Tini) ==="
docker run -d --init --name pid1-fixed python:3.12-alpine \
    python -c "import time; print('Application running under init', flush=True); time.sleep(3600)" >/dev/null
time docker stop pid1-fixed

echo ""
echo "=== Part D: Graceful SIGTERM Handler (Exec Form) ==="
docker build -t graceful-app "$PROJECT_DIR"
docker run -d --init --name graceful-container graceful-app >/dev/null
sleep 1
docker stop graceful-container
docker logs graceful-container
