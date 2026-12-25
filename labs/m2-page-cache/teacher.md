# M2 teacher notes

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
running in `app`. The check re-reads the archive first if part of it has left the cache. Measured on arm64:
`diag_ok=0` before the file is saved, `diag_ok=1` after the solution.

### t2-quiet

Fills the rest of `app` with page cache (a temporary sparse file, no disk I/O), so `memory.current` is at the limit,
then runs the alert: it must print `OK`. It also needs `m2-api` running in `app`, the cgroup limits unchanged and
`/etc/m2/alert.conf` unchanged (`threshold_pct=40`).

`used_pct` seen by the alert, arm64 (colima-mira), 5 runs each plus 2 each with `m2-api` at 40 and at 60 MiB:

| Alert | cache full (`t2-quiet`) | anonymous memory high (`t2-fires`) |
|---|---|---|
| broken (`current`) | 99 | 99 |
| fixed (`current - file`) | 7 to 11 | 88 |

The threshold of 40 is more than 1.5 times the worst quiet value of the fixed alert (11), less than half the broken
value (99), and less than the firing value divided by 1.5 (58).

### t2-fires

Starts a probe in `app` that brings anonymous memory to 88 % of the limit, runs the alert once every page is
touched, and expects `ALERT`. Same preconditions as `t2-quiet`. The broken alert passes this check too.

## Sim pitfalls

- `free` shows the whole VM, so its numbers have nothing to do with the 512 MiB limit.
- A megabyte of 1000000 bytes instead of MiB makes `t1-diag` fail.
- After `t2-fires` the cache is read in again from disk; a `cache_mb` taken in between is stale.
- Changing `alert.conf` or the limits of `app` fails the t2 checks; `mira lab reset` restores them.
- `current - inactive_file` (the Kubernetes working set) keeps active cache in the number: its blind spot. It passes
  `t2-quiet` where the archive's pages stay inactive (colima-mira, kernel 7.3, multi-gen LRU) and fails it where the
  kernel has moved them to the active list. `file` covers both lists.

## If stuck

- Ask what `memory.current` counts, then which of those bytes exist somewhere else too (on disk).
- Ask what would happen to the cache if a program asked for 100 MiB now.
- For t1, ask for the units of `memory.stat`.
