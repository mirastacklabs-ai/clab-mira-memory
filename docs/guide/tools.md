# Tools

Run these in a [shell on the lab node](getting-started.md#open-a-shell-on-the-node). The node is a container: it
shares the VM's kernel, so some tools describe the whole VM rather than your lab.

## Commands

| Command | Shows | Trap |
|---|---|---|
| `free -m` | memory totals in MiB | VM-wide; read `available`, not `free` |
| `vmstat 1 5` | run queue, memory, swap in/out, I/O, CPU | the first line is an average since boot; VM-wide |
| `ps -o pid,vsz,rss,comm` | virtual and resident size in KiB | add `-e` for all processes; RSS counts shared pages in full |
| `pidstat -r 1` | page faults and RSS over time | one sample is not a trend |
| `pmap -x <pid>` | each mapping with its RSS | a summary of `smaps`: no PSS |
| `smem` | USS, PSS and RSS per process | only PSS adds up across processes |

## Per process: `/proc/<pid>/`

| File | Shows | Trap |
|---|---|---|
| `maps` | address ranges, permissions, backing file | says nothing about what is resident |
| `smaps` | per mapping: Size, Rss, Pss, private and shared, `AnonHugePages`, `VmFlags` | long; a snapshot |
| `smaps_rollup` | the totals of `smaps` | hides which mapping grew |
| `status` | `VmSize`, `VmRSS`, `VmHWM` (peak RSS) | `VmSize` is not memory used |
| `stat` | minor faults (field 10), major faults (field 12) | cumulative: take the difference of two readings |
| `cgroup` | which cgroup the process is in | the path is relative to `/sys/fs/cgroup` |
| `oom_score`, `oom_score_adj` | OOM ranking and its adjustment | a written value is lost when the process restarts |

## Whole system

| File | Shows | Trap |
|---|---|---|
| `/proc/meminfo` | MemTotal, MemFree, MemAvailable, Cached and more | the whole VM, even inside a container |
| `/proc/vmstat` | kernel VM counters: faults, reclaim, THP | VM-wide and cumulative |
| `/proc/pressure/memory` | PSI for the whole VM | includes other containers; use your cgroup's file |

## cgroup files: `/sys/fs/cgroup/<group>/`

| File | Shows | Trap |
|---|---|---|
| `memory.current` | bytes charged now | includes page cache that can be reclaimed |
| `memory.peak` | highest usage | never goes down (newer kernels allow a reset) |
| `memory.max`, `memory.high` | the limits, or `max` | a limit on a parent also applies |
| `memory.stat` | what the bytes are | `file` is not all free for the taking: some is in active use |
| `memory.events` | how often limits were hit, and kills | cumulative: watch whether it rises |
| `memory.pressure` | stall time of this group | `avg10` lags; `total` is exact |
| `cgroup.procs` | the pids in the group | children are in their own files |

`ls /sys/fs/cgroup` shows the groups the lab created. The meanings are in [concepts](concepts.md).
