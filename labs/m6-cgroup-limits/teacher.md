# M6 teacher notes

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

- Read `memory.events`, `memory.current` and `memory.peak` of a cgroup.
- Recognise an OOM-kill loop under a supervisor as a sizing problem.
- Say what `memory.max` and `memory.high` do, and how `memory.low`/`memory.min` differ.
- Size a limit from a measured peak plus headroom.

## Concepts by task

- t1: cgroup tree, `memory.events`, exit status 137, `memory.peak` (and why it cannot exceed a limit that kills).
- t2: `memory.max`, `memory.high`, throttling, headroom, watching a window, Kubernetes and systemd equivalents.

## Checks

The job size `JOB_MB` is 120 to 150 MiB, random per start. `memory.max` starts at 96 MiB.

### t1-diag

`diag_ok=1` when `oom_kills` is the live `oom_kill` or up to 2 below it (and at least 2), `peak_mb` is within 3 MiB of
the live `memory.peak` of `app` and at least `JOB_MB`, and that live peak holds a whole job. The last condition means a
job has actually fitted: a number typed without measuring does not pass. One job's peak is 122 to 152 MiB.

Measured on colima-mira (arm64), 5 fresh starts, `JOB_MB` 136 to 149: broken `diag_ok=0` x5; after the solution
`diag_ok=1` x5 (peak 138 to 151 MiB, `oom_kill` 20). The fixed file `oom_kills=2 peak_mb=135` read `diag_ok=0` in 5 of
5 starts, both broken and fixed.

### t2-nokill

`kills_60s=0` only on kernel evidence: the running `m6-worker` in `app` started at least 60 s ago
(`/proc/<pid>/stat`), and `oom_kill`, `oom` and `max` in `memory.events` stand still for 4 s. `oom` and `max` catch a
worker that cannot be killed and hangs at the limit. `mon.log` does not decide the result; when the check fails it
only supplies the number of kills to show (else `NA`).

Measured on colima-mira, 5 runs each: broken 13, 14, 13, 14, 13; fixed 0, 0, 0, 0, 0. The broken number falls to about
6 once the supervisor backs off to 10 s (from the 20th kill in a row), and can be `NA`.

### t2-jobs

`jobs_60s`: rise of the job counter over the last 60 samples of `/run/m6/mon.log`; bound 6 (§5: worst fixed 14 → at most 9; broken 0; 6 leaves room for slower CI runners). When it rose, `app` must
also be seen holding at least 90 % of a job.

Measured on colima-mira, 5 runs each: broken 0, 0, 0, 0, 0; fixed 14, 14, 15, 16, 14 (VM shared with other labs). The
bound 6 is 0.43 of the worst fixed value (14).

### t2-limits

`limits_ok=1` when `memory.max` is a number from `JOB_MB` + 16 MiB to 512 MiB and `memory.high` is a number at least
`JOB_MB` MiB, at least the live `memory.peak`, and below `memory.max`.

Measured on colima-mira, 5 runs each: broken 0 x5; fixed 1 x5. `memory.high` 1 MiB under the peak read 0.

## Sim pitfalls

- After a change, the 60 s window still holds the old kills. Wait at least 70 seconds before `mira lab check`.
- `free` and `/proc/meminfo` show the whole VM, not `app`.
- The tutor's `show` cannot read `memory.peak` or `memory.high`: ask the learner to run `cat` and paste the output.
- Writing to `memory.peak` does not reset what `cat` shows.
- Lowering `memory.max` below current use reclaims and can kill at once.
- The limits are not persisted: `mira lab reset` returns to the broken state.

## If stuck

- Ask what exit status the supervisor logs, and what `memory.events` counts.
- Ask why `memory.peak` equals the limit, and what would have to change to see the real need.
- For t2, ask what happens at `memory.high` and at `memory.max`, and which should be hit first.
