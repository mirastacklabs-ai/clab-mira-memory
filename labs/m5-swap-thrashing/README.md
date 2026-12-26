# M5: Swap and thrashing

Level: L3. A database that used to be fast now waits. Nothing crashes and nothing is killed.

```sh
mira lab start memory/m5                         # a minute or two: the data file is written and the cache warmed
mira lab status                                  # shows the node's container name
docker exec -it clab-mira-memory-m5-swap-thrashing-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Background

The **working set** of a program is the memory it keeps coming back to. File data it reads through `mmap` or `read`
stays in the **page cache**, and the pages are charged to the cgroup of the process that first brought them in. When a
cgroup reaches `memory.max`, the kernel **reclaims**: it takes pages away to make room. If the working set is larger
than what is left, the pages it takes are needed again at once. They are read from disk, another page is evicted to
hold them, and so on. That is **thrashing**: the machine is busy moving pages instead of doing work.

Three places show it, all under `/sys/fs/cgroup/<group>/`:

- `memory.stat`, `workingset_refault_file` and `workingset_refault_anon`: pages read back after being evicted. The
  kernel remembers recently evicted pages, and the **refault distance** (how much was reclaimed between the eviction
  and the return) tells it whether more memory would have kept the page.
  `workingset_restore_file` counts the refaults of pages the kernel still remembered as part of the working set; the
  wait for those is what shows up as memory pressure.
- `memory.pressure` (**PSI**, pressure stall information). `some` is the time during which at least one task waited for
  memory; `full` is the time during which all non-idle tasks waited. `avg10`, `avg60` and `avg300` are decaying
  percentages: quick to read, slow to follow. `total` counts stall microseconds since the group was created: the
  difference of two readings is exact for that interval.
- `memory.events`, `max`: how often the group hit its limit.

**Swap** is disk space where the kernel can put *anonymous* pages (heap, stacks, private memory with no file behind
it). With swap, an idle process's memory can be written out and its frames used for a busy process's file cache.
**Without swap, anonymous memory is pinned**: only file pages can be reclaimed, so memory that nobody touches can
squeeze a busy file working set. With swap, `vm.swappiness` sets how strongly reclaim prefers anonymous pages or file
pages; swap can also hurt, when the busy pages are the ones swapped out. **zswap** keeps swapped pages compressed in
RAM. This lab has no swap and no zswap.

A memory charge stays with the cgroup that faulted the page in. Moving a process to another cgroup (writing its pid to
`cgroup.procs`) moves what it allocates from then on, **not** what it already holds. `memory.current` of the old group
does not drop until those pages are freed.

## Task 1: Find the squeeze

The database is `m5-db`. It reads random pages of `/var/lib/m5/data.db` at a fixed rate and reports to
`/run/m5/stats` once a second. Find the cgroup that stalls, and the process that holds memory there which the kernel
cannot evict. Save `/root/results/m5-diag.txt`:

```text
cgroup=<the cgroup path, as in /proc/<pid>/cgroup>
hog=<command name of that process>
hog_pid=<its pid>
```

## Task 2: Stop the thrashing

Make the database stop reading evicted pages back, so its memory stalls all but disappear, and keep its throughput.
The signals are `workingset_refault_file` and stall time: the database
may still report its full `ops_s` while it thrashes, because a read served from a fast disk or its host's cache takes
only a fraction of a millisecond. The database and its neighbour must both
keep running and doing their work, the data file stays whole, and every cgroup keeps a real memory limit (768M at most
for the database's). Don't stop or restart the database.

Judge your change by the growth of `total=` and of `workingset_refault_file`, not by `avg10`. The cache has to fill again after a fix, one random read
at a time, so give it a minute or two before you judge.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel's reclaim, refaults and PSI, on a real disk | No swap device: anonymous memory is never swapped |
| cgroup v2 limits and charging | Sizes are scaled down and the file size is randomised at start |
| Page cache filled through `mmap` | A "database" that only reads, at a paced rate |
