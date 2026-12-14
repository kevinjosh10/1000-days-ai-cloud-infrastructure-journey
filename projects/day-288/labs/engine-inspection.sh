#!/usr/bin/env bash

# ==============================================================================
# LAB 2 : engine-inspection.sh
# DAY   : 288 / 1000 (Docker Day 2/30)
# USAGE : ./engine-inspection.sh
# ==============================================================================

set -euo pipefail

CONTAINER_NAME="day2-nginx"

cleanup() {
    docker rm -f "$CONTAINER_NAME" >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker CLI is not installed on this host." >&2
    exit 1
fi

echo "=== 1. Docker Client & Server Version ==="
docker version

echo ""
echo "=== 2. Filtered Engine Info ==="
docker info | grep -Ei 'Server Version|Storage Driver|Cgroup|Kernel Version|Runtimes|Operating System' || true

echo ""
echo "=== 3. Launching $CONTAINER_NAME ==="
docker run -d --name "$CONTAINER_NAME" nginx:alpine >/dev/null
docker inspect "$CONTAINER_NAME" --format 'ID={{.Id}} Status={{.State.Status}} HostPID={{.State.Pid}} Runtime={{.HostConfig.Runtime}}'

echo ""
echo "=== 4. Docker Runtime Processes ==="
ps -eo pid,ppid,comm,args | grep -E 'dockerd|containerd|containerd-shim|runc' | grep -v grep || true
