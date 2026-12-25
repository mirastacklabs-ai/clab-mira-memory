# M7 teacher notes

## Learning goals

- Say what a page, a page table and the TLB are, and why a 2 MiB page replaces 512 faults and 512 TLB entries.
- Read the THP mode, and say who gets huge pages under `always`, `madvise` and `never`.
- Ask for huge pages with `madvise(MADV_HUGEPAGE)`, and confirm it in `smaps` (`VmFlags hg`, `AnonHugePages`).
- Measure the effect with page-fault counters.

## Concepts by task

- t1: THP modes, `/proc/<pid>/smaps`, anonymous mappings.
- t2: demand paging, minor faults, `madvise`, per-process versus host-wide settings.

The tutor's `show` cannot read `smaps`: ask the learner to run the `grep` and paste the block. `memory.stat` of the
database's cgroup (`/sys/fs/cgroup/db/memory.stat`) has `thp_fault_alloc`, the count of huge pages given at fault time.

## Checks

The arena (`A`) is 96 to 160 MiB, chosen at deploy. Measurements: colima-mira, arm64, kernel 7.3.6, 8 CPUs, THP
`madvise`, defrag `madvise`, 2 MiB PMD. mTHP (`hugepages-*kB/enabled`): 16, 32, 64, 128, 256, 512 and 1024 kB are
`never`, 2048 kB is `inherit`. An environment with mTHP enabled for a smaller size would lower the broken values (up to
16 times with 64 kB): measure there before trusting the threshold. amd64 and the CI runners: measured by CI.

### t1-diag

`thp_mode` must be the live bracketed mode and `arena_kb` the arena size in kB (`A` x 1024, or `arena_mb` x 1024 from
the config), and the running database must have a mapping of that `Size`. Before the solution `diag_ok=0`, after it 1.

### t2-faults

Minor faults of the database divided by queries, over at least 4 s. Threshold: at most 2000.

| State | `A` = 96 | `A` = 120 (4 runs) | `A` = 160 |
|---|---|---|---|
| broken (`hugepages=off`) | 24576 | 30720 | 40960 |
| fixed (`hugepages=on`) | 48 | 60 | 80 |

The threshold is 25 times the worst fixed value and under a tenth of the best broken one, which leaves room for some
huge page faults falling back to 4 KiB pages. It prints `NA` when the database is not running in its limited cgroup,
when `arena_mb` was changed, or when the query count does not advance or runs faster than 5 a second.

### t2-thp

An arena mapping of the original size must have `hg` in `VmFlags` and at least 25 % of it in `AnonHugePages`, with
`arena_mb` unchanged and queries still running. Broken (6 runs): no `hg`, `AnonHugePages` 0 %. Fixed (6 runs): `hg`,
`AnonHugePages` 100 %. Host mode `always` without `madvise` gives no `hg`, so it does not pass.

## Sim pitfalls

- The THP mode is shared by the whole VM. Setting it to `always` affects every lab, and `t2-thp` still fails (no `hg`).
- A changed config does nothing until `m7-ctl restart`.
- Under memory fragmentation a huge page fault can fall back to 4 KiB pages; faults per query then rise a little.
- `/proc/meminfo` shows the whole VM, not the node.
- TLB misses cannot be counted: there is no performance monitoring unit in the VM.

## If stuck

- Ask how many pages one query touches, and how many faults that makes.
- Ask which part of the program could ask the kernel for something different, and where it reads its settings.
