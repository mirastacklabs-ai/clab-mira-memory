# M2: Free vs available

Level: L1. A monitoring alert says the service is nearly out of memory. Is it?

```sh
mira lab start memory/m2
mira lab status
docker exec -it clab-mira-memory-m2-page-cache-node bash
```

`mira lab status` shows the container name.
After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Background

### What `/proc/meminfo` says

| Line | Meaning |
|---|---|
| `MemTotal` | RAM the kernel manages |
| `MemFree` | RAM that holds nothing at all |
| `MemAvailable` | the kernel's estimate of what a new program could get without swapping |
| `Buffers` | cache of block device data |
| `Cached` | **page cache**: file contents kept in RAM |

`free -m` prints the same numbers: `total`, `used`, `free`, `shared` (tmpfs and shared memory), `buff/cache` and
`available`.

### Page cache

Reading a file copies it into RAM, and the copy stays. The next read needs no disk. A write lands in the page cache
first (a **dirty** page) and reaches the disk later: **writeback**.

Linux fills otherwise free RAM with this cache on purpose, so a small `MemFree` is normal on a healthy machine. When a
program needs memory, the kernel takes clean cache pages back: **reclaim**. It keeps two lists of file pages,
**inactive** (seen once, taken first) and **active** (used again). So "am I out of memory?" is a question about
`available`, not `free`.

### Containers and cgroups

`/proc/meminfo` and `free` are not namespaced: inside a container they show the **whole VM**. A container's own memory
is accounted by its **cgroup**, a directory under `/sys/fs/cgroup`:

| File | Meaning |
|---|---|
| `memory.max` | the limit |
| `memory.current` | everything charged now, **including** page cache |
| `memory.stat` | the same split by kind, in bytes: `anon` (heap, stack), `file` (page cache), `active_file`, `inactive_file`, ... |

A file page is charged to the cgroup that first brought it into the cache. Kubernetes reports a **working set** of
`memory.current - inactive_file`. That leaves **active** cache in the number, although the kernel can reclaim it too: its blind spot. How much of the
cache counts as active depends on the kernel and on how the files were used; compare `active_file` and
`inactive_file` here. On a kernel with the multi-generational LRU (`cat /sys/kernel/mm/lru_gen/enabled` is not
`0x0000`), pages that were only read with `read()` tend to stay on the inactive list; on the classic two-list LRU a
second read moves them to the active list. So an alert built on `inactive_file` alone can pass `t2-alert` on one
machine and fail on another.

`file` also counts tmpfs and shared memory, which cannot be dropped without swap. This lab's service has none.

In this lab the service runs in `/sys/fs/cgroup/app`: `memory.max` 512 MiB, no swap. It holds `m2-api` (the service)
and `m2-backup` (it re-reads a large archive now and then). A monitor runs `/usr/local/bin/m2-memalert` every 5 s;
read its lines with `tail /run/m2/alert.log`.

## Task 1: Read the real numbers

The monitor reports `ALERT`. Compare `free -m` with the files of `/sys/fs/cgroup/app` and explain the gap. Then save
`/root/results/m2-diag.txt`, sizes in MiB (1 MiB = 1048576 bytes):

```text
cache_mb=<page cache charged to app>
anon_mb=<anonymous memory of app>
```

## Task 2: Fix the alert

Change `/usr/local/bin/m2-memalert` so that it pages on memory that cannot be reclaimed, not on cache: quiet while the
cache is full, firing when anonymous memory takes most of the limit.

- It still prints one line, `ALERT used_pct=<n>` or `OK used_pct=<n>`.
- Keep `/etc/m2/alert.conf` and the limits of the cgroup as they are.

One check, `t2-alert`, puts the cgroup into both states, in random order, and runs your alert in each. It passes
only when the alert says `OK` with the cache and `ALERT` with anonymous memory. It usually takes 10 to 11 seconds and
at most about 20; the lab stops it at 30.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel's page cache, writeback and reclaim | The "monitoring system" is a shell script |
| cgroup v2 limits and `memory.stat` accounting | Sizes are scaled to a 512 MiB cgroup and randomised at start |
| `free` and `/proc/meminfo` as a container sees them | There is no swap in this lab |
