# Month 4: Docker & Container Architecture for Cloud Infrastructure Engineers — Mastery Roadmap

> **Goal:** Move beyond basic `docker run` commands to deeply understand Linux container internals, engineer ultra-lean multi-stage production Dockerfiles, design isolated multi-container networks and persistent storage stacks, and harden container runtimes to enterprise security standards.

---

## 📅 Roadmap Overview

**Schedule:** 13-12-2026 to 11-01-2027 (30 Days Intensive)  
**Time Commitment:** 25–28 hours/week (~3.5–4 hours/day)  
**Deliverable:** 10 optimized, security-scanned production Dockerfiles + 3 full-stack projects published in a GitHub repository (`production-docker-stacks`).

| Phase | Duration & Dates | Focus Area | Key Concepts & Output |
|---|---|---|---|
| **Week 13** | Days 1–7 (13-12-2026 to 19-12-2026) | Container Internals & Image Architecture | Namespaces, cgroups v2, OverlayFS, `containerd`/`runc`, OCI specs, layer anatomy, registries |
| **Week 14** | Days 8–14 (20-12-2026 to 26-12-2026) | Production Dockerfiles & Build Optimization | BuildKit, layer caching, multi-stage builds, distroless/`scratch`, `.dockerignore`, `hadolint`, `dive` |
| **Week 15** | Days 15–21 (27-12-2026 to 02-01-2027) | Docker Networking, Storage & Compose | Bridge/host/none/macvlan, `127.0.0.11` DNS, volumes vs bind mounts vs `tmpfs`, Compose v2 stacks |
| **Week 16** | Days 22–28 (03-01-2027 to 09-01-2027) | Container Security & Runtime Hardening | Non-root `USER`, capability dropping, read-only rootfs, Trivy/Scout CVE scanning, SBOMs, secrets |
| **Capstones** | Days 29–30 (10-01-2027 to 11-01-2027) | Synthesis, AI/GPU Containers & CI/CD Polish | Full revision drills, NVIDIA Container Toolkit / AI inference stack, CI image scanning & GitHub release |

---

## 📚 Core Resources & Tooling

- **Primary Reference:** *Docker Deep Dive* (Nigel Poulton) — Chapters 1–10
- **Official Specification:** [Docker Documentation](https://docs.docker.com/) & [OCI Runtime/Image Specs](https://opencontainers.org/)
- **Hands-On Labs:** [Docker Labs](https://github.com/docker/labs) & [Play with Docker](https://labs.play-with-docker.com/)
- **Inspection, Linting & Security Tooling:**
  - `hadolint` (Dockerfile static analyzer & best-practice linter)
  - `dive` (interactive layer-by-layer image size & wasted-space explorer)
  - `trivy` and `docker scout` (CVE vulnerability scanning & SBOM generation)
  - `docker buildx` with BuildKit enabled (`DOCKER_BUILDKIT=1`)

---

## Week 13: Container Concepts, Linux Internals & Image Anatomy (13-12-2026 to 19-12-2026)

### Day 1 (13-12-2026): Containers vs. VMs & The Linux Kernel Foundations
- Virtual Machines (hypervisor, guest OS overhead) vs. Containers (shared host kernel, process-level isolation)
- Why "a container is just a specially isolated Linux process"
- **Linux Namespaces** (isolation of *what a process can see*):
  - `pid` (process IDs; container PID 1), `net` (network interfaces, routing tables, ports), `mnt` (filesystem mount points), `uts` (hostname), `ipc` (shared memory), `user` (UID/GID mapping)
- **Control Groups — cgroups v2** (limitation of *what a process can use*):
  - CPU shares/quotas (`--cpus`), memory hard/soft limits (`--memory`, OOM killer behavior), PIDs limit (`--pids-limit`)
- Inspecting container processes from the host (`ps aux`, `/proc/<pid>/ns/`, `lsns`)
- **Lab 1:** Manually launch a container, locate its PID on the host, inspect its namespaces, and verify OOM termination under a strict `--memory` cap.

### Day 2 (14-12-2026): The Docker Engine Architecture & OCI Standards
- Client-Server architecture: `docker` CLI $\rightarrow$ REST API $\rightarrow$ `dockerd` (Docker Daemon)
- Under the hood execution chain: `dockerd` $\rightarrow$ `containerd` $\rightarrow$ `containerd-shim` $\rightarrow$ `runc`
- Open Container Initiative (OCI):
  - OCI Image Specification (manifest, config JSON, filesystem tarballs)
  - OCI Runtime Specification (`config.json` consumed by `runc`)
- Why `containerd-shim` enables daemonless container survival during `dockerd` restarts/upgrades
- **Lab 2:** Inspect `docker version`, `docker info`, trace `containerd` and `runc` processes during `docker run`, and view raw OCI runtime state.

### Day 3 (15-12-2026): Container Lifecycle & Process Management (PID 1)
- Container states: `created`, `running`, `paused`, `restarting`, `exited`, `dead`
- Essential lifecycle commands: `run`, `create`, `start`, `stop`, `kill`, `pause`, `rm`, `prune`
- **The PID 1 Problem:**
  - How Linux treats PID 1 differently (ignores default `SIGTERM`/`SIGINT` handlers unless explicitly registered)
  - Zombie process reaping (`--init` / `tini` vs `dumb-init`)
  - Graceful shutdown flow: `SIGTERM` $\rightarrow$ grace period (`--stop-timeout`) $\rightarrow$ `SIGKILL`
- Foreground (`exec`, `attach`) vs detached (`-d`) execution and log streaming (`docker logs -f --tail`)
- **Lab 3:** Reproduce a container that hangs for 10 seconds on `docker stop` due to PID 1 signal swallowing, then fix it with `--init` and proper `exec` invocation.

### Day 4 (16-12-2026): Image Architecture, Union Filesystems & OverlayFS
- Images vs. Containers: immutable read-only stacked layers + thin ephemeral writable container layer
- Content-addressable storage: SHA-256 layer digests (`sha256:...`), manifest lists, and multi-arch manifests (`linux/amd64`, `linux/arm64`)
- **OverlayFS Deep Dive:**
  - `lowerdir` (read-only image layers), `upperdir` (writable container layer), `merged` (unified view), `workdir`
  - **Copy-on-Write (CoW)** semantics: why modifying a 500MB file from a lower layer copies the whole file up, and why deleting a file creates a *whiteout* file (still consuming space in the image!)
- Inspecting raw layers on disk (`/var/lib/docker/overlay2`) and via `docker history` / `docker inspect`
- **Lab 4:** Run a container, modify/delete files, and inspect the `upperdir` and `lowerdir` on the host filesystem to observe Copy-on-Write and whiteout files firsthand.

### Day 5 (17-12-2026): Registries, Tagging Strategies & Distribution
- Registry hierarchy: Registry host (`ghcr.io`, `123456.dkr.ecr.us-east-1.amazonaws.com`) / Namespace / Repository : Tag (or `@sha256:digest`)
- Image tagging anti-patterns: Why `:latest` is dangerous in production deployments
- Immutable tagging strategies: Semantic Versioning (`v1.4.2`), Git SHA (`git-a1b2c3d`), and digest pinning (`@sha256:...`)
- Registry operations: `docker login`, `pull`, `tag`, `push`, manifest inspection (`docker manifest inspect`)
- Saving/loading offline image tarballs (`docker save` vs `docker export`)
- **Lab 5:** Stand up a local private registry (`registry:2`), push versioned and digest-pinned images, and inspect the registry HTTP v2 API catalog.

### Day 6 (18-12-2026): Debugging Containers & Resource Observability
- Live container diagnostics: `docker exec -it`, `docker top`, `docker stats`, `docker diff`, `docker events`
- Debugging minimal/distroless containers that lack a shell (`sh`/`bash`) using ephemeral sidecar debugging (`docker run --pid=container:<id> --net=container:<id>`)
- Log drivers: `json-file` (default), `journald`, `fluentd`, `awslogs`
- Preventing disk exhaustion from container logs: configuring `max-size` and `max-file` log rotation in `/etc/docker/daemon.json`
- **Lab 6:** Simulate a CPU spike and log-flood incident inside a container, diagnose it with `docker stats`/`docker diff`, and configure global JSON log rotation.

### Day 7 (19-12-2026): Week 13 Consolidation & Internals Audit
- Complete review of Chapters 1–5 of *Docker Deep Dive* (Engine, Images, Containers, OCI)
- Write a summary architecture note mapping `docker run` step-by-step from CLI call to `runc` namespace setup and OverlayFS mount
- **Production Dockerfile #1:** `01_alpine_debug_toolbox/Dockerfile` — A lightweight network & OS diagnostic container (`curl`, `dig`, `tcpdump`, `iproute2`, `jq`, `tini`) built for sidecar debugging.

---

## Week 14: Production Dockerfiles, Multi-Stage Builds & Optimization (20-12-2026 to 26-12-2026)

### Day 8 (20-12-2026): Dockerfile Instruction Semantics & Execution
- Core instructions: `FROM`, `WORKDIR`, `COPY` vs `ADD`, `RUN`, `ENV`, `ARG`, `EXPOSE`, `USER`, `VOLUME`, `HEALTHCHECK`
- Build-time (`ARG`) vs Run-time (`ENV`) variables and scope rules across `FROM` blocks
- **Shell Form vs Exec Form:**
  - `CMD ["app", "--port", "8080"]` (Exec form: PID 1 receives signals, no shell overhead) vs `CMD app --port 8080` (Shell form: wraps in `/bin/sh -c`, breaks `SIGTERM`)
- **`ENTRYPOINT` vs `CMD` interaction matrix:** Designing configurable CLI tools vs fixed service containers
- **Production Dockerfile #2:** `02_python_fastapi_basic/Dockerfile` — Production FastAPI microservice using `exec` form `CMD`, explicit `WORKDIR`, and `HEALTHCHECK`.

### Day 9 (21-12-2026): Build Context, `.dockerignore` & Layer Caching Mechanics
- How the Docker client sends the **build context** to the daemon (and why forgetting `.dockerignore` destroys build speed and leaks `.git`/`.env` secrets)
- Layer caching rules: invalidation cascade (one changed `COPY` invalidates every subsequent layer)
- Dependency-first ordering pattern: copy `package.json`/`requirements.txt`/`go.mod` $\rightarrow$ install deps $\rightarrow$ copy source code
- Consolidating `RUN` instructions (`&&`) and cleaning package manager caches (`rm -rf /var/lib/apt/lists/*`, `--no-cache`) in the **same layer**
- **Production Dockerfile #3:** `03_node_express_cached/Dockerfile` — Node.js REST API optimized with strict `.dockerignore` and dependency-first layer caching (`npm ci --omit=dev`).

### Day 10 (22-12-2026): Multi-Stage Builds (Zero-Bloat Production Images)
- The problem with single-stage builds: shipping compilers (`gcc`), SDKs, build tools, and source tests into production
- Multi-stage syntax: `FROM golang:1.23 AS builder` $\rightarrow$ `COPY --from=builder /app/bin /usr/local/bin/app`
- Copying artifacts from external images (`COPY --from=nginx:alpine ...`)
- Targeting specific stages during dev/CI (`docker build --target test .`)
- **Production Dockerfiles #4 & #5:**
  - `04_go_static_binary/Dockerfile` — Compiles a static Go microservice (`CGO_ENABLED=0`) and packages it into a tiny production stage.
  - `05_react_nginx_spa/Dockerfile` — Compiles a React/Vite bundle in Node stage and serves static assets via a stripped-down Nginx Alpine stage.

### Day 11 (23-12-2026): Base Image Selection — Debian vs Alpine vs Distroless vs Scratch
- Comparative trade-offs:
  - **Debian/Ubuntu (`-slim`):** `glibc` compatibility, predictable DNS/Python wheel behavior, larger footprint (~75–120 MB)
  - **Alpine Linux:** `musl libc` + BusyBox, ultra-small (~7 MB), occasional C-extension compilation/DNS edge cases
  - **Google Distroless (`gcr.io/distroless/...`):** Contains *only* app + runtime dependencies—no shell, no `apk`/`apt`, minimal attack surface
  - **`scratch`:** 0-byte empty base image for statically linked Go/Rust/C++ binaries
- Deep image inspection with **`dive`**: measuring image efficiency percentage and tracking wasted bytes across layers
- **Production Dockerfile #6:** `06_rust_or_go_distroless/Dockerfile` — Static binary compiled in builder and deployed to `gcr.io/distroless/static-debian12:nonroot`.

### Day 12 (24-12-2026): BuildKit Internals, Cache Mounts & Cross-Platform Builds
- Enabling and understanding **BuildKit** (parallel stage execution, skipped unused stages, better garbage collection)
- BuildKit cache mounts (`RUN --mount=type=cache,target=/root/.cache/pip` or `/go/pkg/mod` or `/root/.npm`) to persist package caches across builds without bloating the image
- BuildKit secret mounts (`RUN --mount=type=secret,id=npmrc`) so private repo tokens never leak into image layers or `docker history`
- Multi-architecture builds with `docker buildx build --platform linux/amd64,linux/arm64` (Graviton/ARM cloud cost optimization)
- **Production Dockerfile #7:** `07_python_ml_buildkit/Dockerfile` — Data/ML Python service utilizing BuildKit `pip` cache mounts and multi-stage wheel building for dramatic size and speed gains.

### Day 13 (25-12-2026): Dockerfile Linting (`hadolint`) & Build Anti-Patterns
- Installing and integrating **`hadolint`** into your workflow (ShellCheck for `RUN` commands + Dockerfile rule checks)
- Top production anti-patterns to eliminate:
  - Unpinned base image versions or `apt-get upgrade` in Dockerfiles
  - Using `curl | bash` without checksum verification
  - Leaving `sudo`, `ssh`, or interactive tools in production images
  - Incorrectly using `VOLUME` in a Dockerfile during build phases
- **Production Dockerfile #8:** `08_java_spring_jre_jlink/Dockerfile` — Java application using a full JDK builder + `jlink` custom minimal JRE runtime, passing `hadolint` with zero warnings.

### Day 14 (26-12-2026): Week 14 Consolidation & Size Optimization Sprint
- **Project 1 (Core Deliverable — Optimized Docker Images Benchmark):**
  - Take 3 unoptimized baseline apps (Python, Node.js, Go/Java) averaging 800MB–1.2GB
  - Refactor each using multi-stage builds, `.dockerignore`, BuildKit cache mounts, and slim/distroless bases
  - Document before/after image size, layer count, build time, and `dive` efficiency score in a comparative `BENCHMARKS.md` table
- **Production Dockerfile #9:** `09_nginx_hardened_reverse_proxy/Dockerfile` — Custom Nginx reverse proxy with stripped modules, non-root user binding on port 8080, and zero `hadolint` alerts.

---

## Week 15: Docker Networking, Storage & Multi-App Compose (27-12-2026 to 02-01-2027)

### Day 15 (27-12-2026): Docker Networking Fundamentals & The `bridge` Driver
- Container Network Model (CNM): Sandbox, Endpoint, Network
- Inspecting Linux network plumbing created by Docker: `veth` pairs, Linux bridges (`docker0`), and `iptables` NAT/MASQUERADE rules
- **Default `bridge` vs User-Defined `bridge`:**
  - Why you should **never** use the default `bridge` in production (no automatic DNS resolution, flat unisolated network)
  - User-defined bridge benefits: automatic service discovery via embedded DNS (`127.0.0.11`), network-level segmentation
- Port publishing (`-p HOST:CONTAINER`, `-P`) and binding safely to loopback (`-p 127.0.0.1:5432:5432`)
- **Lab 7:** Create two isolated user-defined bridge networks (`frontend-net`, `backend-net`), attach a multi-homed reverse proxy to both, and verify the frontend cannot directly reach the database.

### Day 16 (28-12-2026): Advanced Network Drivers (`host`, `none`, `macvlan`, `overlay`)
- `host` network driver: shares host network namespace directly (zero NAT overhead, max throughput, port collision risk)
- `none` network driver: complete network isolation (air-gapped batch processing / security sandboxes)
- `macvlan` & `ipvlan`: assigning containers direct MAC/IP addresses on the physical LAN (legacy systems / network monitoring)
- `overlay` network concepts: VXLAN encapsulation across multiple Docker hosts (Swarm / multi-node fundamentals)
- Troubleshooting container networking: `docker network inspect`, `nsenter -t <pid> -n`, `ss -tulpn`, `tcpdump` inside container namespaces
- **Lab 8:** Benchmark latency/throughput between `bridge` and `host` modes, and troubleshoot a broken container DNS query using `nsenter` and `dig`.

### Day 17 (29-12-2026): Persistent Storage — Volumes, Bind Mounts & `tmpfs`
- Why ephemeral container writable layers lose data on container recreation
- **Three Storage Mechanisms Compared:**
  - **Named Volumes (`-v pgdata:/var/lib/postgresql/data`):** Managed by Docker (`/var/lib/docker/volumes/`), OS-agnostic, safe for production DBs, driver-extensible (NFS/EBS)
  - **Bind Mounts (`--mount type=bind,src=...,dst=...`):** Direct host path mapping; ideal for local dev live-reload and mounting host configs (`/etc/localtime`, read-only `:ro`)
  - **`tmpfs` Mounts (`--mount type=tmpfs`):** In-memory ephemeral storage (zero disk I/O, ideal for temporary secrets or high-speed scratch space)
- File ownership (`UID`/`GID`) mismatches between host bind mounts and container users, and how to fix them cleanly
- **Lab 9:** Deploy PostgreSQL with a named volume, insert records, destroy the container, attach a new version container to the same volume, and execute a live backup/restore tarball pipeline.

### Day 18 (30-12-2026): Docker Compose v2 Architecture & Service Orchestration
- Modern `compose.yaml` specification (omitting obsolete `version:` keys)
- Core service blocks: `build`, `image`, `ports`, `environment`, `env_file`, `volumes`, `networks`, `restart` policies (`unless-stopped`, `on-failure`)
- **Startup Ordering vs Readiness (`depends_on`):**
  - Why `depends_on: [db]` only waits for the container to *start*, not for Postgres to accept connections
  - Implementing `healthcheck` + `depends_on: db: condition: service_healthy`
- Resource limits in Compose (`deploy.resources.limits.cpus` / `memory`)
- **Lab 10:** Convert a manual 4-command `docker network` + `docker volume` + `docker run` setup into a clean, declarative `compose.yaml`.

### Day 19 (31-12-2026): Advanced Docker Compose Patterns for Environments
- Multi-environment workflows: `compose.yaml` + `compose.override.yml` (dev) + `compose.prod.yml` (`docker compose -f ...`)
- **Compose Profiles (`profiles: ["debug", "monitoring"]`):** Selectively spinning up tools (like Adminer, Prometheus, or Grafana) only when requested
- **Docker Compose Watch (`develop.watch`):** Automated hot-reloading, file syncing (`sync`), and rebuild triggers (`rebuild`) for rapid local development
- Anchors and YAML aliases (`x-common: &common`) to eliminate configuration duplication
- Compose Secrets (`secrets:`) vs `.env` files (avoiding plaintext secrets in `docker inspect`)
- **Lab 11:** Build a Compose stack using YAML anchors, `profiles` for optional observability services, and Compose `secrets` mounted into `/run/secrets/`.

### Day 20 (01-01-2027): Reverse Proxies, TLS Termination & Inter-Container Load Balancing
- Scaling stateless worker containers (`docker compose up --scale worker=3`)
- How Docker's internal DNS round-robins across scaled service replicas
- Putting **Nginx / Traefik** in front of multi-container applications (path routing, WebSocket proxying, TLS termination, rate limiting)
- Passing real client IP headers (`X-Forwarded-For`, `X-Real-IP`) cleanly through the bridge network
- **Lab 12:** Deploy a scaled backend API (3 replicas) behind an Nginx reverse proxy on an isolated network, verifying load distribution and healthcheck failover.

### Day 21 (02-01-2027): Week 15 Consolidation — Multi-App Production Compose Stack
- **Project 2 (Core Deliverable — Multi-App Production Stack):**
  - Build a realistic 5-service production-like stack in `compose.yaml`:
    1. **Nginx Reverse Proxy** (public-facing on `frontend-net`, routes `/api` and `/`, terminates TLS)
    2. **API Backend** (FastAPI or Node.js, non-root, dual-homed on `frontend-net` & `backend-net`, healthchecked)
    3. **Async Worker** (consumes jobs from Redis, no exposed ports, `backend-net` only)
    4. **Redis Cache/Broker** (`backend-net` only, persistent AOF volume)
    5. **PostgreSQL Database** (`backend-net` only, named volume, `pg_isready` healthcheck, Docker `secrets` for DB password)
  - Verify network isolation, persistent survival across `docker compose down`, and clean startup ordering.

---

## Week 16: Container Security, Scanning & Runtime Hardening (03-01-2027 to 09-01-2027)

### Day 22 (03-01-2027): Container Threat Model & Non-Root Execution
- Understanding the container breakout surface (shared kernel, root inside container = root on host unless mapped)
- **The Golden Rule of Container Security:** Never run application workloads as `USER root` (UID 0)
- Creating deterministic non-root system users/groups in Alpine (`addgroup -S` / `adduser -S`) and Debian (`groupadd -r` / `useradd -r`)
- Fixing file permissions with `COPY --chown=appuser:appgroup` instead of an extra `RUN chown -R` layer (preventing image size doubling under Copy-on-Write!)
- **Lab 13:** Audit a root-running container, demonstrate why `docker.sock` mounting (`-v /var/run/docker.sock:/var/run/docker.sock`) equals full host root compromise, and refactor to non-root.

### Day 23 (04-01-2027): Linux Capabilities, `no-new-privileges` & Read-Only Filesystems
- **Linux Capabilities:** Breaking root power into granular privileges (`CAP_NET_BIND_SERVICE`, `CAP_SYS_ADMIN`, `CAP_CHOWN`, `CAP_NET_RAW`)
- Least-privilege execution: `--cap-drop=ALL` and selectively adding back only what's strictly required (`--cap-add=NET_BIND_SERVICE`, or binding to port >1024 to need zero caps)
- Preventing privilege escalation (`--security-opt=no-new-privileges:true`)
- **Immutable Containers (`--read-only`):** Mounting the container root filesystem read-only + pairing with explicit `tmpfs` mounts for `/tmp` and `/run`
- **Lab 14:** Harden a web service container to run with `--read-only`, `--cap-drop=ALL`, `--security-opt=no-new-privileges:true`, and minimal `tmpfs` mounts.

### Day 24 (05-01-2027): Rootless Docker, User Namespaces, Seccomp & AppArmor
- **Rootless Docker vs User Namespace Remapping (`userns-remap`):** Running `dockerd` completely without root privileges on the host
- **Seccomp (Secure Computing Mode):** How Docker's default seccomp profile blocks ~44 dangerous syscalls (`kexec_load`, `reboot`, `ptrace` restrictions)
- **AppArmor / SELinux:** Mandatory Access Control (MAC) confining container file and network actions
- **Sysbox / gVisor / Kata Containers (Conceptual awareness):** Sandboxed runtimes for untrusted workloads (e.g., running AI-generated code safely)
- **Lab 15:** Inspect Docker's default seccomp profile, test a blocked syscall inside a container, and configure `userns-remap` or Rootless Docker on Linux.

### Day 25 (06-01-2027): Image Vulnerability Scanning & Supply Chain Security
- **CVE Scanning with `trivy` and `docker scout`:**
  - Scanning OS packages (`apt`/`apk`) AND language dependencies (`pip`, `npm`, `go.mod`)
  - Filtering by severity (`--severity HIGH,CRITICAL`) and ignoring unfixed noise (`--ignore-unfixed`)
- **SBOM (Software Bill of Materials):** Generating CycloneDX / SPDX JSON manifests (`trivy image --format spdx-json`)
- Image signing & provenance verification concepts (**Cosign / Sigstore** and Docker Content Trust)
- Handling base image CVEs: upgrading base tags, switching to distroless, and eliminating unused binaries (`curl`, `wget`, `apk`)
- **Lab 16:** Scan an older base image with Trivy, catalog 50+ CVEs, migrate the app to a patched Distroless/Alpine multi-stage build, and bring CRITICAL/HIGH CVEs to zero.

### Day 26 (07-01-2027): Secrets Management & Runtime Hardening in Production
- Why `ENV` and `ARG` are insecure for secrets (`docker inspect`, `docker history`, process `/proc/<pid>/environ` leakage)
- Safe secret patterns:
  - Build-time secrets: BuildKit `--mount=type=secret`
  - Runtime secrets: tmpfs-backed mounted files (`/run/secrets/db_password`) or cloud KMS/Vault injection
- Preventing resource DoS (Fork bombs & Memory exhaustion): `--pids-limit=100`, `--memory`, `--cpus`, `--ulimit nofile=...`
- **Lab 17:** Safely trigger a simulated fork-bomb (`:(){ :|:& };:`) inside a container protected by `--pids-limit 50` and `--memory 128m` to verify the host remains completely unaffected.

### Day 27 (08-01-2027): Containerized Observability & Daemon Tuning
- Production `/etc/docker/daemon.json` hardening checklist:
  - `icc: false` (disable inter-container communication on default bridge)
  - `live-restore: true` (keep containers running during daemon upgrades)
  - `no-new-privileges: true`, `log-driver`, `storage-driver: overlay2`, `userland-proxy: false`
- Running **Docker Bench for Security** (`docker/docker-bench-security`) against your local engine and interpreting CIS Docker Benchmark scores
- Integrating container metrics into **cAdvisor + Prometheus**
- **Lab 18:** Run Docker Bench for Security, review every `[WARN]`, apply `daemon.json` hardenings, and re-run to measure compliance improvement.

### Day 28 (09-01-2027): Week 16 Consolidation — Hardened Security Implementation
- **Project 3 (Core Deliverable — Enterprise Security Hardening):**
  - Harden the Week 15 5-service Compose stack end-to-end:
    - Every container runs non-root (`USER`), `--read-only` rootfs, `cap_drop: [ALL]`, `no-new-privileges: true`, and explicit `pids_limit` / `mem_limit`
    - Internal `backend-net` configured with `internal: true` (zero internet egress from DB/Redis/Worker)
    - All images linted via `hadolint` and verified `0 CRITICAL/HIGH` CVEs via `trivy`
- **Production Dockerfile #10:** `10_hardened_worker_daemon/Dockerfile` — Distroless/Alpine worker process with `tini`, non-root UID `10001`, zero shell, zero `hadolint` errors, and Trivy-clean report.

---

## 🚀 Capstone Revision, AI/GPU Containers & GitHub Portfolio (10-01-2027 to 11-01-2027)

### Day 29 (10-01-2027): AI Infrastructure Containers & Comprehensive Revision
- **AI & GPU Container Specialization (Cloud/AI Infra Extension):**
  - How the **NVIDIA Container Toolkit** exposes host GPU devices (`/dev/nvidia*`) and CUDA drivers into containers (`--gpus all`)
  - Anatomy of PyTorch / vLLM / Triton Inference Server base images (why ML images hit 8GB–15GB and how to shrink them via multi-stage builds + wheel caches + excluding `.cache` & static headers)
  - Shared memory pitfalls in PyTorch DataLoaders (`--shm-size=8gb` or `ipc: host` in Compose—why default 64MB `/dev/shm` crashes distributed training!)
  - Mounting model weights efficiently via read-only volumes vs baking into images
- **Concept Consolidation Drills:**
  - Trace `docker run` through CLI $\rightarrow$ `containerd` $\rightarrow$ `runc` $\rightarrow$ Namespaces/cgroups/OverlayFS
  - Debug broken Compose networking (`127.0.0.11`), UID permission mismatches, and PID 1 hang scenarios without notes
- **Bonus AI Dockerfile:** `11_ai_inference_fastapi_onnx/Dockerfile` — Lightweight ONNX/PyTorch CPU/GPU inference microservice optimized with BuildKit cache mounts, non-root user, and `--shm-size` Compose documentation.

### Day 30 (11-01-2027): CI/CD Image Pipelines, Automated Scanning & GitHub Release
- **Automated Container CI/CD Pipeline (`.github/workflows/docker-ci.yml`):**
  - Lint all 10+ Dockerfiles automatically with `hadolint`
  - Build images using GitHub Actions Buildx cache (`type=gha`)
  - Run `trivy` security gate (fail build on `CRITICAL` CVEs)
  - Generate and upload SBOM artifacts
- **Repository Polish (`production-docker-stacks`):**
  - Clean directory layout (`dockerfiles/`, `stacks/`, `security-audits/`, `scripts/`, `.github/workflows/`)
  - Write a comprehensive `README.md` documenting image size reductions, Compose architecture diagrams, CIS security controls, and Trivy scan badges
  - Tag release `v1.0.0` and push to GitHub

---

## 🎯 Month-End Mastery Checklist

You have successfully mastered Month 4 when you can answer **YES** to all of the following:

- [ ] Can you explain from scratch how Linux namespaces, cgroups v2, and OverlayFS work together to create a container?
- [ ] Can you explain the difference between `dockerd`, `containerd`, `containerd-shim`, and `runc`?
- [ ] Can you diagnose why a container hangs for 10 seconds during `docker stop` and fix the PID 1 signal problem?
- [ ] Can you take a 1GB single-stage Dockerfile and shrink it by 80–95% using multi-stage builds, `.dockerignore`, and distroless/`scratch`?
- [ ] Can you use BuildKit cache mounts and secret mounts without leaking tokens into `docker history`?
- [ ] Can you explain why user-defined bridge networks resolve container names via `127.0.0.11` while the default `bridge` does not?
- [ ] Can you design a Docker Compose stack with `internal: true` networks, named volumes, `tmpfs`, `secrets`, and readiness `healthcheck` dependencies?
- [ ] Do all 10 of your production Dockerfiles run as a non-root `USER`, use `--read-only` + `cap_drop: ALL` where applicable, pass `hadolint`, and pass `trivy` vulnerability gates?
- [ ] Is your `production-docker-stacks` portfolio live on GitHub with automated CI/CD linting, build caching, and security scanning?
