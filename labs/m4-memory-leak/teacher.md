# M4 teacher notes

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
`rate_mb_min` is within 0.67 to 1.5 times the growth the check measures over 6 s from `smaps_rollup`. When the api
uses 90 % or more of its `memory.high` or `memory.max`, the configured rate (`LEAK_MB_MIN`) is accepted too.
The band is fixed by the brief. Broken (no or wrong file): 0 in 5 of 5, also for twice and half the true rate and for
the worker's pid. Right answer: 1 in 6 of 6; live rate 38.37 to 40.04 MiB/min for a configured 38 (+1 to +5 %),
`VmRSS` over 10 s gave 38 in 6 of 6. With `memory.high` 40M on an api of 97M (live rate 0.12) the configured value
gave 1 in 5 of 5 and twice the value 0 in 3 of 3.

Known shortcut: `/proc/<pid>/environ` of the api holds `LEAK_MB_MIN`. A learner who reads it has not measured
anything; ask for the two readings.

### t2-limit

`limit_ok=1` when every `m4-api` is at or below `app/api` with `memory.max` or `memory.high` between 32 and 256 MiB,
the supervised one has the environment the lab started it with, and a new report reaches `/run/m4/api.stats` within
6 s. A limit under 32 MiB only produces a kill loop, so it does not count. Broken (no limit): 0 in 5 of 5. Fixed with `memory.max` 200M and
`memory.high` 192M: 1 in 8 of 8; over 7 minutes, including one contained kill, the counter rose by 8 to 12 in every
2 s sample. `memory.high` 40M alone on a 66M api: 1 in 6 of 6, though 31 of 89 2 s samples showed no new report
(longest gap under 6 s). 300M: 0; 256M: 1; a limit on another
cgroup, a stopped or frozen api (with or without a fake writer), the api moved away, or `m4-run` stopped: 0.

The api answers from a thread of its own, so it keeps reporting while the allocating thread sleeps in a
`memory.high` penalty.

### t2-worker

`worker_ok=1` when the pid in `/run/m4/worker.pid` is `m4-worker`, not stopped, in `app/worker`, not frozen and
holding at least 179 MiB. It passes before the solution. Stopped or moved worker: 0; restored: 1.

## Sim pitfalls

- `free` and `/proc/meminfo` show the whole VM, not the node.
- The worker is the biggest process for about the first five minutes. That is the point.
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
