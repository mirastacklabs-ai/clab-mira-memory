# M3 teacher notes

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

- Say why an allocation succeeds and the trouble starts only when the pages are touched.
- Say what triggers an OOM kill in a cgroup: `memory.max` reached and nothing left to reclaim.
- Predict the victim from resident size and `oom_score_adj`.
- Find the evidence: `memory.events`, the supervisor log, the kernel log, `/proc/<pid>/oom_score`.
- Protect a service so that the protection survives its restart.

## Concepts by task

- t1: virtual versus resident, overcommit, cgroup OOM versus global OOM, `oom`/`oom_kill`, SIGKILL, `oom_score`.
- t2: `oom_score_adj` (-1000 to 1000, inherited by children, lost with the process), persistence in the launcher's
  configuration (systemd: `OOMScoreAdjust=`), `memory.oom.group`.

`DB_MB` is random from 120 to 150 on every start. The tutor can `show` `cat /sys/fs/cgroup/svc/memory.events` and
`ps`; ask the learner to show `cat /proc/<pid>/oom_score_adj`, and to run and paste `run.log`, `dmesg` and the conf.

Scores measured on arm64 (`/proc/<pid>/oom_score`, rescaled against the whole machine):

| Process | Before: adj, score | After: adj, score |
|---|---|---|
| `m3-db` | 500, 1000 to 1005 | -1000, 0 |
| `m3-cache` | 0, 668 | 0, 668 |
| `m3-batch` | -900, 71 to 76 | 0, 668 to 670 |

## Checks

### t1-diag

Needs `victim=m3-db`, `protected=m3-batch` and a `victim_pid` that appears in `run.log` as `exit name=m3-db ...
signal=9`. It cannot tell an OOM kill from a manual `kill -9`: the kernel log is shared by every container on the
machine, so no check reads it. Measured on arm64: `diag_ok=0` before in 5 of 5 runs, `diag_ok=1` after in 5 of 5.

### t2-survive

Waits for `oom_kill` in `svc` to rise (up to 11 s once the batch job and the database are up), then needs: the same
`m3-db` PID still running in `svc` with at least 100 MiB resident and its `ops` counter advancing, no new database
kill in `run.log`, and the batch process that ran when the check started gone, killed by signal 9. `NA` means no batch
job is running or no OOM kill happened: the limit was raised, the batch job shrunk or stopped, or the database shrunk.
Measured on arm64 colima-mira: `survive=0` broken in 5 of 5 runs (7 to 12 s), `survive=1` fixed in 5 of 5
(5 to 10 s).

### t2-persist

Needs the running `m3-db` at `oom_score_adj` -500 or lower, the conf line of `m3-db` -500 or lower, and the conf
line and any running process of `m3-batch` at 0 or higher. Measured on arm64 colima-mira: `persist=0` broken in 17 of 17 runs,
`persist=1` fixed in 17 of 17.

## Sim pitfalls

- A supervisor reads its service's line only at a (re)start. Editing the conf changes nothing until the service
  restarts: the database must be restarted once (`pkill -TERM -x m3-db`).
- All services are pinned to CPU 4 (the last CPU on a machine with 4 or fewer) and the batch job runs at nice 19.
  Without that, a newer kernel can kill several
  processes for one shortage, before the first victim has given its memory back. Even so, `run.log` sometimes shows
  the cache or the batch job killed together with the database.
- If the cache is given a high `oom_score_adj` instead, it is killed first; this is a different policy from the task's.
- After a kill the supervisor waits 3 s before it restarts the service, so `pgrep` can come up empty for a moment.
- Making every service -1000 leaves the kernel nothing to kill and the services hang: run `mira lab reset`.
- The kills write to the kernel log that all containers share; stop the lab when done.

## If stuck

- Ask what `oom_kill` in `memory.events` counts, and why it keeps rising.
- Ask which of the three processes is biggest, then why the biggest or smallest is not always the victim.
- Ask what happens to a value written to `/proc/<pid>/oom_score_adj` when the process is replaced.
- When the learner is done, have them stop the lab: each OOM kill floods the kernel log that all containers share.
