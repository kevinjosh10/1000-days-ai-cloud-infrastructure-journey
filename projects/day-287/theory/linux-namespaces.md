# Linux Namespaces

Namespaces isolate kernel resource visibility per process group:

| Namespace | Isolates | Inspection |
|---|---|---|
| `PID` | Process IDs (PID 1 inside container vs host PID) | `docker inspect --format '{{.State.Pid}}' <c>` |
| `NET` | Interfaces, IPs, routing tables, sockets, ports | `ip addr`, `ip route` |
| `MNT` | Filesystem mount points | `/proc/<PID>/ns/mnt` |
| `UTS` | Hostname & NIS domain name | `hostname` |
| `IPC` | Shared memory, message queues, semaphores | `ipcs -a` |
| `USER` | UID/GID mapping (e.g. root `0` -> host `100000`) | `id` |

Inspect namespace inodes directly via `/proc/<PID>/ns/` or `lsns -p <PID>`.
