#!/usr/bin/env bash
set -euo pipefail

cleanup() {
  echo "=== Cleanup ==="
  docker rm -f bridge-server host-server >/dev/null 2>&1 || true
  docker network rm benchmark_net >/dev/null 2>&1 || true
}
trap cleanup EXIT

echo "=== 1. Bridge Network Benchmark ==="
docker network create benchmark_net
docker run -d --name bridge-server --network benchmark_net -p 5201:5201 networkstatic/iperf3 -s
sleep 2
docker run --rm --network benchmark_net networkstatic/iperf3 -c bridge-server -t 20

echo "=== 2. Host Network Benchmark (native Linux) ==="
docker run -d --name host-server --network host networkstatic/iperf3 -s
sleep 2
docker run --rm --network host networkstatic/iperf3 -c 127.0.0.1 -t 20
