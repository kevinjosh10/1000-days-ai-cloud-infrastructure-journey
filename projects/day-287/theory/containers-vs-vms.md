# Containers vs. Virtual Machines

- **Virtual Machines:** Hypervisor (Type 1 bare-metal e.g. ESXi/Hyper-V/Xen; Type 2 hosted e.g. VirtualBox) virtualizes hardware and boots a full **guest OS + kernel** per VM. Higher memory/CPU overhead and slower startup.
- **Containers:** Isolated Linux process environments sharing the **host OS Linux kernel**. Isolation is enforced via **namespaces** (*what a process can see*) and **cgroups** (*how much a process can use*).

```text
  Docker CLI -> Docker Daemon -> containerd -> runc (OCI) -> Linux Kernel
```
