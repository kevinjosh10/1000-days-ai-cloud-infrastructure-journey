# 01_alpine_debug_toolbox — Lightweight Network & OS Diagnostic Sidecar

**Journey:** Day 293 / 1000 | **Track:** Mastering Docker (Day 7/30 — Week 13 Consolidation)

## Included Utilities

| Package | Purpose | Commands |
|---|---|---|
| `curl` + `ca-certificates` | HTTP/TLS diagnostics | `curl -I https://example.com` |
| `bind-tools` | DNS troubleshooting | `dig`, `nslookup` |
| `tcpdump` | Packet capture | `tcpdump -i any -c 10` |
| `iproute2` | Interfaces, routing, sockets | `ip addr`, `ip route`, `ss -tuln` |
| `jq` | JSON payload inspection | `jq .` |
| `tini` | Lightweight PID 1 init | Signal forwarding & zombie reaping |

## Build & Run

```bash
docker build -t alpine-debug-toolbox:v1.0 .
docker run -it --rm --name debug-toolbox alpine-debug-toolbox:v1.0
```

### Least-Privilege Packet Capture

```bash
docker run --rm -it \
  --cap-drop ALL \
  --cap-add NET_RAW \
  --network host \
  alpine-debug-toolbox:v1.0 \
  tcpdump -i any -c 10
```
