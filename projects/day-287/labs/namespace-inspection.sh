#!/usr/bin/env bash

# ==============================================================================
# LAB 1 : namespace-inspection.sh
# DAY   : 287 / 1000 (Docker Day 1/30)
# USAGE : ./namespace-inspection.sh
# ==============================================================================

set -euo pipefail

CONTAINER_NAME="namespace-lab"

cleanup() {
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker CLI is not installed on this host." >&2
    exit 1
fi

echo "[+] Launching detached Alpine container..."
docker run -d --name "$CONTAINER_NAME" --hostname isolated-box alpine:3.20 sleep 600 >/dev/null

HOST_PID=$(docker inspect --format '{{.State.Pid}}' "$CONTAINER_NAME")
echo "[+] Container Host PID : $HOST_PID"
echo "[+] Container Hostname : $(docker exec "$CONTAINER_NAME" hostname)"
echo "[+] Host Hostname      : $(hostname)"

if [[ -d "/proc/$HOST_PID/ns" ]]; then
    echo "[+] Container Namespaces (/proc/$HOST_PID/ns):"
    ls -l "/proc/$HOST_PID/ns/"
else
    echo "[INFO] /proc/$HOST_PID/ns not visible from current shell (Docker engine may run in separate VM/WSL distro)."
fi
