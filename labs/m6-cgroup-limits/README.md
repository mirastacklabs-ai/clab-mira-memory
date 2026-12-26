# M6: cgroup v2 memory limits

Level: L3. A batch service on this node keeps restarting. You find out why, measure what it needs, and set limits
that fit.

```sh
mira lab start memory/m6
mira lab status                                  # shows the node's container name
docker exec -it clab-mira-memory-m6-cgroup-limits-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Background

**cgroup v2** is one tree of directories under `/sys/fs/cgroup`. Each directory is a group of processes, with files
to limit and observe it. A controller (here `memory`) is enabled for the children of a group through its
`cgroup.subtree_control`. A process is in the group whose `cgroup.procs` lists it; `/proc/<pid>/cgroup` names it.

The service runs in `/sys/fs/cgroup/app`. It is a supervisor, `m6-run`, which starts `m6-worker` again whenever it
exits (after a short pause, longer after some exits). The worker does one job after another: it takes memory, holds it briefly, gives it back, and counts the job in
`/run/m6/jobs` (`jobs=<n> ts=<unix>`). Every job needs the same amount of memory.

| File | Meaning |
|---|---|
| `memory.current` | bytes charged to the group now (process memory, page cache, some kernel memory) |
| `memory.peak` | highest `memory.current` since the group was created; a write resets only the writer's file descriptor (6.12+), so `cat` still shows the lifetime value |
| `memory.max` | hard limit: the kernel reclaims, and if that is not enough it OOM-kills a process **in this group** |
| `memory.high` | soft limit: above it the processes are slowed down (throttled) and made to reclaim; nothing is killed |
| `memory.low`, `memory.min` | protection: memory below these is reclaimed last (`low`) or not at all (`min`) |
| `memory.events` | counters: `low`, `high`, `max` (times a boundary was hit), `oom` (limit reached and allocation about to fail), `oom_kill` (processes killed) |
| `memory.events.local` | the same, without the child groups |
| `memory.stat` | what the memory is: `anon`, `file`, `kernel`, and more |

Before kernel 6.12, such as on 6.8 (the stock Colima kernel), `memory.peak` cannot be reset at all. This lab needs no
reset: the earlier peak is capped by the limit, so once you raise `memory.max`, the first job that finishes sets a
higher peak, which `cat` shows. For a fresh peak, start over with `mira lab reset`.

`memory.max` protects the rest of the machine from the group. `memory.high` gives the group an early brake: a process
above it gets slower, which you can see and act on, before the hard limit kills it. Under heavy throttling a job can
take so long that it looks hung, so `memory.high` below what the job needs is not a fix.

With `memory.oom.group` set to `1`, an OOM kill takes the whole group instead of one process.

The same files are behind the tools you may know:

| Kubernetes / systemd | cgroup v2 file |
|---|---|
| container `resources.limits.memory` | `memory.max` |
| container `resources.requests.memory` | used for scheduling; `memory.min` only with the MemoryQoS feature |
| systemd `MemoryMax=`, `MemoryHigh=` | `memory.max`, `memory.high` |
| systemd `MemoryLow=`, `MemoryMin=` | `memory.low`, `memory.min` |

A Kubernetes pod that shows `OOMKilled` and restarts over and over is this same loop.

## Task 1: Measure the need

Find out why the service restarts, then how much memory one job really needs. Save `/root/results/m6-diag.txt`:

```text
oom_kills=<number of OOM kills you saw>
peak_mb=<peak of one job, in MiB>
```

## Task 2: Fit the limit

Set `memory.max` of `app` with headroom over the peak, and `memory.high` between the peak and `memory.max`, so that
jobs complete with no OOM kill for a full minute. In production you would watch for longer (say 5 minutes); here the
window is 60 seconds, so wait at least 70 seconds after your last change before you run `mira lab check`. Keep
`memory.max` at or below 512 MiB: a limit that limits nothing is not an answer.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| cgroup v2 limits, throttling counters and OOM kills, inside the node's own cgroup | The job is a small program; its size is randomised at start |
| A supervisor restarting an OOM-killed worker | The production watch window of minutes is 60 seconds here |
| `memory.current`, `memory.peak`, `memory.events` of the group | Swap is off for the group; `free` and `/proc/meminfo` show the whole VM |
