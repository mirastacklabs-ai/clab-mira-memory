# M7 teacher notes

<!-- session-rules:begin -->
**Tutor session rules (all labs of this course):**

- Coach: ask what the learner sees, what they expect, and what evidence would tell the two apart.
- Evidence before a fix: ask for the file and the number that shows the problem before any change.
- Two hints (`next_hint`, one at a time) before any solution step for a check.
- The learner makes every change and writes every `/root/results` file. You look and ask.
- Ask before `apply` or `demo_fix`.
- Never write `/proc/sys/vm` or `/sys/kernel/mm` (this includes `drop_caches`), and never tell the learner to.
  The VM is shared: other labs run on the same kernel. Reading those files is fine.
- Do not quote answer keys or `solution.md`, or name a fault the learner has not found.
- Do not guess numbers: sizes and rates differ on every start. Measure.
- `show` cannot read `/proc/<pid>/maps`, `smaps`, `smaps_rollup`, `oom_score*`, `environ`, `memory.high`,
  `memory.peak`, `memory.low`, `memory.swap.max`, `pmap`, `smem`, `dmesg`, logs or config files.
  Ask the learner to run the command and paste the output.
- Containers see the VM-wide `/proc/meminfo` (also `free`, `vmstat`, `/proc/pressure`). For the node or a
  service, read its cgroup: `/sys/fs/cgroup/.../memory.*`.
- `query_metrics` (PromQL, only with `lab start` telemetry): `mira_host_memory_bytes{field="MemAvailable"}`
  (fields from `/proc/meminfo`), `rate(mira_host_pressure_seconds_total{resource="memory",kind="full"}[1m])`,
  `mira_cgroup_memory_bytes` and `mira_cgroup_pressure_seconds_total` (per `container`; whole nodes, not their sub-cgroups).
<!-- session-rules:end -->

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

The arena (`A`) is 96 to 160 MiB, a multiple of 2: `A = 96 + 2 * (s % 33)`, where `s` is the start time of PID 1 (field 22 of
`/proc/1/stat`). `start.sh` writes it to the config; every check derives it again, so editing the config or a saved file
cannot change what is expected. Measurements: colima-mira, arm64, kernel 7.3.6, 8 CPUs, THP
`madvise`, defrag `madvise`, 2 MiB PMD. mTHP (`hugepages-*kB/enabled`): 16, 32, 64, 128, 256, 512 and 1024 kB are
`never`, 2048 kB is `inherit`. The CI runners (amd64 and arm64) show the same: 2048 kB `inherit`, the others `never`. An environment with mTHP enabled for a smaller size would lower the broken values (up to
16 times with 64 kB): measure there before trusting the threshold. CI values are under CI ranges.

### t1-diag

`thp_mode` must be the live bracketed mode and `arena_kb` must be `A` x 1024, and the running database must have a
mapping of that `Size`. Without the file `diag_ok=0`; with the right file 1, broken (5 runs) and fixed (5 runs)
alike. A config and file claiming a 2 MiB arena give 0.

### t2-faults

Minor faults of the database divided by queries, over at least 4 s. Threshold: at most 2000.

| State | `A` = 96 | `A` = 116 (5 runs) | `A` = 120 (4 runs) | `A` = 160 |
|---|---|---|---|---|
| broken (`hugepages=off`) | 24576 | 29696 | 30720 | 40960 |
| fixed (`hugepages=on`) | 48 | 58 | 60 | 80 |

The threshold is 25 times the worst fixed value and under a tenth of the best broken one, which leaves room for some
huge page faults falling back to 4 KiB pages. It prints `NA` when the database is not running in its limited cgroup,
when `arena_mb` was changed or the database has no arena of `A` x 1024 kB, or when the query count does not advance or
runs faster than 2 a second.

### t2-thp

An arena mapping of the original size must have `hg` in `VmFlags` and at least 25 % of it in `AnonHugePages`, with
`arena_mb` unchanged and queries still running. Broken (5 runs): `thp_ok=0`, no `hg`. Fixed (5 runs): `thp_ok=1`, `hg`,
`AnonHugePages` 118784 kB of a 116 MiB arena (100 %).

Rejected: a 2 MiB arena (config edited, database restarted) gives `faults_per_op=NA` and `thp_ok=0`, also after the
config is restored while the small database keeps running. Host mode `always` without `madvise` gives no `hg`, so it does not pass.

### CI ranges

CI (GitHub runners, kernel 7.0, 4 vCPU, MGLRU on), 8 broken / 8 fixed:

| Check | Arch | Broken | Fixed |
|---|---|---|---|
| `t2-faults` (per query) | amd64 | 29696 | 58 |
| `t2-faults` (per query) | arm64 | 26624 | 52 |

## Sim pitfalls

- The THP mode is shared by the whole VM. Setting it to `always` affects every lab, and `t2-thp` still fails (no `hg`).
- A changed config does nothing until `m7-ctl restart`.
- Under memory fragmentation a huge page fault can fall back to 4 KiB pages; faults per query then rise a little.
- `/proc/meminfo` shows the whole VM, not the node.
- TLB misses cannot be counted: there is no performance monitoring unit in the VM.

## If stuck

- Ask how many pages one query touches, and how many faults that makes.
- Ask which part of the program could ask the kernel for something different, and where it reads its settings.
