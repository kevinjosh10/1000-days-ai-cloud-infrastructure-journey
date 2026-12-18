#!/usr/bin/env bash

# ==============================================================================
# LAB 6 : incident-observability-lab.sh
# DAY   : 292 / 1000 (Docker Day 6/30)
# USAGE : ./incident-observability-lab.sh
# ==============================================================================

set -euo pipefail

cleanup() {
    docker rm -f incident-lab log-flood >/dev/null 2>&1 || true
}
trap cleanup EXIT

if ! command -v docker >/dev/null 2>&1; then
    echo "[ERROR] Docker CLI is not installed on this host." >&2
    exit 1
fi

echo "=== 1. Starting incident-lab (1 CPU, 256m RAM) ==="
docker run -d --name incident-lab --cpus="1.0" --memory="256m" alpine \
    sh -c 'while true; do echo "APPLICATION STARTED"; sleep 2; done' >/dev/null

echo "=== 2. Simulating CPU Spike & Inspecting ==="
docker exec -d incident-lab sh -c 'while :; do :; done'
sleep 1
docker stats --no-stream incident-lab
docker top incident-lab

echo "=== 3. Simulating Filesystem Change (docker diff) ==="
docker exec incident-lab sh -c 'echo "unexpected configuration change" > /tmp/debug.txt'
docker diff incident-lab

echo "=== 4. Log-Flood Container with Per-Container Rotation ==="
docker run -d --name log-flood \
    --log-driver=json-file --log-opt max-size=5m --log-opt max-file=3 \
    alpine sh -c 'i=0; while [ $i -lt 50 ]; do echo "ERROR: simulated failure $i"; i=$((i+1)); done; sleep 5' >/dev/null
docker inspect --format '{{json .HostConfig.LogConfig}}' log-flood
docker logs --tail 5 log-flood
