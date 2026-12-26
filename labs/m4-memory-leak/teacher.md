# M4 teacher notes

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

- Tell a leak (growth over time) from a big process (size).
- Measure a growth rate from two readings of RSS.
- Contain a leaking service with a cgroup limit without harming its neighbours.
- Say what `memory.high` does and what `memory.max` does, and why neither fixes the bug.

## Concepts by task

- t1: RSS, `VmRSS`, `smaps_rollup`, `pidstat -r`, leak versus cache versus fragmentation.
- t2: cgroup v2, `memory.high`, `memory.max`, `memory.events`, OOM kill inside a group, supervisor restart.

## Checks

Measured on arm64 (colima-mira). CI arches are measured by the controller's probe runs.

### t1-leak

`leak_ok=1` when `pid` is the live `m4-api` (or the one just before it, if the kernel killed it at a limit) and
`rate_mb_min` is within 0.8 to 1.25 times the growth the check measures over 6 s from `smaps_rollup`. When the api
uses 90 % or more of its `memory.high` or `memory.max`, the configured rate (`LEAK_MB_MIN`) is accepted too. The
rate is drawn at start from the whole numbers 12 to 72. The api switches transparent huge pages off for itself, so
its RSS grows smoothly (`AnonHugePages` 0 kB).

Measured live rate, 6 readings at each configured rate:

| Configured | Live (MiB/min) | Right answer | 3/4 of it | 1.3 times it | Constant 35 |
|---|---|---|---|---|---|
| 12 | 11.95 to 12.54 | 1 in 6 of 6 | 0 | 1 (15 is 1.25 times 12) | 0 |
| 24 | 23.94 to 24.02 | 1 in 6 of 6 | 0 | 0 | 0 |
| 48 | 48.67 to 48.75 | 1 in 6 of 6 | 0 | 0 | 0 |
| 72 | 71.95 to 72.19 | 1 in 6 of 6 | 0 | 0 | 0 |

A guessed constant: a value `c` passes a deploy with rate `r` only if `0.8 r <= c <= 1.25 r`, that is if `r` lies
between `0.8 c` and `1.25 c`, a span of `0.45 c`. The span must also stay under 72, so the best constants (about 57)
cover 26 of the 61 rates: 43 %. The chance that such a constant passes 4 or more of 5 random deploys is at most
5 x 0.43^4 x 0.57 + 0.43^5 = 11 %. The constant 35 covers 16 of 61 rates (26 %). One pass therefore does not prove
that the learner measured: ask for the two readings.
Repeated blind retries can walk the band; ask for the readings.

Known shortcut: `/proc/<pid>/environ` of the api holds `LEAK_MB_MIN`. A learner who reads it has not measured
anything.

### t2-limit

`limit_ok=1` when every `m4-api` is in the cgroup `app/api` itself (not a child of it, which would stop `m4-run`
from starting the next one) with `memory.max` or `memory.high` between 64 and 256 MiB, the supervised one has an
environment the lab could have started it with, and a new report reaches `/run/m4/api.stats` within 6 s. A limit
under 64 MiB mostly produces a kill loop, so it does not count.

Broken (no limit): 0 in 5 of 5. Fixed with `memory.max` 200M and `memory.high` 192M at 72 MiB/min: 1 in 8 of 8.
`memory.high` 64M alone: 1 in 6 of 6. `memory.max` 63M, 32M, 300M: 0; 64M, 256M: 1. The api moved into a child
cgroup, with the limit on the child or on `app/api`: 0. The check returns within 9 s, also with the api stopped or
gone.

### t2-worker

`worker_ok=1` when the pid in `/run/m4/worker.pid` is `m4-worker`, not stopped, in `app/worker`, not frozen,
holding at least 179 MiB, and `app/worker/memory.max` is a number of at most 805306368 (768 MiB). It passes before the solution. Untouched: 1
in 5 of 5. Stopped, moved, unlimited, frozen, or stopped and unlimited: 0 in 5 of 5; restored: 1.

## Sim pitfalls

- `free` and `/proc/meminfo` show the whole VM, not the node.
- The worker is the biggest process for the first 3 to 18 minutes, depending on the rate. That is the point.
- To start the services again, restart the lab (`mira lab reset`, or stop and start). Do not run `m4-run` by hand: it
  would start the api without the lab's rate, and the checks would fail.
- An unlimited api grows until `app` (768 MiB) is full; the kernel then kills inside `app` and `m4-run` restarts
  the api. A saved pid is then stale.
- `memory.events` is hierarchical: `app/memory.events` includes what happened in `app/api`. Use
  `memory.events.local` to see which group hit its own limit.
- Without swap `memory.high` cannot reclaim this memory, it only delays. With `high` alone the api keeps growing,
  very slowly, and never gets killed.
- `memory.high` set just under `memory.max` (192M and 200M) barely throttles before the kill; a wide gap slows the
  api down for minutes.

## If stuck

- Ask which of the two processes is different a minute later.
- Ask for the two readings and the seconds between them, then for the arithmetic.
- For t2, ask the learner to run and paste `cat /proc/<pid>/cgroup` and the `memory.max` there.
