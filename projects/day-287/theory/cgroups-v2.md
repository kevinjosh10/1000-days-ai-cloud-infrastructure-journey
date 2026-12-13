# Control Groups (cgroups v2)

cgroups v2 exposes a unified hierarchy at `/sys/fs/cgroup/` (`stat -fc %T /sys/fs/cgroup/` -> `cgroup2fs`).

- **CPU:** `--cpu-shares` (`cpu.weight`, relative under contention) vs `--cpus="1.5"` (`cpu.max`, hard bandwidth quota).
- **Memory:** `--memory="512m"` (`memory.max`, hard limit), `--memory-reservation` (`memory.high`), `--memory-swap`.
- **OOM Killer:** Exceeding `memory.max` triggers SIGKILL (`ExitCode=137`); verify with `docker inspect <c> --format '{{.State.OOMKilled}}'`.
- **PIDs:** `--pids-limit=100` (`pids.max`) prevents fork bombs.
