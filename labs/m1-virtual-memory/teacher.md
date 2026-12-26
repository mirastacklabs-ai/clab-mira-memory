# M1 teacher notes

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

- Read `/proc/<pid>/maps`: range, permissions, backing file, `[heap]`, `[stack]`.
- Say why virtual size and resident size differ (demand paging).
- Tell file-backed from anonymous memory, and private from shared.
- Say what PSS adds to RSS.

## Concepts by task

- t1: address space, mappings, permissions, heap, file-backed `mmap`, anonymous `mmap`.
- t2: `Size`, `Rss`, `Pss`, demand paging, shared memory after `fork`.

## Checks

### t1-maps

Compares `heap`, `table` and `big` with the live map of `m1-mapper`. Addresses are randomised by ASLR, so another
run's answers fail. Measured on arm64 over 5 starts: `maps_ok=0` before, `maps_ok=1` after.

### t2-rss

Needs `big_size_kb` equal to the live `Size`, `big_rss_kb` and `shared_rss_kb` within 2 % of live `Rss`,
`shared_pss_kb` within 10 % of live `Pss`, `big_rss_kb` below `big_size_kb`, and `m1-peer` still running. Measured on
arm64 over 5 starts: `rss_ok=0` before, `rss_ok=1` after.

## Sim pitfalls

- `free` and `/proc/meminfo` show the whole VM, not the 1 GiB node.
- PIDs and addresses change on every start, so saved files become stale.
- Killing `m1-peer` makes the shared region private (`Pss` equals `Rss`); run `mira lab reset`.
- The kernel may split or join anonymous mappings. The program fences its big region with inaccessible pages, so it
  stays one line.

## If stuck

- Ask which lines of `maps` have a name, and what the names say.
- For the big region, ask how to get a size from `start-end` (hexadecimal subtraction, or `pmap`).
- For t2, ask what the program would need to do for `Rss` to reach `Size`.
