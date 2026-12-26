# M8: Incident, pressure cascade

Level: L4. Uses the skills of M2 to M6.

The ticket: "The API box pages every few minutes. Restarting things did not help."

Deploy with `mira lab start memory/m8`, then find the container with `mira lab status` and open a shell:
`docker exec -it clab-mira-memory-m8-troubleshooting-node bash`. After `mira vm up` you need no `--context`; if your
current Docker context is not the one `mira lab status` names, add `--context <that context>` after `docker`.
The lab has no memory swap.

Three services share the cgroup `/sys/fs/cgroup/svc` (`memory.max` 640 MiB), each in its own child:

| Cgroup | Service | What it is for |
|---|---|---|
| `svc/db` | `m5-db` | the database: random reads of a 288 MiB file, 2000 a second |
| `svc/api` | `m4-api` | the API |
| `svc/backup` | `m8-backup` | a backup that streams a 400 MiB archive, forever |

A supervisor, `m3-run`, starts them from `/etc/m3/services.conf` and restarts whatever exits
(log: `/var/log/m3/run.log`). It reads a service's line each time it starts that service.

Read the whole picture before you change anything: `memory.events` and `memory.events.local`, `memory.pressure`,
`memory.stat` per cgroup, `ps`, `oom_score_adj`, the supervisor's log. Then fix in the order that stops the bleeding.

Trouble builds up slowly: the first out-of-memory kill in `svc` comes about 6 to 14 minutes after the start.

## The service level (SLO)

A monitor writes one line a second to `/run/m8/slo`: `<unix time> <good 0|1> <reasons>` (follow it with
`tail -F /run/m8/slo`; the file is replaced each second). The checks read the running monitor itself, not this file.
A second is good when it has no reason:

| Reason | Meaning |
|---|---|
| `restart` | the database process is not the one of the second before |
| `stale` | the database's stats (`/run/m5/stats`) are more than 5 s old |
| `slow` | the database did fewer than 1600 reads in the last second |
| `stall` | the database's cgroup stalled on memory for more than 10 ms in the last second, or read more than 100 pages of its file back a second over the last two |
| `cache` | the backup can still push out the database's pages |
| `victim` | the OOM killer's preference is wrong, running or in the conf |
| `uncapped` | the API has no memory limit from 32 to 256 MiB on its own cgroup |
| `layout` | a service is outside its cgroup, `svc` lost its limit, or the database no longer does its whole job |
| `down` | the API or the backup has been away or stopped for more than 15 s |

The target is at least 90 % good seconds over the last 300.

## Task 1: Stop the leak spreading

Contain the leaking service in its own cgroup, and keep it running. `memory.high` slows a group down and
reclaims from it; `memory.max` kills inside it. Without swap, `memory.high` cannot reclaim anonymous memory,
so it only delays the kill.

## Task 2: Protect the database's cache

Stop the backup from pushing the database's working set out of memory, without stopping the backup.

## Task 3: Pick the right victim

If memory still runs out, the database must not be the process that is killed, also after restarts.

## Task 4: Hold the SLO and report

Hold the service level and write `/root/results/m8-report.txt`:

```text
leak=<command name of the leaking process>
evictor=<command name of the process that evicted the database's cache>
victim=<command name of the process that was being killed>
leak_rate_mb_min=<MiB per minute>
```

Measure the leak rate before you contain the process, or just after a restart: a throttled process hardly grows.

## What's real vs modelled

- Real: the cgroup limits, page reclaim, pressure stall information (PSI), the OOM killer and `oom_score_adj`.
- Modelled: the three services and the supervisor are small stand-ins.
- Scaled: a real review would ask for stability over a longer time; here 10 minutes are cut to 5.
