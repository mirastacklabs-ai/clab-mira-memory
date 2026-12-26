# M3: Overcommit and the OOM killer

Level L2. A database on this node keeps dying. Three services run in one memory-capped cgroup, `svc`. Find out who
kills the database and why, then protect it.

```sh
mira lab status                                     # shows the container name
docker exec -it clab-mira-memory-m3-oom-killer-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Background

**Virtual versus resident.** `malloc` and `mmap` hand out addresses, not memory. A page costs physical memory (and is
charged to the process's cgroup) only when it is first touched.

**Overcommit.** The kernel lets processes reserve more than it could back at once, so the allocation succeeds and the
bill arrives later, at the touch. `/proc/sys/vm/overcommit_memory` picks the policy: `0` refuses only obviously
impossible requests (the default), `1` never refuses, `2` enforces a commit limit. It is a setting of the whole
kernel, so read it here but do not change it.

**Cgroup OOM versus global OOM.** When a cgroup reaches `memory.max`, the kernel first reclaims. Without swap,
anonymous memory cannot be reclaimed, so the kernel kills a process **inside that cgroup**. A global OOM happens when
the whole machine runs out. `memory.events` counts both steps: `oom` (the limit could not be met) and `oom_kill`
(processes killed). The kernel log says `Memory cgroup out of memory: Killed process ...`.

**Choosing a victim.** The kernel scores each eligible process: resident memory plus swap plus page tables, plus
`oom_score_adj` thousandths of the limit. The highest score dies. `/proc/<pid>/oom_score` shows a rescaled view of
this (computed against the whole machine, so read it for the order, not the units).

**`oom_score_adj`** ranges from -1000 (never kill) to 1000 (kill first). A child inherits its parent's value, and a
value you write applies only to that process: a restarted service gets whatever its launcher gives it. With systemd
you persist it with `OOMScoreAdjust=` in the unit.

**`memory.oom.group`** set to `1` makes the kernel kill every process of the cgroup together. Here it is `0`.

## The services

A supervisor, `m3-run`, starts `m3-db` (the database), `m3-cache` and `m3-batch` (a low-priority job that runs again and again)
as described in `/etc/m3/services.conf`, and restarts each one when it exits. It logs every exit to
`/var/log/m3/run.log` (`signal=9` means killed). A service's line is read again only when that service restarts.
The database writes its progress to `/run/m3/db.stats`.

The out-of-memory kills keep writing to the kernel log, which all containers on this machine share. Run
`mira lab stop` when you are done.

## Task 1: Who died, and why?

Find which service the OOM killer keeps killing, one PID it had when it was killed, and which service is the most
protected (lowest `oom_score_adj`), as things stand at the start. Save `/root/results/m3-oom.txt`:

```text
victim=<service name>
victim_pid=<a pid of that service that died by signal 9>
protected=<service name>
```

## Task 2: Protect the database

Make the kernel pick the batch job, not the database, and keep it that way across restarts. The batch job must keep
running (it may be killed); the database must not be killed.

Check your work with `mira lab check`; `mira lab hint --check <check-id>` helps with one check.

## What's real vs modelled

| Real | Modelled or limited |
|---|---|
| The kernel's OOM killer, cgroup limits, `memory.events`, `oom_score_adj` | Only the cgroup runs out: the machine never does |
| Demand paging: the services touch every page they allocate | The three services and the supervisor are small stand-ins |
| The victim is chosen by the kernel, not by the lab | All services run on one CPU, so kills mostly happen one at a time |
