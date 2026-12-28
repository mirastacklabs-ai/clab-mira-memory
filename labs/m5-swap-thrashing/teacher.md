# M5 teacher notes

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

- Recognise thrashing from refaults and memory pressure.
- Find the stalling cgroup and what holds its memory.
- Say what swap would and would not change.
- Say what happens to memory charges when a process moves to another cgroup.

## Concepts by task

- t1: PSI (`some`, `full`, `avg10`, `total`), `memory.stat` `anon`, `file`, `workingset_refault_file`, cgroup.procs.
- t2: working set, page cache, refaults, `memory.max`, pinned anonymous memory, swap, charge ownership. Two signals:
  `t2-psi` (time lost, the one to teach) and `t2-refaults` (pages read back, the one that does not depend on the
  kernel's LRU).

## Checks

Measured on colima-mira (arm64, kernel 7.3.6, `/sys/kernel/mm/lru_gen/enabled` = `0x0001`, overlayfs, no swap).
CI: see [CI ranges](#ci-ranges). While broken, `m5-db` uses
about 4 % of one CPU: it is waiting, not computing.

PSI counts only the wait for **workingset** refaults: pages the kernel still remembers as part of the working set. How
many refaults it marks that way depends on its LRU. On a classic-LRU host (MGLRU off,
`/sys/kernel/mm/lru_gen/enabled` = `0x0000`) barely any are marked, so the stall time can look quiet although the database
thrashes. `workingset_refault_file` counts every evicted page read back, so `t2-refaults` fails there all the same and
`t2-psi` gives `NA`.

### t1-diag

`cgroup` ends `/db`, `hog` is `m5-indexer`, `hog_pid` is the live oldest `m5-indexer`, and that process holds at least
180 MiB of anonymous memory. While the indexer is in `/db` the saved path must be exactly `/db`; after it has been
moved, a saved path ending in `/db` still counts. Broken (5 runs, no file): `diag_ok=0`. Fixed (5 runs, right file): 1.
A saved `/x/db` with the indexer in `/db` gives 0. An indexer started more than 300 s after
the node's PID 1, or after `m5-db`, gives 0.

### t2-psi

Memory stall time (`some`, `total=` delta) of the cgroup of the live `m5-db`, in ms per second over 8 s. Threshold
`<= 4`. `NA` (fails) when `m5-db` is gone, stopped or frozen, or while it still reads back more than 100 evicted pages
per second in the same 8 s (the limit of `t2-refaults`).

That second condition decides on kernel 6.8, the one `mira vm up` gives learners: there the broken lab stalls for only
2.4 to 6.9 ms/s, so the stall time alone could pass before any fix. If a learner asks why a low stall time shows as
`NA`, that is the lesson: little time lost is not proof that the thrashing stopped.

| State | Samples | Range (ms/s) |
|---|---|---|
| Broken, start to 5 min after start, over several starts | more than 30 | 10.6 to 25.0 (usually 15 to 24) |
| Broken, a later start | 5 | 15.3 to 62.5 |
| Fixed by the solution (cache warmed) | 5 | 0.0 |
| Broken after moving the indexer to `batch` | 5 | 12.7 to 23.8 |
| Fixed (`db` at 512M), 0 to 50 s after the change (refilling) | one run, every 8 s | 18.1 falling to 3.5 |
| Fixed, 55 s or more after the change | more than 10 | 0.0 to 1.3 |
| Kernel 6.8: broken, and after moving the indexer to `batch` | 14, over 2 starts | 2.4 to 6.9 (at 1764 to 1903 refaults/s: `NA`) |
| Kernel 6.8: fixed by the solution | 10, over 2 starts | 0.0 |

The worst fixed sample once the cache has refilled (1.3) times 1.5 is under 4. No limit on the stall time alone keeps
the margin to the broken samples of kernel 6.8, so the refault condition does: the lowest broken rate seen (579/s) is
more than five times its limit. While the cache refills a correct fix can still fail: wait a minute or two, or read the file once
from inside `db` as the solution does. A busy disk makes each refault slower, so a single sample taken during the refill
can jump (12.7 was seen once).

Only part of the refaults counts as stall time (`workingset_restore_file`, about one refault in eight on the local
host).

### t2-refaults

Growth of `workingset_refault_file` in the `memory.stat` of the live `m5-db`'s cgroup, per second over 4 s. Threshold
`<= 100`. `NA` (fails) when `m5-db` is gone, stopped or frozen.

| State | Samples | Range (refaults/s) |
|---|---|---|
| Broken (colima-mira) | 5 | 1381 to 1765 |
| Fixed by the solution | 5 | 0 |

The threshold is under a fifth of the lowest broken value (579/s, on CI) and far above the fixed one. CI values are under CI ranges.
The ready probe waits for this counter to rise.

The fixed rows above and below were measured at 512M. With the largest data file (304 MiB) 512M did not hold: up to
114 refaults/s and 10.9 ms/s after the cache had filled. The solution therefore uses 544M, which gave 0 refaults/s and
0.0 ms/s in 20 samples of 20 with that file (colima-mira).

### t2-work

Needs: `m5-db` and `m5-indexer` alive, both started within 300 s of the node's PID 1 (start time, field 22 of
`/proc/<pid>/stat`) and the indexer not after the database; `batch` `memory.max` a number of at most 160M; the indexer
in `/db` or `/batch` with at least 180 MiB of anonymous memory; `db`'s `anon` at least 180 MiB (the index is still
charged to `db`); `m5-db` in `/db`, not frozen or stopped; `db` `memory.max` a number of at most 768M; `data.db` not
shrunk or hole-punched and mapped by `m5-db`; `memory.max` minus `db`'s `anon` at least the file size; three samples
of `/run/m5/stats` fresh, advancing and at least 3200 `ops_s` (80 % of the 4000 the lab asks for). Broken (5 runs): 0.
Fixed (5 runs): 1.

Rejected: killing the indexer and restarting it in `batch` with `batch` `memory.max` raised (stalls and refaults end,
`work_ok=0`), and starting it outside the limited groups (even with `m5-db` restarted after it) and then moving it to
`batch`: its memory is then not charged to `db`.

### CI ranges

CI (GitHub runners, kernel 7.0, 4 vCPU, MGLRU on), 8 broken / 8 fixed:

| Check | Arch | Broken | Fixed |
|---|---|---|---|
| `t2-psi` (ms/s) | amd64 | 12.3 to 75.0 | 0.0 |
| `t2-psi` (ms/s) | arm64 | 11.1 to 90.6 | 0.0 |
| `t2-refaults` (/s) | amd64 | 1677 to 2035 | 0 |
| `t2-refaults` (/s) | arm64 | 1891 to 2326 | 0 |

CI again on 28 December 2026, 5 starts per architecture (25 broken and 25 fixed windows of 8 s each). Every broken
window gave `NA`, every fixed one 0.0:

| Measured by `check-stall.sh` | Arch | Broken | Fixed |
|---|---|---|---|
| stall (ms/s) | amd64 | 11.0 to 50.0 | 0.0 |
| stall (ms/s) | arm64 | 8.8 to 24.8 | 0.0 |
| refaults (/s) | amd64 | 579 to 2036 | 0 |
| refaults (/s) | arm64 | 1690 to 1933 | 0 |

## Sim pitfalls

- Moving `m5-indexer` to `batch` and doing nothing else changes nothing: its 192 MiB stay charged to `db`. This is
  the common misconception.
- After a correct fix the stalls fade over about a minute while the cache refills. `avg10` lags further.
- `ops_s` stays near the target while the database thrashes: a 4 KiB read is fast here. Stall time is the signal.
- `free` and `/proc/meminfo` show the whole VM, not the node or the cgroup.
- Reading the data file from a shell outside `db` charges those pages elsewhere. It can quiet the stalls without
  giving `db` any room, and `t2-work` does not accept that.
- A restarted database, or a smaller or rewritten data file, is not the fix. `mira lab reset` restores the start.

## If stuck

- Ask which number shows time lost, and which shows pages coming back.
- Ask which pages the kernel may take from `db` with no swap.
- Ask the learner to read and paste `memory.current` and `anon` of `db` before and after the move. The tutor's `show`
  can read the `memory.*` files with `cat /proc/*` rules, but not `smaps`.
