# M7: Huge pages and the TLB

Level: L3. A small in-memory "database" runs on the node. It takes far more page faults than it needs to.

```sh
mira lab start memory/m7
mira lab status                                  # shows the node's container name
docker exec -it clab-mira-memory-m7-hugepages-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Background

The kernel maps memory in **pages** of 4 KiB (x86_64, and arm64 as used here). Each process has **page tables**, a tree
with 4 levels here, that translate a virtual page to a physical one. Walking the tree costs several memory reads, so the
CPU caches recent translations in the **TLB** (translation lookaside buffer). Its **reach** is the number of entries
times the page size: 1500 entries of 4 KiB cover about 6 MiB; the same entries of 2 MiB cover about 3 GiB.

A **huge page** (2 MiB) is mapped one level higher in the tree. One page fault and one TLB entry then cover what took 512
of each.

**Transparent Huge Pages (THP)** let ordinary anonymous memory use huge pages. The host-wide mode is in
`/sys/kernel/mm/transparent_hugepage/enabled`:

| Mode | Who gets huge pages |
|---|---|
| `always` | every suitably aligned anonymous region |
| `madvise` | only regions that asked with `madvise(addr, len, MADV_HUGEPAGE)` |
| `never` | nobody |

`.../transparent_hugepage/defrag` says how hard a page fault may work to find a free 2 MiB block (compacting memory, or
stalling) before it falls back to 4 KiB pages. **khugepaged** is a kernel thread that later merges 4 KiB pages into huge
ones. Newer kernels also have in-between sizes (mTHP) under `hugepages-*kB/`.

**hugetlbfs** is the other way: an administrator reserves a pool of huge pages (`vm.nr_hugepages`), which programs map
explicitly. The pages are guaranteed, but never swapped and not usable for anything else. It is host-wide, so this lab
does not use it.

Some databases advise turning THP off: allocating or compacting huge pages can stall a request, and a huge page
used a little (or freed in small pieces) wastes memory or has to be split. `madvise` mode lets each program choose.

Count a command's faults with `perf stat -e page-faults <cmd>`. For a running process, field 10 (`minflt`) of
`/proc/<pid>/stat`, or `ps -o min_flt <pid>`, counts its minor faults.

## The database

`m7-db` runs at most 2 queries a second. One query maps a fresh arena, writes one byte in every 4 KiB of it, reads
random places, and unmaps it. It reads `/etc/m7/db.conf` when it starts and writes its query count to `/run/m7/stats`.
Control it with `m7-ctl start|stop|restart|status`. Its source is in `/root/m7-hugepages-src`.

The host settings are shared by every lab on the machine: do not change anything under `/sys` or `/proc/sys`.

## Task 1: Measure the faults

Find the host's THP mode and the database's arena in its memory map. Save `/root/results/m7-diag.txt`:

```text
thp_mode=<the mode in brackets>
arena_kb=<Size of the arena mapping in smaps, in kB>
```

## Task 2: Use huge pages

Make the database use huge pages for its arena, without changing the arena size and without touching host-wide
settings, so that it takes at most 2000 page faults per query.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| Transparent Huge Pages, `madvise`, page faults and smaps counters | The "database" is a loop that maps, touches and reads an arena |
| The host's THP mode | TLB misses are not measured: there is no performance monitoring unit in the VM |
| The cgroup limit on the database | hugetlbfs and `nr_hugepages` are explained, not used |
