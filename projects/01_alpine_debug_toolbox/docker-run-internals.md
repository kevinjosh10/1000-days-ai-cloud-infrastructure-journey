# Docker Run Internals: From CLI to Linux Kernel

## 1. Execution Flow

1. **Docker CLI** parses `docker run` flags and sends a REST API request to `dockerd`.
2. **`dockerd`** validates configuration, checks local image cache, and pulls missing layers.
3. **`containerd`** manages image metadata, snapshots, and prepares the **OCI runtime bundle** (`config.json` + `rootfs`).
4. **`containerd-shim`** decouples the container process from `dockerd`/`containerd` lifecycles and maintains stdio/exit status.
5. **`runc`** (OCI Runtime) configures Linux **Namespaces** (`PID`, `NET`, `MNT`, `UTS`, `IPC`, `USER`, `CGROUP`), **cgroups** (CPU, memory, I/O, PIDs), **Capabilities**, **Seccomp**, and **OverlayFS** (`lowerdir`, `upperdir`, `workdir`, `merged`).
6. **`runc`** starts the container process and exits; **`containerd-shim`** supervises it.

## 2. Engineering Insight

A container is not a virtual machine — it is an isolated Linux process whose visibility (`namespaces`) and resource limits (`cgroups`) are enforced directly by the host Linux kernel.
