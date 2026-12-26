# M1: Virtual memory and maps

Level: L1. Nothing is broken here: you read the address space of a running program.

```sh
mira lab start memory/m1
mira lab status                                  # shows the node's container name
docker exec -it clab-mira-memory-m1-virtual-memory-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Background

Every process sees its own **virtual address space**. The kernel cuts it into **pages** (4 KiB here) and keeps page
tables that say which virtual page is backed by which physical page, if any. A process's space is a list of
**mappings**, each a range of addresses with the same permissions and the same backing.

`/proc/<pid>/maps` prints one line per mapping:

```text
start-end          perms offset   dev   inode  name
aaaac3e10000-...   r-xp  00000000 00:2a  1234  /usr/local/bin/some-program
```

- **perms**: `r` read, `w` write, `x` execute, then `p` (private: writes stay in this process) or `s` (shared:
  writes are seen by every process that maps it).
- **name**: the backing file, or `[heap]`, `[stack]`, or nothing. A mapping with a file is **file-backed**. One
  without is **anonymous**: plain memory, such as a large allocation.

Creating a mapping costs almost nothing. A physical page is attached only when the process first touches it: this is
**demand paging**. So there are two sizes:

- **VSZ** (virtual size): every mapped byte. A promise.
- **RSS** (resident set size): the bytes in physical memory now. What was touched.

`/proc/<pid>/smaps` repeats each maps line with counters below it (`Size`, `Rss`, `Pss`, `Private_*`, `Shared_*`,
`Anonymous`); `/proc/<pid>/smaps_rollup` adds them up. A page shared by several processes counts fully in each one's
RSS. **PSS** (proportional set size) splits it between them, so PSS values can be added up. **USS** (unique set size)
counts only private pages; `smem` shows USS, PSS and RSS side by side. `pmap -x <pid>` is a shorter table, and
`ps -o pid,vsz,rss,comm` shows the two totals.

The kernel lets processes reserve more virtual memory than it could back at once (**overcommit**). Lab M3 shows what
happens when the promises are called in.

## Task 1: Map the regions

A program named `m1-mapper` is running. Find its PID and read its map. Save `/root/results/m1-maps.txt` with three
lines, addresses exactly as `maps` prints them:

```text
heap=<start>-<end>
table=<start>-<end>
big=<start>-<end>
```

- `heap`: the heap.
- `table`: the mapping of the file `table.dat`.
- `big`: the largest private anonymous mapping.

## Task 2: Resident versus virtual

The same program shares a 16 MiB region (`rw-s`) with its child, `m1-peer`. From `smaps` of `m1-mapper`, save
`/root/results/m1-rss.txt`:

```text
big_size_kb=<Size of the big region>
big_rss_kb=<Rss of the big region>
shared_rss_kb=<Rss of the shared region>
shared_pss_kb=<Pss of the shared region>
```

Ask yourself why `big_rss_kb` is smaller than `big_size_kb`, and why `shared_pss_kb` is about half of
`shared_rss_kb`.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel, its page tables, `/proc/<pid>/maps` and `smaps` | Region sizes are scaled down and randomised at start |
| Demand paging and shared pages | `/proc/meminfo` and `free` in a container show the whole VM, not the node (see M2) |
