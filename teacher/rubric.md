# Linux Memory: rubric

Each criterion scores 0 to 3. Levels are cumulative; 0 means level 1 is not met. A lab's grade is its lowest
criterion.

- Fix is covered by `mira lab check`. Explanation is graded by the instructor, spoken or in writing.
- Evidence means the files in `/root/results`. Collect them before `mira lab stop`, on the learner's Docker
  context: `docker cp clab-mira-memory-<lab-id>-node:/root/results ./<learner>-<lab-id>`.
- A task solved with `mira lab solution --apply` (or the tutor's `apply` or `demo_fix`) scores 0 for Fix.
- Do not ask for extra keys in results files.

## m1: `m1-virtual-memory`

Results: `m1-maps.txt`, `m1-rss.txt`. There is no fault: "Fix" is the measurement.

| Check | Proves |
|---|---|
| `t1-maps` | the learner read the live `maps` and picked the heap, table and big regions |
| `t2-rss` | the sizes of the big and shared regions come from the live `smaps` |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Finds heap, table and big mappings | Says which are file-backed, anonymous, private, shared | Explains permissions and why the big region has no name |
| Fix (tasks done) | `t1-maps` passes | `t2-rss` also passes | Cross-checks with `pmap -x` or `smem` |
| Explanation | Says RSS is below Size | Explains demand paging | Explains PSS = half for the shared region, and why RSS values do not add up |
| Evidence | Both files saved | Values match the live process | Keeps the `smaps` blocks used |

## m2: `m2-page-cache`

Results: `m2-diag.txt`.

| Check | Proves |
|---|---|
| `t1-diag` | the learner read `file` and `anon` of `app`, not `free` |
| `t2-alert` | the alert stays quiet on page cache and still fires on anonymous memory |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Reads `anon` and `file` of `app` | Contrasts them with `free -m` | Explains why `free` shows the VM and names the reclaimable part |
| Fix | `t2-quiet` passes | `t2-fires` also passes | Handles shared memory or dirty pages, or says why it need not here |
| Explanation | Says cache is not used-up memory | Explains reclaim and `MemAvailable` | Explains active and inactive file pages and the working-set blind spot |
| Evidence | `m2-diag.txt` saved | Alert line before and after | Shows both the quiet and the firing case |

## m3: `m3-oom-killer`

Results: `m3-oom.txt`.

| Check | Proves |
|---|---|
| `t1-diag` | the victim and the protected service were identified from what happened |
| `t2-survive` | under a real OOM kill the batch job dies and the database keeps working |
| `t2-persist` | the protection is live and survives a restart |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Names the victim | Proves it with `memory.events` and `run.log` or `dmesg` | Explains the choice from resident size and `oom_score_adj` |
| Fix | `t2-survive` passes | `t2-persist` also passes | Says how to persist it in production (`OOMScoreAdjust=`) |
| Explanation | Says the limit was reached | Explains overcommit and cgroup versus global OOM | Explains the scoring formula and `memory.oom.group` |
| Evidence | `m3-oom.txt` saved | Pid matches a logged kill | Records scores before and after |

## m4: `m4-memory-leak`

Results: `m4-leak.txt`.

| Check | Proves |
|---|---|
| `t1-leak` | the growing process was found and its rate measured |
| `t2-limit` | the leak is contained in its own cgroup and the service still answers |
| `t2-worker` | the healthy neighbour was not harmed |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Picks the growing process | Gives a rate from two timed readings | Says why the larger worker is not the leak |
| Fix | `t2-limit` passes | `t2-worker` also passes | Uses both `memory.high` and `memory.max` with a reason |
| Explanation | Says the limit protects the node | Contrasts `high` (throttle) with `max` (kill) | Says containment is not a fix and how the bug would be found |
| Evidence | `m4-leak.txt` saved | Shows the two readings | Shows `memory.events` after the limit |

## m5: `m5-swap-thrashing`

Results: `m5-diag.txt`.

| Check | Proves |
|---|---|
| `t1-diag` | the stalling cgroup and the process pinning its memory were found |
| `t2-psi` | the database hardly loses time to memory stalls (at most 4 ms/s) and no longer thrashes |
| `t2-refaults` | evicted file pages are no longer read back (at most 100 a second) |
| `t2-work` | nothing was stopped, shrunk or unlimited to get there |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Names the stalling cgroup and hog | Shows refaults and PSI | Explains why the hog's memory cannot be evicted |
| Fix | `t2-psi` passes | `t2-work` also passes | Verifies throughput recovers and says why moving the hog alone does not |
| Explanation | Says the db lacked cache | Explains thrashing and `some` versus `full` | Explains what swap and swappiness would change |
| Evidence | `m5-diag.txt` saved | `total=` before and after | Adds `memory.stat` refault counts |

## m6: `m6-cgroup-limits`

Results: `m6-diag.txt`.

| Check | Proves |
|---|---|
| `t1-diag` | the kill count and one job's peak were measured |
| `t2-nokill` | no OOM kill for a full minute |
| `t2-jobs` | the service does work again (at least 6 jobs in 60 s) |
| `t2-limits` | `memory.max` and `memory.high` fit the job with headroom |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Sees the kill-restart loop | Measures the peak with the limit raised | Says why the peak under the old limit misleads |
| Fix | `t2-nokill` and `t2-jobs` pass | `t2-limits` also passes | Justifies the headroom chosen |
| Explanation | Says the limit was too small | Explains `high` versus `max` | Maps them to Kubernetes or systemd and mentions `low`/`min` |
| Evidence | `m6-diag.txt` saved | `memory.events` before and after | Records job rate after the fix |

## m7: `m7-hugepages`

Results: `m7-diag.txt`.

| Check | Proves |
|---|---|
| `t1-diag` | the THP mode and arena size were read from the live system |
| `t2-faults` | the database takes at most 2000 faults per query |
| `t2-thp` | the faults fell because the program asked for huge pages, at the same arena size |

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Reads the THP mode and arena size | Counts faults per query | Predicts the count from the page arithmetic |
| Fix | `t2-faults` passes | `t2-thp` also passes | Changes only the app, keeps the arena size |
| Explanation | Says bigger pages mean fewer faults | Explains the TLB and `madvise` mode | Gives the costs of THP and when hugetlbfs fits |
| Evidence | `m7-diag.txt` saved | Fault rate before and after | `AnonHugePages` and `VmFlags` shown |

## m8: `m8-troubleshooting`

Checks: `t1-leak`, `t2-stall`, `t2-backup`, `t3-victim`, `t4-slo`, `t4-report`. Results: `m8-report.txt`.

| Criterion | 1 | 2 | 3 |
|---|---|---|---|
| Diagnosis | Finds two of the three faults | Finds all three with a file as proof for each | Explains how they cascade and the order of attack |
| Fix | `t1-leak`, `t2-stall`, `t2-backup` pass | `t3-victim` also passes, persistently | `t4-slo` holds; no service stopped |
| Explanation | Names the faults | Gives each mechanism | Adds prevention or alerting for each |
| Evidence | `m8-report.txt` saved | `t4-report` passes | Shows SLO tokens before and after |
