# Lab 8 — Bridge vs Host Benchmarking & DNS Troubleshooting

Compares `bridge` vs `host` network driver throughput using `iperf3` and documents the DNS troubleshooting workflow with `nsenter` and `tcpdump`.

## Files

- `benchmark_bridge_vs_host.sh` — Runs `iperf3` against a `bridge` container and a `host`-networked container (with automatic cleanup).

## Benchmark Recording Sheet

| Metric | Bridge | Host |
|---|---|---|
| Throughput | TBD | TBD |
| TCP Retransmissions | TBD | TBD |
| CPU Utilization | TBD | TBD |
| Latency | TBD | TBD |
| Network Overhead | TBD | TBD |

> Note: Run on a native Linux Docker host using equivalent client-to-server network paths for a fair comparison. Docker/iperf3 are not installed on this Windows host.

## DNS Troubleshooting Workflow

```text
DNS Lookup Fails -> /etc/resolv.conf -> Check DNS Server -> Check Routes -> tcpdump port 53 -> Fix -> Retest (dig/nslookup)
```

Key commands:
```bash
PID=$(docker inspect -f '{{.State.Pid}}' dns-debug)
sudo nsenter -t "$PID" -n ip addr
sudo nsenter -t "$PID" -n ip route
sudo nsenter -t "$PID" -n ss -tulpn
sudo tcpdump -i any port 53
```
