# Linux Memory

A lab course on Linux memory for [mira](https://github.com/mirastacklabs-ai/mira-lab-core): virtual memory, the page
cache, the OOM killer, leaks, thrashing, cgroup limits and huge pages, taught by fixing faults in running containers.

You learn to:

- read `/proc/<pid>/maps` and `smaps`, and tell virtual size from resident size;
- explain free versus available memory and what the page cache does;
- predict and control which process the OOM killer picks;
- diagnose leaks, thrashing and container OOM kills with cgroup v2 counters and PSI;
- see what transparent huge pages change for a program that faults a lot.

## Install

1. Install `mira` v0.3.0 or later from the
   [mira-lab-core releases](https://github.com/mirastacklabs-ai/mira-lab-core/releases).
2. On macOS, start the lab VM (a Colima profile named `mira`) as described in the mira-lab-core README, and select
   it with `export MIRA_DOCKER_CONTEXT=colima-mira`. On Linux, a Docker engine is enough.
3. Add the course and start the first lab:

```sh
mira course add memory
mira lab start memory/m1
mira lab check
```

The course lists the Linux Compute course as recommended first; it is not required to install or run these labs.

## Labs

| Lab id | Alias | Level | The fault |
|---|---|---|---|
| `m1-virtual-memory` | `m1` | L1 | None: observe the address space of a live process |
| `m2-page-cache` | `m2` | L1 | A large file read fills the cache and raises a false alert |
| `m3-oom-killer` | `m3` | L2 | Under pressure the wrong service is killed |
| `m4-memory-leak` | `m4` | L2 | A service leaks memory |
| `m5-swap-thrashing` | `m5` | L3 | A working set does not fit and the program thrashes |
| `m6-cgroup-limits` | `m6` | L3 | A limit that is too low causes an OOM-kill loop |
| `m7-hugepages` | `m7` | L3 | A database-like workload takes many page faults |
| `m8-troubleshooting` | `m8` | L4 | Incident: several memory faults at once |

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The VM subsystem, page cache, OOM killer, cgroup v2 `memory`, PSI | Memory sizes: each node is capped at 1 GiB |
| `/proc`, `free`, `vmstat`, `pmap`, `smem` | NUMA |
| Thrashing, as refaults of a file larger than the cgroup limit | Swap: explained, but labs run with none |
| Transparent huge pages, per process with `madvise` | TLB cost is explained, not measured: no hardware PMU in VMs |

Every lab node is a container. Containers share the lab VM's kernel, so the labs never change host-wide memory
settings, and `/proc/meminfo` inside a node describes the whole VM.

## License

Apache-2.0, see [LICENSE](LICENSE). Development notes are in `CONTRIBUTING.md` in the repository.
