# M2 teacher notes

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

- Say why low `MemFree` alone is not a problem, and what `MemAvailable` estimates.
- Tell page cache from anonymous memory in a cgroup's `memory.stat`.
- Say why `memory.current` overstates what a service needs, and what the working-set formula leaves in.
- Write an alert on memory that cannot be reclaimed.

## Concepts by task

- t1: `MemTotal`, `MemFree`, `MemAvailable`, `free -m` columns, page cache, cgroup accounting, `memory.current`,
  `memory.stat` `anon` and `file`; `/proc/meminfo` in a container shows the VM.
- t2: reclaim, active and inactive file lists, working set, why a limit can be full without any risk of OOM.

The tutor can `show` `free -m` and `cat /sys/fs/cgroup/app/memory.current`, `memory.max`, `memory.events`. Ask the
learner to run and paste `memory.stat` if the tutor cannot read it.

## Checks

### t1-diag

`cache_mb` within 2 % of live `file` and `anon_mb` within 3 MiB of live `anon` of `app`, both in MiB, with `m2-api`
running in `app`; it prints `NA` when the file, a key or `memory.stat` is missing. The check re-reads the archive
first if part of it has left the cache. Measured on arm64:
`diag_ok=NA` before the file is saved (5 of 5 runs), `diag_ok=1` after the solution (5 of 5).

### t2-alert

Runs two states in an order taken from `/dev/urandom`, and runs the alert 3 times in each (0.5 s limit per run). A
state counts only when all 3 answers agree, so a random or alternating alert gets `NA`. It prints `alert_ok=1` only
when the quiet state gave `OK` and the fill state gave `ALERT`. Both states do the same things: read a temporary
sparse file until `app` is full of page cache (no disk I/O), then start a probe, compiled from the lab's read-only
source, under a random name with `oom_score_adj` 1000. The probe gets its size on stdin: about 4 MiB in the quiet
state, enough to bring anonymous memory to 88 % of the limit in the fill state. The check gives `NA` when a state is
not reached (in the fill state: anonymous memory below 85 % of `memory.max`). It needs `m2-api` running in `app`, the
cgroup limits unchanged and `/etc/m2/alert.conf` unchanged (`threshold_pct=40`). Afterwards it re-reads the archive, within what is left of the check's 20 s.

The check usually takes 10 to 11 seconds and at most about 20; the lab stops it at 30.

Known shortcut: an alert keyed on the probe's age or CPU time only games the check. Ask what the alert measures.

Measured on arm64 (colima-mira), each run 10 to 11 s:

| Alert | cache full (quiet state) | anonymous memory high (fill state) | `alert_ok` |
|---|---|---|---|
| broken (`current`), 5 runs | 99 | 99 | 0 in 5 of 5 |
| fixed (`current - file`), 5 runs | 10 | 88 | 1 in 5 of 5 |

The threshold of 40 is more than 1.5 times the quiet value of the fixed alert, less than half the broken value, and
less than the fill value divided by 1.5 (58). `echo OK`, `echo ALERT`, and alerts that look for the check's name, the
probe, the temporary files or the number of processes all get `alert_ok=0`.

## Sim pitfalls

- `free` shows the whole VM, so its numbers have nothing to do with the 512 MiB limit.
- A megabyte of 1000000 bytes instead of MiB makes `t1-diag` fail.
- After `t2-alert` the cache is read in again from disk; a `cache_mb` taken in between is stale.
- Changing `alert.conf` or the limits of `app` fails `t2-alert`; `mira lab reset` restores them.
- `current - inactive_file` (the Kubernetes working set) keeps active cache in the number: its blind spot. Whether
  it passes `t2-alert` depends on the kernel's LRU. With the multi-generational LRU (colima-mira, kernel 7.3) pages
  read with `read()` stay inactive, even after a second read, and the formula passes. With the classic two-list LRU
  the second read moves them to the active list, the formula counts them as used and fails (expected from how the
  kernel works, not measured here). The check accepts both results; `file` covers both lists and passes everywhere.

## If stuck

- Ask what `memory.current` counts, then which of those bytes exist somewhere else too (on disk).
- Ask what would happen to the cache if a program asked for 100 MiB now.
- For t1, ask for the units of `memory.stat`.
