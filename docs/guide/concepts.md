# Concepts

## Pages and page tables

Memory is managed in **pages** (4 KiB in the lab VM). Each process has **page tables** that map its virtual pages to
physical ones. A page is usually attached only when first touched (**demand paging**); that event is a **page fault**.
A minor fault needs no disk read, a major fault does.

## VSZ, RSS, PSS and USS

**VSZ** is every mapped byte, used or not. **RSS** is what is in physical memory now, counting shared pages in full
for each process. **PSS** divides each shared page among its users, so it can be added up. **USS** counts only private
pages: roughly what ending the process would free.

## Anonymous and file-backed memory

**File-backed** pages come from a file and can be re-read from it. **Anonymous** pages (heap, stacks, large
allocations) have no file: the kernel can only move them to swap.

## Page cache

The kernel keeps file data it has read or written in RAM, so the next access avoids the disk. Unused RAM is wasted
RAM, so the cache grows. Clean cache pages can be dropped when memory is needed; **dirty** ones must be written back
first.

## MemFree and MemAvailable

**MemFree** is memory nobody uses. **MemAvailable** is the kernel's estimate of what new work can get without
swapping, including the cache it can reclaim. Low MemFree is normal. Both describe the whole machine (here, the whole
VM), not one container.

## Reclaim and the LRU lists

**Reclaim** is the kernel taking pages back. It keeps **active** and **inactive** lists, for anonymous and file pages,
that approximate least recently used order, and takes from the inactive end first.

## Refaults and thrashing

A **refault** is a fault on a page that was recently evicted. Many refaults mean the working set (what the program
keeps using) does not fit. The machine then spends its time reading back what it just dropped: **thrashing**.

## PSI

**Pressure Stall Information** measures time lost waiting for a resource. In `memory.pressure`, `some` means at least
one task was stalled on memory, `full` means all non-idle tasks were. `avg10`, `avg60` and `avg300` are percentages
over those seconds; `total` is a running count in microseconds.

## Overcommit

The kernel may promise more virtual memory than it can back, because programs rarely touch all they ask for.
`vm.overcommit_memory` sets the policy: 0 heuristic, 1 always allow, 2 strict accounting. A successful `malloc` is
therefore not a guarantee.

## OOM killer and OOM score

When memory cannot be reclaimed, the **OOM killer** ends a process. It can act for the whole machine or for one cgroup
that hit `memory.max`. `/proc/<pid>/oom_score` ranks candidates, mainly by memory used; `oom_score_adj` (-1000 to 1000)
shifts the rank, and -1000 exempts the process.

## cgroup v2 memory files

A **cgroup** groups processes and accounts for their memory. In its directory under `/sys/fs/cgroup`:

| File | Meaning |
|---|---|
| `memory.current`, `memory.peak` | usage now, and the highest seen |
| `memory.max` | hard limit: OOM kill in the group if reclaim cannot keep usage below it |
| `memory.high` | soft limit: the group is throttled and reclaimed, not killed |
| `memory.min`, `memory.low` | protection from reclaim (strong, best effort) |
| `memory.events` | counts: `low`, `high`, `max`, `oom`, `oom_kill` |
| `memory.stat` | breakdown: `anon`, `file`, `active_file`, `inactive_file`, refault counters and more |
| `memory.swap.max` | swap limit |
| `memory.oom.group` | 1: kill the whole group together |

Memory is charged to the cgroup that first used the page. Moving a process does not move its charges.

## Swap and swappiness

**Swap** is disk space for anonymous pages, so the kernel can evict idle ones. **`vm.swappiness`** sets how readily it
prefers swapping anonymous pages over dropping file pages. **These labs have no swap**: every lab cgroup sets
`memory.swap.max` to 0, so anonymous memory stays where it is.

## Huge pages: THP and hugetlbfs

A huge page (2 MiB here) covers 512 ordinary pages with one fault. **Transparent Huge Pages** are given by the kernel
automatically; the mode is `always`, `madvise` (only for regions a program asks for) or `never`. **hugetlbfs** pages
are reserved in advance by an administrator and are never swapped. These labs use THP only.

## TLB

The **Translation Lookaside Buffer** is the CPU's cache of page-table entries. Its reach is entries times page size,
so bigger pages cover more memory. The lab VM has no hardware performance counters, so TLB misses are explained but
not measured; page faults are.
