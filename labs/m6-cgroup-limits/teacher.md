# M6 teacher notes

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

`diag_ok=1` when `oom_kills` is between 2 and the live `oom_kill`, `peak_mb` is within 15 % of `JOB_MB`, and the live
`memory.peak` of `app` is at least `JOB_MB` MiB. The last condition means a job has actually fitted: a guessed number
in the file alone does not pass.

Measured on colima-mira (arm64), 5 fresh starts, `JOB_MB` 121 to 150: broken `diag_ok=0`, peak pinned at 96 MiB; after
the solution `diag_ok=1`, peak 122 to 152 MiB.

### t2-nokill

`kills_60s`: live `oom_kill` minus the value 60 samples ago in `/run/m6/mon.log`. Needs 60 recent samples and a
running `m6-worker` in `app`; `m6-mon.sh` alive, the log written in the last 5 s and its last `oom_kill` equal to the
live `memory.events` value; otherwise `NA`.

Measured on colima-mira, 5 runs each: broken 14, 14, 14, 15, 14; fixed 0, 0, 0, 0, 0. The bound is 0: any kill in the
window is the fault itself, and the fixed limit leaves 64 MiB of room, so no kill can occur.

### t2-jobs

`jobs_60s`: rise of the job counter over the same window; bound 10. When it rose, `app` must also be seen holding at
least 90 % of a job.

Measured on colima-mira, 5 runs each: broken 0, 0, 0, 0, 0; fixed 17, 16, 17, 17, 16. The bound 10 is 0.63 of the worst
fixed value.

### t2-limits

`limits_ok=1` when `memory.max` is a number from `JOB_MB` + 16 MiB to 512 MiB and `memory.high` is a number from
`JOB_MB` MiB to below `memory.max`.

Measured on colima-mira, 5 runs each: broken 0 (`memory.high` is `max`, `memory.max` below `JOB_MB`); fixed 1.

## Sim pitfalls

- After a change, the 60 s window still holds the old kills. Wait a full minute before `mira lab check`.
- `free` and `/proc/meminfo` show the whole VM, not `app`.
- The tutor's `show` cannot read `memory.peak` or `memory.high`: ask the learner to run `cat` and paste the output.
- Writing to `memory.peak` does not reset what `cat` shows.
- Lowering `memory.max` below current use reclaims and can kill at once.
- The limits are not persisted: `mira lab reset` returns to the broken state.

## If stuck

- Ask what exit status the supervisor logs, and what `memory.events` counts.
- Ask why `memory.peak` equals the limit, and what would have to change to see the real need.
- For t2, ask what happens at `memory.high` and at `memory.max`, and which should be hit first.
