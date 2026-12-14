# Day 288 — Docker Engine Architecture & OCI Standards

**Track:** Mastering Docker (Day 2/30)  
**Journey:** Day 288 / 1000

## Execution Chain

```text
Docker CLI -> REST API (/var/run/docker.sock) -> dockerd -> containerd -> containerd-shim -> runc -> Linux Kernel
```

## Quick Start (Linux / WSL with Docker)

```bash
chmod +x labs/engine-inspection.sh
./labs/engine-inspection.sh
```
