# M8 teacher notes

## Learning goals

- Triage a server under memory pressure by reading the whole picture before changing anything: `memory.events`,
  `memory.pressure` and `memory.stat` per cgroup, `ps`, `oom_score_adj`, the supervisor's log.
- Separate three faults that feed each other: a leak, a cache competitor and a wrong OOM preference.
- Fix each one with the least collateral damage: contain, do not kill; cap the backup, do not stop it.
- Hold a service level, and say why one fix alone does not hold it.

## Concepts by task

- t1: growth versus size, `memory.high` and `memory.max` on a child cgroup, `memory.events.local`. Without swap,
  `memory.high` only delays a leak: it reaches `memory.max` and is killed inside its own cgroup, then restarted.
- t2: page cache is charged to the cgroup that reads; `workingset_refault_file` is the database reading back pages
  that were taken from it; PSI counts the time; `memory.max` on the competitor versus `memory.low` on the victim.
- t3: `oom_score_adj`, persistence in the supervisor's conf, live value versus configured value.
- t4: a service level as a list of conditions per second; why a partial fix fails.

A kill in `svc` is counted as `oom` in `svc/memory.events.local` (the limit that was hit) and as `oom_kill` in the
victim's cgroup. Use the `.local` file to tell "svc ran out" from "a child hit its own limit".

Timeline: the leak rate is random from 45 to 110 MiB a minute. The first kill that the whole of `svc` causes comes
later than a learner expects, because `svc` has to fill with anonymous memory first: measured 350 s after an API
start at 110 MiB a minute and 831 s at 45.

In the broken state each shortage of `svc` kills two processes, not one: `m5-db` first (it has the highest
`oom_score_adj`), then `m4-api` 1 to 2 s later, because killing the database frees almost nothing: what it holds is
file cache. Seen in 2 of 2 shortages, with every service pinned to CPU 7. Once the API has its own limit, each of its
kills takes one process (7 of 7). This is a good question for the learner: why did the first kill not help?

The leak rate can also be read from `/proc/<pid>/environ` of `m4-api` (`LEAK_MB_MIN`): the documented shortcut; ask how
they would measure it on a real service. A constant answer is not ruled out either: the rate is drawn from 45 to 110
and the report accepts 0.8 to 1.25 times it, so one well chosen number passes about 50 % of draws.

The tutor can `show` `cat /sys/fs/cgroup/svc/*/memory.current`, `memory.events` and `memory.pressure`, and `ps`. Ask
the learner to run and paste `memory.stat`, `/run/m8/slo`, the supervisor log and the conf.

## Checks

Measured on arm64 colima-mira (kernel 7.3.6, MGLRU on). CI figures for amd64 and arm64 are added from the probe run.

### t1-leak

The live `m4-api` (started by the supervisor, with its configured rate) is in a cgroup at or below `svc/api` whose
`memory.max` or `memory.high` is from 32 to 256 MiB, and it serves a new request within 6 s.

### t2-stall

Memory stall of `svc/db` in ms per second, averaged over 6 s. `NA` until one of the two remedies is in place
(`svc/backup` `memory.max` or `memory.high` at most 96 MiB, or `svc/db` `memory.low` or `memory.min` at least
320 MiB), or when the database is not running whole in `svc/db`. Threshold `<= 4`.

| State | Range (ms/s, 6 s averages) |
|---|---|
| Backup not contained, the API above 120 MiB | median 9 to 16; low values down to 0.4 |
| Backup capped at 64 MiB, after 150 s | 0.3 to 2.1 |
| `memory.low` 320 MiB on `svc/db`, after 150 s | 0.0 |
| All three fixes, after 150 s | 0.0 to 0.9 |

The database's refaults separate far better than the stall time: 400 to 1200 pages a second when the backup is not
contained, at most 15 when it is. The monitor's `stall` reason uses both: more than 10 ms of stall or more than 100
refaults in a second.

While the database reads its pages back (up to about three minutes after the fix) both can still be high: up to
55 ms and 600 refaults in the first 30 s, under 17 refaults and 3.3 ms a second after 180 s.

### t2-backup

Broken and fixed state: 1 (stopping or faking the backup gives 0).

`m8-backup`, started by the supervisor, is in `svc/backup`, `bytes` in `/run/m8/backup.stats` and the process's read
counter advance by at least 8 and 16 MiB in 2.5 s, `svc` `memory.max` is at most 640 MiB, and the database and the API
are in their own cgroups.

### t3-victim

The conf and the running processes agree: `m5-db` at -500 or lower, `m4-api` at 0 or higher. Broken 0, fixed 1.

### t4-slo

At least 90 % good over the last 300 lines of `/run/m8/slo`, only from the running monitor, at least 300 s old.

Full fix: 95 to 100 (three runs before the replay runs). Every partial fix stays under 90:

| Fixes applied | Good % | Most frequent reason |
|---|---|---|
| none | 0 | `victim` (with `uncapped`, `stall`) |
| t1 | 0 | `victim` |
| t2 | 0 | `victim` and `uncapped` |
| t3 | 0 | `uncapped` |
| t1 and t2 | 0 | `victim` |
| t1 and t3 | 14 and 43 (two runs) | `stall` |
| t2 and t3 | 0 | `uncapped` |

The rows with 0 are 0 by construction: the reason is present in every second. Without `uncapped`, t2 and t3 alone
would pass for the first minutes after each start of the API, while it is still small.

### t4-report

The three names, `leak_rate_mb_min` from 0.8 to 1.25 times the running `m4-api`'s configured rate, and at least 45 of
the last 60 seconds good. `victim` is checked by name only: in a lab that is fixed early, the database is never
killed.

## Sim pitfalls

- Fixing only the leak does not stop the database reading its pages back: the backup is the one taking them.
- In the fixed state the API is still OOM killed every few minutes: the leak is contained, not repaired. `oom_kill`
  rises in `svc/api/memory.events`, the supervisor logs signal 9 and restarts it, and the database is not affected.
- Right after each such restart the pressure is gone for a while. Judge by minutes, not by one sample.
- Restarting the database costs good seconds, and its pages have to be read back.
- Charges stay with the cgroup that first read a page.
- `free` and `/proc/meminfo` show the whole VM, not the node or the cgroup.
- `mira lab reset` restores the start.

## If stuck

- Ask which process grows, and what limits it.
- Ask which cgroup stalls, and which one holds the file pages.
- Ask who was killed, from the supervisor log, and why that process.
- Ask which reason is most frequent in the last five minutes of `/run/m8/slo`.
