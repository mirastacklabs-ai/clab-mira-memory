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

You need `mira` v0.3.0 or later ([releases](https://github.com/mirastacklabs-ai/mira-lab-core/releases)) and Docker:
on macOS (Apple Silicon) Colima and the Docker CLI, on Linux Docker Engine.

```sh
mira course add memory
mira vm up                 # macOS only: creates the lab VM
mira lab start memory/m1
mira lab check
```

The course lists Linux Compute under `requires`: take it first if you can. It is advice, and the labs run without it.

After `mira vm up` you need no `--context`: on macOS `mira` uses the `colima-mira-lab` context it creates. To run the
labs elsewhere, pass your own context with `--context` or set `MIRA_DOCKER_CONTEXT`.

The [learner guide](docs/guide/README.md) has [getting started](docs/guide/getting-started.md), the
[concepts](docs/guide/concepts.md), the [tools](docs/guide/tools.md) and
[troubleshooting](docs/guide/troubleshooting.md).

## Labs

| Lab id | Alias | Level | What happens |
|---|---|---|---|
| `m1-virtual-memory` | `m1` | L1 | Nothing is broken: read a live process's address space |
| `m2-page-cache` | `m2` | L1 | An alert says memory is nearly full; the cache is why |
| `m3-oom-killer` | `m3` | L2 | A database keeps being OOM-killed |
| `m4-memory-leak` | `m4` | L2 | A service grows and never gives memory back |
| `m5-swap-thrashing` | `m5` | L3 | A database stalls because its working set does not fit |
| `m6-cgroup-limits` | `m6` | L3 | A batch service restarts over and over in its cgroup |
| `m7-hugepages` | `m7` | L3 | A small database takes a page fault for every 4 KiB |
| `m8-troubleshooting` | `m8` | L4 | Incident: three memory faults feed each other |

## Work in a lab

Each lab has one node. There is no `mira lab shell`: `mira lab status` names the container and its docker context,
and you open a shell with Docker (if that is not your current Docker context, add `--context <that context>` after
`docker`):

```sh
mira lab status
docker exec -it clab-mira-memory-m1-virtual-memory-node bash
```

`mira lab hint`, `solution`, `reset` and `stop` do what they say.

## Panel, dashboards and AI tutor

`mira lab panel` serves a local page on `http://127.0.0.1:13100` with tasks, checks, hints and the memory overview
dashboard. `mira lab start` also starts Grafana (port 13000) and VictoriaMetrics, with two dashboards:

- `memory-overview`: the whole VM's available memory, page cache, stalls and swap;
- `node-cgroup-memory`: each container's memory, stalls and CPU.

They need about 365 MiB of the VM's memory. `mira lab start --no-telemetry memory/m1` skips them; checks work the same.

The optional [AI tutor](docs/guide/ai-tutor.md) is `mira mcp`, an MCP server for your own AI client. With Claude Code:

```sh
claude mcp add mira -- mira mcp
```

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
