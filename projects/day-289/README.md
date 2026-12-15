# Day 289 — Container Lifecycle & Process Management (PID 1)

**Track:** Mastering Docker (Day 3/30)  
**Journey:** Day 289 / 1000

## Files

- `app.py`: Python application implementing a graceful `SIGTERM` handler.
- `Dockerfile`: Uses exec-form `CMD ["python", "app.py"]` so Python receives `SIGTERM` directly.
- `labs/pid1-experiment.sh`: Reproduces the 10s PID 1 shutdown delay, fixes it with `--init`, and builds/tests `graceful-app`.
