# Day 292 — Debugging Containers & Resource Observability

**Track:** Mastering Docker (Day 6/30)  
**Journey:** Day 292 / 1000

## Files

- `configs/daemon.json`: Global `json-file` log rotation config (`max-size: 10m`, `max-file: 3`).
- `labs/incident-observability-lab.sh`: Simulates CPU spike, log-flood with rotation, `docker diff`, `docker top`, `docker stats --no-stream`, and `docker events`.
