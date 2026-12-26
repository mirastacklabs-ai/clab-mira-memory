# M8 teacher notes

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
start at 110 MiB a minute and 831 s at 45. In CI the first kill in `svc` came after (min/median/max) 351/543/625 s on
amd64 and 346/495/782 s on arm64.

In the broken state each shortage of `svc` kills two processes, not one: `m5-db` first (it has the highest
`oom_score_adj`), then `m4-api` 1 to 2 s later, because killing the database frees almost nothing: what it holds is
file cache. Seen in 2 of 2 shortages, with every service pinned to CPU 7. Once the API has its own limit, each of its
kills takes one process (7 of 7). This is a good question for the learner: why did the first kill not help?

The leak rate can also be read from `/proc/<pid>/environ` of `m4-api` (`LEAK_MB_MIN`): the documented shortcut; ask how
they would measure it on a real service. A constant answer is not ruled out either: the rate is drawn from 45 to 110
and the report accepts 0.8 to 1.25 times it, so one well chosen number passes about 50 % of draws.

`/etc/m3/services.conf` shows `LEAK_MB_MIN` on the `m4-api` line too, as `environ` does. Do not point the learner at
either value. The report check (`t4-report`) still requires the three names, `leak_rate_mb_min` from 0.8 to 1.25
times that configured rate, and at least 45 of the last 60 seconds good.

The tutor can `show` `ps`, and one named cgroup file such as `cat /sys/fs/cgroup/svc/db/memory.current`. `show` takes
no globs, so the learner shows `cat /sys/fs/cgroup/svc/*/memory.current`, `memory.events` and `memory.pressure`. Ask
the learner to run and paste `memory.stat`, `/run/m8/slo`, the supervisor log and the conf.

## Checks

Measured on arm64 colima-mira (kernel 7.3.6, MGLRU on), and by a CI probe on amd64 and arm64 (5 runs each). CI
figures are min/median/max, written amd64 | arm64. `lab verify` passed 5 of 5 times on each, in 493 to 509 s.

### t1-leak

The live `m4-api` (started by the supervisor, with its configured rate) is in a cgroup at or below `svc/api` whose
`memory.max` or `memory.high` is from 32 to 256 MiB, and it serves a new request within 15 s.

### t2-stall

Memory stall of `svc/db` in ms per second, averaged over 6 s. `NA` until one of the two remedies is in place
(`memory.max` or `memory.high` of at most 96 MiB on the backup's cgroup or a parent up to `svc/backup`, or
`svc/db` `memory.low` or `memory.min` of at least 320 MiB), or when the database is not running whole in `svc/db`.
Threshold `<= 2`.

| State (CI, raw ms/s) | amd64 | arm64 |
|---|---|---|
| Cascade (nothing fixed) | 0/8.1/40 | 0/9.6/57 |
| Partial fixes | 0/12.4/191 | 0/17.3/181 |
| All fixes | 0 | 0 |

The threshold follows plan §5: the worst fixed value is 0, and the lowest median of a broken run is 4.5 (amd64) and
5.6 (arm64). A single window can read 0 while the lab is broken, so the stall number alone does not keep a broken lab
failing: the `NA` guard does. The check prints `NA` until a remedy is in place. Just after a start, with only the leak
capped, the database may not stall for minutes: the backup's pages are evicted first. The monitor's `stall` reason is
stricter than this check: more than 10 ms of stall in a second, or more than 100 refaults a second over two seconds
(refaults averaged 1100 to 1400 a second broken; at most 1 fixed, from the CI probe).

### t2-backup

Broken and fixed state: 1 (stopping or faking the backup gives 0).

`m8-backup`, started by the supervisor, is in `svc/backup`, `bytes` in `/run/m8/backup.stats` and the process's read
counter advance by at least 8 and 16 MiB in 2.5 s, `svc` `memory.max` is at most 640 MiB, and the database and the API
are in their own cgroups.

The backup streams 8 MiB a second with no readahead and reads each block 16 times. It reads a block again only while
the whole block is still in the page cache (`mincore`), so a reclaimed block costs no second disk read. Before this, one
amd64 fixed run read up to 132 MiB/s from disk.

| Disk reads, MiB/s per 5 s | amd64 | arm64 |
|---|---|---|
| Backup, fixed (CI) | 7.7/8.1/8.3 | 7.9/8.0/8.3 |

With `mincore`, one arm64 colima-mira run (`/proc/<pid>/io`): at most 7.9 MiB/s in any 5 s broken, 8.2 over 15 minutes fixed.
In the cascade the database and the backup together read up to 21.1 MiB/s from disk.

### t3-victim

The conf and the running processes agree: `m5-db` at -500 or lower, `m4-api` at 0 or higher. Broken 0, fixed 1.

### t4-slo

At least 90 % good over the last 300 one-second verdicts of the running monitor, at least 300 s old.

The check does not trust a file: the monitor keeps its last 300 verdicts in its own command line (it re-execs itself
once a second), and the check also wants it running (state `R` or `S`, going to sleep again within 1.2 s). Seconds in
which the monitor was stopped count as bad. `/run/m8/slo` is for people to read. Rewriting it, at 20 Hz or with the
monitor stopped, changes nothing, and a second monitor handed 300 good verdicts drops them.

Not caught: a root user who writes their own program to pose as the monitor, or who uses the shipped one. A root shell
can kill the monitor, open `/run/m8/slo.lock` on fd 9 and lock it, wait 300 s, then `exec` `/opt/lab/m8-slo.sh` with
300 forged good verdicts: `exec` keeps the process's start time, so the age test passes. Comparing that start time with
`/run/mira/ready` would not help: root can change the file's time, and a learner who restarts a dead monitor would fail.

Full fix, CI: good % is 93 at the end of the solution (the window still holds seconds from before the fix), 99 to 100
from 300 s later, and 100 from 600 s later. The cascade read 0 in every sample, and t1 with t3 read 0 in all 15
windows on each architecture. Every partial fix is 0 by
construction, because at least one of `cache`, `victim` or `uncapped` is there every second:

| Fixes applied | Good % | Reasons seen (seconds out of the window) |
|---|---|---|
| none | 0 | `cache`, `victim`, `uncapped`, `stall` (89 of 89) |
| t1 | 0 | `cache`, `victim`, `stall` (89 of 89) |
| t2 | 0 | `victim`, `uncapped` (90), `stall` (83) |
| t3 | 0 | `cache`, `uncapped`, `stall` (90) |
| t1 and t2 | 0 | `victim` (90), `stall` (76) |
| t2 and t3 | 0 | `uncapped` (90), `stall` (42) |
| t1 and t3 | 0 (90 s, and 3 windows of 300 s) | `cache`, `stall` (every second) |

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
