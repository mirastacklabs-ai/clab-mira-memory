# Linux Memory: slide outline

Speaker notes are the blockquotes. In M1 to M7 show slides 1 and 2 before the lab and the rest in the debrief:
they give the answer away. In M8 show only slide 1 before the lab.

## Intro

### 1. What this course is

- Eight labs: M1 to M8
- Each lab: one node, real processes, a fault or an observation
- You collect evidence in `/root/results`
- Diagnose first, change second
- Every check reads the live system, so copied answers fail

> Set the rule early: show me the file and the number before you change anything.

### 2. Real and modelled

- Real: kernel, page tables, page cache, OOM killer, cgroup v2, PSI, THP
- No swap device in these labs
- Services are small stand-in programs; sizes are scaled down
- All containers share one VM kernel
- `free` and `/proc/meminfo` show the VM, not your node

> This is why nobody writes `/proc/sys/vm` or `/sys/kernel/mm`: the neighbours use the same kernel.

### 3. Where to look

- Process: `/proc/<pid>/status`, `maps`, `smaps`
- Group: `memory.current`, `memory.max`, `memory.stat`
- Trouble: `memory.events`, `memory.pressure`
- VM-wide: `free -m`, `/proc/meminfo`, `vmstat`
- Ask first: whose numbers are these, the VM's or my cgroup's?

> Come back to this slide at the start of every module.

## M1: Virtual memory and maps

### 1. Promise and reality

- Each process has its own virtual address space, cut into 4 KiB pages
- A mapping is a promise of addresses
- A physical page arrives on first touch: demand paging
- VSZ counts promises; RSS counts resident pages

> Ask: if a program reserves a large buffer and writes one byte, what grows?

### 2. The /proc view

- `maps`: range, permissions, backing file
- `rw-p` private, `rw-s` shared
- `[heap]`, `[stack]`, a file name, or no name (anonymous)
- `smaps` adds `Size`, `Rss`, `Pss`; `smaps_rollup` sums them

> Every tool here (`pmap`, `smem`, `ps`) formats these files.

### 3. The program you will read

- `m1-mapper` maps a file, a large region, a heap and a shared region
- It forks `m1-peer`, which shares the 16 MiB region
- Sizes differ on every start
- Nothing is broken

> This is an observe lab; the skill is reading.

### 4. Reading path

- `pgrep -x m1-mapper`, then `cat /proc/<pid>/maps`
- Heap line ends `[heap]`; table line ends `table.dat`
- The big region: largest nameless `rw-p` line
- Sizes: `smaps` blocks for the big and shared regions

> Size is end minus start, in hexadecimal; `pmap` does it for you.

### 5. What you should see

- Big region: `Rss` well below `Size`, only part was written
- Shared region: `Rss` full, `Pss` about half
- File mapping: `Rss` equals `Size`, every page was read
- RSS summed over processes overcounts shared pages

> The point of PSS: it can be added up.

### 6. Takeaway

- Virtual size is not memory used
- RSS is resident, PSS is your fair share
- Anonymous and file-backed pages behave differently under pressure
- Next: what happens to all those file pages

> Bridge to M2.

## M2: Free is not available

### 1. The page cache

- The kernel keeps file data in RAM after reading or writing it
- Unused RAM is wasted RAM
- Clean cache is dropped when programs need memory
- Dirty pages are written back first

> "Linux ate my RAM" is this slide.

### 2. Two views

- `free -m`: the whole VM; read `available`, not `free`
- A cgroup: `memory.current` and `memory.stat`
- `anon`, `file`, `active_file`, `inactive_file`
- A container's `free` does not show the container

> Ask which file the alert should read and why.

### 3. The fault

- A backup job keeps reading a large archive
- The alert uses `memory.current / memory.max`
- It pages, although nothing is short of memory
- The team has learned to ignore it

> Ask what the pager should mean.

### 4. Diagnosis path

- Read the alert log, then the alert script
- Compare `memory.current` with `anon` and `file`
- Which part would the kernel give back?
- Kubernetes working set: `current - inactive_file`, active cache still counts

> Let the class find why `current - inactive_file` can still page here.

### 5. The fix

- Alert on memory that cannot be reclaimed
- Quiet with a full cache
- Firing when anonymous memory takes most of the limit
- Never drop caches to silence it

> An alert that never fires is not a fix; a check enforces that.

### 6. Takeaway

- Free is not available
- Ask what can be reclaimed, and at what price
- Know whether you read the VM or the cgroup
- Next: when nothing can be reclaimed

> Bridge to M3.

## M3: Overcommit and the OOM killer

### 1. Overcommit

- Allocations usually succeed
- Cost is paid when pages are touched
- At `memory.max`, the kernel reclaims; if it cannot, it kills
- A cgroup OOM happens even with a VM full of free RAM

> Contrast with a failed `malloc`, which learners expect.

### 2. Choosing the victim

- Score: resident + swap + page-table pages
- Plus `oom_score_adj` x limit / 1000
- `-1000` means never; `1000` means first
- The adjustment is inherited by children

> `/proc/<pid>/oom_score` is rescaled against VM memory: use it for order, not arithmetic.

### 3. The fault

- A database, a cache and a batch job share 320 MiB
- The batch job grows until the group is full
- The database is killed, again and again
- The supervisor restarts it, so it looks flaky

> Ask who the operator would blame first.

### 4. Diagnosis path

- `memory.events`: `oom`, `oom_kill`
- `/var/log/m3/run.log`: who died by signal 9
- `dmesg`: "Memory cgroup out of memory"
- `oom_score_adj` of each service, and its conf

> The kernel log is VM-wide; match names and pids.

### 5. The fix

- Protect the database, expose the batch job
- Change the config the supervisor reads, then restart the services
- A write to `/proc/<pid>/oom_score_adj` dies with the process
- Production form: systemd `OOMScoreAdjust=`

> OOM kills still happen after the fix; the victim is now the right one.

### 6. Takeaway

- The victim is chosen, and you can influence the choice
- Persist the choice
- Protection is not capacity
- Next: find the process that keeps growing

> Bridge to M4.

## M4: Memory leak

### 1. Leak or just big

- A leak is growth that does not stop
- One reading cannot tell you
- Rate: change in resident size over time
- The biggest process may be perfectly healthy

> Ask for two numbers and two times.

### 2. Measuring

- `ps -o pid,rss,comm`, twice
- `VmRSS` in `/proc/<pid>/status`
- `smaps_rollup`, `pidstat -r 1`
- MiB per minute: difference in kB x 60 / seconds / 1024

> Have someone work one example on the board with their own readings.

### 3. The fault

- An API leaks in a cgroup with `memory.max` set to `max`
- A larger worker sits beside it as a decoy
- Left alone, the leak takes the shared budget
- A supervisor would hide a crash

> Ask which one to kill, then ask why that is the wrong question.

### 4. Containment

- `memory.high`: throttle and reclaim, no kill
- `memory.max`: OOM kill inside the group
- No swap: anonymous memory cannot be reclaimed, so `high` slows it hard
- Setting `max` below current use forces a kill

> Predict `memory.events` before reading it.

### 5. The fix

- Limit the API's own cgroup, under 256 MiB
- Keep it serving
- Leave the worker alone
- File the bug: the limit is containment

> Allocation profilers find the line of code; out of scope here.

### 6. Takeaway

- Rate beats size
- Give every service a limit
- A limit turns a node problem into a service problem
- Next: slow without any kill

> Bridge to M5.

## M5: Swap and thrashing

### 1. Thrashing

- Pages are evicted and needed again at once
- The process waits on the disk instead of working
- Nothing crashes; everything is slow
- Refaults count the pages that came back

> Ask what an alert on OOM kills would see: nothing.

### 2. PSI

- `memory.pressure`: `some` and `full`
- `some`: at least one task stalled; `full`: all non-idle tasks stalled
- `avg10` is a percentage; `total` is microseconds
- Two readings of `total` give stall time per second

> PSI measures lost time, which usage numbers do not.

### 3. Swap, and its absence

- Swap lets the kernel evict idle anonymous pages
- Without swap, anonymous memory is pinned
- Then only file pages can be evicted
- `vm.swappiness` balances the two when swap exists

> Swap is host-wide; the lab has none, and nobody adds it.

### 4. The fault

- A database reads a file at random through `mmap`
- A stale indexer holds anonymous memory in the same cgroup
- The file no longer fits in what is left
- Refaults and stall time rise; throughput may still look normal

> The indexer sleeps: it uses no CPU and still causes the damage.

### 5. Diagnosis and fix

- Compare `memory.pressure` across cgroups
- `memory.stat`: `anon`, `file`, `workingset_refault_file`
- Give the working set room, keep both processes
- Moving a process does not move its charged pages

> After the fix, the cache takes a while to refill.

### 6. Takeaway

- Slow can be memory
- Watch refaults and PSI, not just usage
- The biggest RSS may be the victim
- Next: choosing the limit properly

> Bridge to M6.

## M6: cgroup v2 memory limits

### 1. The knobs

- `memory.max`: hard wall
- `memory.high`: soft brake before the wall
- `memory.low`, `memory.min`: protection from reclaim
- `memory.events`: what happened
- `memory.peak`: high-water mark

> Map to Kubernetes limits and systemd `MemoryMax=`, `MemoryHigh=`.

### 2. The fault

- A job worker under a supervisor
- The limit is smaller than one job
- Every job is killed, then restarted
- It looks like a crashing application

> Ask what the restart log says and what `memory.events` says.

### 3. Measure the need

- The peak cannot exceed the limit that kills it
- Raise the limit for a moment, let one job finish
- Read `memory.peak`
- Add headroom; do not size from an average

> Size from evidence, not from the number that looks round.

### 4. Diagnosis path

- `memory.events`: `oom_kill` rising
- `/run/m6/jobs` not advancing
- `/var/log/m6/run.log`: exits
- `memory.peak` with the limit raised

> Writing to `memory.peak` resets only that open file's view.

### 5. The fix

- `memory.max` above the peak with headroom
- `memory.high` between the peak and `memory.max`
- A full minute with no kill and jobs completing
- Unlimited is not a size

> In production the window is longer; here it is 60 s.

### 6. Takeaway

- Measure, then limit
- Brake before the wall
- Verify with events and throughput
- Next: the cost of each page

> Bridge to M7.

## M7: Huge pages and the TLB

### 1. Pages and the TLB

- Page tables translate virtual to physical
- The TLB caches translations
- 2 MiB page: one entry instead of 512
- One fault instead of 512

> TLB misses cannot be counted in this VM, so we count faults.

### 2. Transparent Huge Pages

- Modes: `always`, `madvise`, `never`
- `madvise`: only regions that ask get them
- `madvise(MADV_HUGEPAGE)` sets `hg` in `VmFlags`
- `AnonHugePages` shows what was actually granted

> The mode file is VM-wide: read it, never write it.

### 3. The fault

- A query maps an arena, writes every page, reads at random, unmaps
- The app has `hugepages=off`
- The host mode is `madvise`
- Every query faults on every 4 KiB page

> Ask the class to compute faults per query before measuring.

### 4. Diagnosis path

- `cat .../transparent_hugepage/enabled`
- Arena block in `/proc/<pid>/smaps`
- Minor faults: field 10 of `/proc/<pid>/stat`, divided by queries
- `/etc/m7/db.conf`, `m7-ctl`

> Sample `smaps` more than once: the arena comes and goes.

### 5. The fix

- Turn on the app's huge-page request
- Restart it
- Keep the arena size
- Confirm `hg`, `AnonHugePages` and the fault rate

> Changing the host mode affects every neighbour and fails the check.

### 6. The trade-off

- Sparse use of huge pages wastes memory
- Compaction can stall allocations
- Some databases advise turning THP off
- hugetlbfs: reserved in advance, not swappable

> "Always faster" is the misconception to remove.

### 7. Takeaway

- Page size is a tuning choice
- Ask per region, then measure
- Next: all of it at once

> Bridge to M8.

## M8: Incident

### 1. The ticket

- "The API box pages every few minutes; restarts did not help"
- Three services share one memory budget
- A monitor grades every second: good or bad
- Target: at least 90 % good over the last 300 s
- You write the incident report

> Before the lab show only this slide.

### 2. Triage

- Per child: `memory.events`, `memory.pressure`, `memory.stat`
- `ps` twice, to find the grower
- Supervisor log: who was killed
- `/run/m8/slo`: why each bad second was bad

> Debrief only from here on.

### 3. The three faults

- An API leaks with no limit of its own
- A backup streams a file and pushes out the database's cache
- The OOM adjustments point at the database, not the leaker
- Each makes the others worse

> Draw the cascade: leak, pressure, stalls, wrong kill, restart.

### 4. Fixes

- Contain the leak in the API's cgroup
- Cap the backup's memory, or protect the database with `memory.low`
- Make the database the last choice, persistently
- Keep all three services running

> Stopping something is not a fix.

### 5. Proving it

- Each check passes on its own evidence
- The SLO window needs time to forget bad seconds
- Partial fixes are not enough
- Report: leaker, evictor, victim, rate

> Ask what alert would have caught each fault first.

### 6. Takeaway

- Read the whole picture before changing anything
- Stop the bleeding, then repair
- Least collateral damage
- Verify against the service level, not against silence

> Close the incident only when the numbers say so.

## Wrap-up

### 1. What you can now do

- Tell virtual, resident and shared memory apart
- Read cache versus real shortage
- Explain an OOM kill and steer it
- Find a leak and contain it
- Recognise thrashing from PSI and refaults

> Ask each learner for one they will use on Monday.

### 2. Rules of thumb, and their limits

- "Free is low": look at available
- "Biggest process": look at growth
- "Swap is bad": constant swapping is bad
- "Raise the limit": measure the need first
- "Huge pages help": measure your workload

> Each of these is a misconception turned into a question.

### 3. Where next

- Production: cgroup metrics and PSI alerts
- Kubernetes requests, limits and eviction
- Allocation profilers for the leak itself
- Redo M8 without hints

> Offer a second M8 run: the rates change, the method does not.
