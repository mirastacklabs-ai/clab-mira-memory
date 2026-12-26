# M4: Memory leak

Level: L2. One service on this node grows and never gives memory back. Find it, measure it, contain it.

```sh
mira lab start memory/m4
mira lab status
docker exec -it clab-mira-memory-m4-memory-leak-node bash
```

`mira lab status` shows the container name. After `mira vm up` you need no `--context`. If your current Docker context
is not the one `mira lab status` names, add `--context <that context>` after `docker`.

## Background

A process that is **big** is not a problem in itself: a cache or a data set can be large and stable. A **leak** is
memory that is allocated, never freed and never used again, so the process **grows over time**. One reading tells
you a size. Two readings tell you a rate.

| What you read | What it shows |
|---|---|
| `ps -o pid,rss,comm` | resident size (RSS), one row per process |
| `grep VmRSS /proc/<pid>/status` | RSS of one process |
| `cat /proc/<pid>/smaps_rollup` | exact totals: `Rss`, `Pss`, `Anonymous` |
| `pidstat -r -p <pid> 1` | RSS and page faults every second |

RSS counts a shared page in full for every process that maps it; PSS divides it between them. For a leak of private
heap memory the two grow together.

Not every growing heap is a leak. With **fragmentation** the program does free memory, but the free blocks are small
and scattered, so the allocator cannot return them to the kernel and RSS stays high. A warming cache grows and then
levels off. A leak keeps going.

A cgroup limits what a group of processes can use:

- `memory.high`: above it the kernel reclaims from the group and **throttles** its processes. Nothing is killed. The
  `high` line in `memory.events` counts it. Anonymous memory cannot be reclaimed without swap, so here `high` only
  delays: each penalty sleep lasts up to 2 seconds, and a leak keeps growing, slower and slower.
- `memory.max`: the hard limit. When reclaim is not enough the kernel **OOM-kills** inside the group only
  (`oom_kill` in `memory.events`).

`memory.events` counts the whole subtree: the file in `app` also shows what happened in `app/api`.
`memory.events.local` counts only what happened to that group itself.

A limit is **containment, not a fix**. It protects the rest of the node while someone finds the missing `free`
with a tool such as valgrind or heaptrack (not part of this lab).

The services here: `m4-api` (kept running by the script `m4-run`) in the cgroup `app/api`, and `m4-worker` in
`app/worker`. Both sit under `app`, under `/sys/fs/cgroup`.

## Task 1: Find the leak

Find the process that keeps growing and measure how fast. Save `/root/results/m4-leak.txt`:

```text
pid=<pid of the leaking process>
rate_mb_min=<growth in MiB per minute>
```

Measure before you contain it, or just after a restart: a throttled process grows more slowly.
The rate may be up to 20 % below or 25 % above the measured one. If the process is restarted, its pid changes:
save the file again.

## Task 2: Contain it

Limit the leaking service so that it can never take the node down: between 64 and 256 MiB on its own cgroup
(`app/api`; keep the process there). Do not stop
the service (a restart by `m4-run` after a kill inside the limit is fine) and do not touch the worker. The check
wants the service still answering: its counter in `/run/m4/api.stats` must advance.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

Run `mira lab stop` when you are done: every OOM kill writes a report to the kernel log, which the whole machine
shares.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| RSS growth, the kernel's counters and `smaps_rollup` | The leak runs at MiB per minute, chosen at start; real ones often take days |
| cgroup v2 throttling and OOM kills | No allocator profiling: finding the bug in the code is out of scope |
| A supervisor restarting the killed service | The service only counts requests |
