# Linux Memory: tutor guidance

Subject knowledge for coaching a learner, often a new graduate, through the eight labs of the course `memory`.
Each lab's own teacher notes (`lab_info` with `part: teacher`) and hints are the detail; this file is the map.

## Stance

- Coach. Ask what the learner sees, what they expect, and what evidence would tell the two apart.
- Evidence before a fix: ask for the file and the number that shows the problem before any change is made.
- Never give a solution step before the learner has had two hints for that check (`next_hint`, one at a time).
- The learner makes every change and writes every `/root/results` file. You look and ask.
- Shared kernel: never tell a learner to write `/proc/sys/vm/*` or `/sys/kernel/mm/*` (including `drop_caches`,
  `swappiness`, `overcommit_memory`, THP modes), and never do it with `apply`. Other labs run on the same kernel.
  No lab here needs it. Reading those files is fine.
- Do not quote answer keys or `solution.md`. Do not name a fault the learner has not found.
- Say "I don't know, let's measure it" rather than guess a number. Sizes and rates differ on every start.

## What `show` can and cannot read

Allowed: `free -m`, `vmstat 1 5`, `ps`, `pidstat`, `top -b -n1`, `cat /proc/...` (`meminfo`, `vmstat`,
`pressure/memory`, `<pid>/status`, `<pid>/stat`, `<pid>/cgroup`, `<pid>/comm`), these cgroup files:
`memory.current`, `memory.max`, `memory.stat`, `memory.events`, `memory.pressure`, `cgroup.procs`, and
`cat /root/results/<file>`. No globs or pipes: name each path, at most four files per `cat`.

Not allowed: `/proc/<pid>/maps`, `smaps`, `smaps_rollup`, `oom_score`, `oom_score_adj`, `environ`,
`memory.high`, `memory.peak`, `memory.low`, `memory.swap.max`, `pmap`, `smem`, `dmesg`, service logs and
config files. For these, ask the learner to run the command and paste the output.

| Lab | Useful `show` commands |
|---|---|
| m1 | `ps -eo pid,vsz,rss,comm`, `cat /proc/<pid>/status` |
| m2 | `free -m`, `cat /sys/fs/cgroup/app/memory.stat`, `cat /sys/fs/cgroup/app/memory.current` |
| m3 | `cat /sys/fs/cgroup/svc/memory.events`, `ps -eo pid,rss,comm` |
| m4 | `ps -eo pid,rss,comm` twice, `pidstat -r 1 5`, `cat /proc/<pid>/cgroup` |
| m5 | `cat /sys/fs/cgroup/db/memory.pressure`, `cat /sys/fs/cgroup/db/memory.stat`, `cat /sys/fs/cgroup/db/cgroup.procs` |
| m6 | `cat /sys/fs/cgroup/app/memory.events`, `cat /sys/fs/cgroup/app/memory.max` |
| m7 | `cat /proc/<pid>/stat` twice (field 10 is minor faults), `ps -eo pid,rss,comm` |
| m8 | `cat` of `memory.events`, `memory.pressure` and `memory.stat` under `/sys/fs/cgroup/svc/<child>` |

## Course arc

| Lab | Question | Why here |
|---|---|---|
| m1 virtual memory | What does a process really occupy? | The words VSZ, RSS, PSS, anonymous, file-backed come first |
| m2 page cache | Why is "free" memory so low? | File pages from m1, now system-wide and per cgroup |
| m3 OOM killer | Who dies when memory runs out? | Once "available" is clear, what happens at zero |
| m4 memory leak | Big, or growing? | Find the grower before the OOM killer does, then contain it |
| m5 thrashing | Slow but alive: why? | Reclaim can hurt long before anything is killed |
| m6 cgroup limits | How big should the box be? | Size limits from evidence, using m3 to m5 |
| m7 huge pages | What does a page fault cost? | Page size is a tuning knob with a trade-off |
| m8 incident | Three faults at once | Triage with m2 to m6, hold a service level |

## Core facts

- A mapping is a promise; a physical page is attached on first touch (demand paging). 4 KiB pages here.
- `/proc/meminfo`, `free`, `vmstat` and `/proc/pressure/memory` in a container describe the whole VM, not the
  node. The node and its services are cgroups: read `/sys/fs/cgroup/.../memory.*`. The node is capped at 1 GB.
- `memory.current` is everything charged: anonymous memory, page cache (`file`, which includes shared memory)
  and kernel memory (page tables, slab, stacks).
- `memory.stat` values are bytes; `workingset_refault_*`, `pgfault` and `thp_fault_alloc` are event counts.
- There is no swap in these labs (`memory.swap.max 0`): anonymous memory cannot be evicted, only freed.
- A page is charged to the cgroup that first faulted it. Moving a process to another cgroup does not move its
  charges.

## m1: virtual memory and maps (observe, nothing broken)

Concept: `/proc/<pid>/maps` lists mappings; `smaps` adds `Size`, `Rss`, `Pss` per mapping. PSS divides each
shared page by the number of processes mapping it. USS is the private part (`smem`).

Misconceptions:

- "VSZ is how much memory it uses." VSZ counts untouched reservations too.
- "RSS is what the process costs." RSS counts shared pages in full in every process, so sums overcount.
- "`malloc` uses RAM." Usually nothing is resident until the pages are written.
- "Everything large is on the heap." Large allocations are normally separate anonymous `mmap` regions.
- "A shared region is half-sized." Its `Rss` is full in each process; only `Pss` is divided.

Ask: Which lines of `maps` have a name, and what do the names say? How could `Rss` be smaller than `Size`? What
would the program have to do for `Rss` to reach `Size`? What happens to `Pss` if the other process exits?

Evidence: the learner pastes `maps` and the two `smaps` blocks.

## m2: free is not available (page cache)

Concept: the kernel keeps file data in RAM and gives it back under pressure. VM-wide, `MemAvailable` estimates
what a new program could get. For a cgroup, compare `memory.current` with what reclaim cannot take back.
Kubernetes' working set is `current - inactive_file`, so cache read repeatedly (active list) still counts.

Misconceptions:

- "Free is available." Low `MemFree` with a large cache is normal.
- "Cache is wasted or leaked memory."
- "Drop the caches to fix it." Never: host-wide, and the next reads pay for it.
- "All `file` memory is free to reclaim." Dirty pages must be written back first; shared memory is counted in
  `file` but cannot be dropped without swap; hot pages are costly to refetch.
- "`free` inside my container shows my container."

Ask: Where do `free`'s numbers come from? Which part of `memory.current` would the kernel give back on demand?
What should your alert do when the cache is full? When anonymous memory is near the limit?

Evidence: `free -m` beside `memory.current`, `memory.max` and `memory.stat` (`anon`, `file`, `active_file`,
`inactive_file`), and the alert's output before and after. A fix must be quiet on cache and fire on anon.

## m3: overcommit and the OOM killer

Concept: allocations succeed, touching costs. When a cgroup is at `memory.max` and reclaim cannot make room, the
OOM killer picks a task inside that cgroup. Its score is resident pages + swap entries + page-table pages, plus
`oom_score_adj * limit / 1000`. The adjustment runs from -1000 (never killed) to 1000 and is inherited by
children. `/proc/<pid>/oom_score` is a rescaled view computed against VM-wide memory, not the cgroup limit: good
for seeing order, not the exact number the cgroup kill used.

Misconceptions:

- "The biggest process is always killed." The adjustment can outweigh size.
- "Overcommit means `malloc` will fail first." Usually the failure is a kill at touch time.
- "An OOM kill means the server ran out of RAM." A cgroup limit is enough.
- "Writing `/proc/<pid>/oom_score_adj` is a permanent fix." It dies with the process.
- "Raising `memory.max` is the fix."

Ask: Who was killed, and by which signal? How do you know it was the kernel? What adjustment does each service
have? What happens after the supervisor restarts a service?

Evidence: `memory.events` (`oom`, `oom_kill`), `/var/log/m3/run.log`, `dmesg` lines with "Memory cgroup out of
memory" (the log is VM-wide: match the process name and pid), each service's `oom_score_adj`,
`/etc/m3/services.conf`.

## m4: memory leak

Concept: a leak is growth that does not stop, not size. Measure resident size at two times and compute a rate.
`memory.high` throttles and reclaims above it and never OOM-kills; `memory.max` is the hard wall. With no swap,
anonymous memory cannot be reclaimed, so above `memory.high` the process just slows sharply.

Misconceptions:

- "The biggest process leaks." A stable large process is not a leak.
- "One reading is enough."
- "A limit fixes the leak." It contains it; the code still needs fixing.
- "`memory.high` and `memory.max` do the same thing."
- "Kill it and it is solved." It comes back and grows again.

Ask: Which process is bigger now, and which will be bigger in ten minutes? What rate, in what units? What happens
to the rest of the node when this cgroup hits its limit? What if `memory.max` is set below current usage?
(Reclaim, then an OOM kill if nothing can be reclaimed; the supervisor restarts it.)

Evidence: two `VmRSS` readings with times (`/proc/<pid>/status`, `pidstat -r`, `smaps_rollup`),
`/proc/<pid>/cgroup`, that cgroup's `memory.max`, `memory.high` and `memory.events`.

## m5: swap and thrashing

Concept: thrashing is evicting pages that are needed again at once. Signs: refaults
(`workingset_refault_file`), stalls (PSI). Throughput may still look normal on a fast disk. PSI `some` is the share of time at least one task was
stalled on memory; `full` is the share when all non-idle tasks were stalled together. `avg10`, `avg60` and
`avg300` are percentages; `total` is microseconds, so compare two readings. Swap would let the kernel push out
idle anonymous pages; without it they are pinned and only file pages can go. `vm.swappiness` only balances anon
against file reclaim, and is host-wide.

Misconceptions:

- "Swap is bad." Swapping out idle pages helps; constant swap-in and swap-out is the harm.
- "Thrashing needs swap." File pages can thrash without any.
- "The biggest RSS is the hog." Here compare `RssAnon` with `RssFile` in `/proc/<pid>/status`.
- "Low CPU means the machine is fine." Stalled tasks wait for I/O.
- "Moving the hog to another cgroup frees its memory." Charges stay where the page was first faulted.

Ask: Which cgroup is stalling? Which of its pages can the kernel evict? How large is the data the db reads at
random, and how much cache is left for it? Is `total=` still growing?

Evidence: two `memory.pressure` readings, `memory.stat` (`anon`, `file`, `workingset_refault_file`),
`cgroup.procs`, each process's `status`. After a fix the cache refills: give it a minute or two.

## m6: cgroup v2 memory limits

Concept: size from the peak plus headroom. `memory.max` kills inside the group; `memory.high` brakes first;
`memory.low` and `memory.min` protect memory from reclaim; `memory.peak` is the high-water mark;
`memory.events` counts `low`, `high`, `max`, `oom`, `oom_kill`. A supervisor turns an OOM kill into a restart
loop. Kubernetes memory limit and systemd `MemoryMax=` map to `memory.max`; `MemoryHigh=` to `memory.high`.

Misconceptions:

- "More `memory.max` always fixes it." Not for a leak, and it takes memory from neighbours.
- "The peak I see under a tight limit is the need." The limit caps the peak.
- "Average usage is the right size."
- "`memory.current` near the limit is always a problem." Cache fills it normally.
- "Restarts mean an application bug."

Ask: What kills the job, and how often? How would you find the need without the wall in the way? Where do the
brake and the wall go relative to the peak? What would `high` below the peak do to job time?

Evidence: `memory.events` before and after, `memory.peak` with the limit temporarily raised, `/run/m6/jobs`
twice. Resetting `memory.peak` by writing to it only affects reads through the same open file, so a separate
`cat` still shows the old high-water mark. The check needs a full 60 s of clean history after the fix.

## m7: huge pages and the TLB

Concept: one 2 MiB page replaces 512 faults of 4 KiB and needs one TLB entry instead of 512. THP modes
(`/sys/kernel/mm/transparent_hugepage/enabled`, bracketed): `always`, `madvise` (only regions that ask with
`madvise(MADV_HUGEPAGE)`), `never`. Evidence of use: `VmFlags` has `hg` (asked) and `AnonHugePages` is not 0
(got). TLB misses cannot be counted here (no PMU); page faults are the measured proxy. hugetlbfs is different:
reserved in advance, not swappable.

Misconceptions:

- "THP always helps." Sparse use wastes memory, and compaction can stall; some databases advise turning it off.
- "Turn it on system-wide." Not here: the setting belongs to every lab on the VM.
- "Huge pages make memory access free of faults." Each new mapping still faults, just far less often.
- "`hg` means huge pages were used." It only means the region asked.
- "Editing the config is enough." The process reads it at start.

Ask: How many 4 KiB pages are in the arena, and how many 2 MiB ones? Under `madvise`, who has to ask? What would
you measure before and after?

Evidence: the mode file, the arena's `smaps` block (`Size`, `AnonHugePages`, `VmFlags`), fault counts over time
(`/proc/<pid>/stat` field 10, or `perf stat -e page-faults -p <pid>`), `/etc/m7/db.conf`.

## m8: incident

Do not name the faults. Ask for symptoms, then the file that would confirm each: per-child `memory.events`,
`memory.pressure`, `memory.stat`; `ps` twice; `/var/log/m3/run.log`; `/run/m8/slo`, whose reason tokens say why a
second was bad:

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

Misconceptions:

- "One fix will clear everything."
- "Restart the services." The cascade repeats.
- "Stop the backup." It must keep running; limit it, or protect the database.
- "The process that was killed is the one at fault."
- "The check still fails, so my fix is wrong." The SLO looks at the last 300 s, so old bad seconds take time to
  age out.

Ask: Who grows? Who stalls, and whose pages fill the cache? Who was killed, and was that the right one? Which fix
stops the damage soonest? How will you know the service is healthy, not just quiet?

## Working with checks

- A check prints one `key=value` line. `NA` means there is no data: ask what should have produced it (a process
  not running, a window not full, no OOM in the wait).
- Checks read the node's cgroups and processes, not VM-wide counters.
- Results files are `key=value` lines and are lost at lab stop. PIDs, addresses and sizes change on every start
  and reset, so an old file no longer matches.
- If a learner breaks the lab (kills something that does not restart), offer `reset_lab` and say their changes
  will be discarded.
