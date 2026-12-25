# M5 teacher notes

## Learning goals

- Recognise thrashing from refaults and memory pressure.
- Find the stalling cgroup and what holds its memory.
- Say what swap would and would not change.
- Say what happens to memory charges when a process moves to another cgroup.

## Concepts by task

- t1: PSI (`some`, `full`, `avg10`, `total`), `memory.stat` `anon`, `file`, `workingset_refault_file`, cgroup.procs.
- t2: working set, page cache, refaults, `memory.max`, pinned anonymous memory, swap, charge ownership.

## Checks

Measured on colima-mira (arm64, kernel 7.3.6, `/sys/kernel/mm/lru_gen/enabled` = `0x0001`, overlayfs, no swap).
CI (amd64 and arm64) figures, with their `lru_gen` values, are to be added from the probe run.

### t1-diag

`cgroup` ends `/db`, `hog` is `m5-indexer`, `hog_pid` is the live oldest `m5-indexer`, and that process holds at least
180 MiB of anonymous memory. Broken state: a missing or wrong file gives `diag_ok=0`; the right file gives 1.

### t2-psi

Memory stall time (`some`, `total=` delta) of the cgroup of the live `m5-db`, in ms per second over 8 s. Threshold
`<= 5`. `NA` (fails) when `m5-db` is gone, stopped or frozen.

| State | Samples | Range (ms/s) |
|---|---|---|
| Broken, start to 5 min after start, over several starts | more than 30 | 10.6 to 25.0 (usually 15 to 24) |
| Broken after moving the indexer to `batch` | 5 | 12.7 to 23.8 |
| Fixed (`db` at 512M), 0 to 50 s after the change (refilling) | one run, every 8 s | 18.1 falling to 3.5 |
| Fixed, 55 s or more after the change | more than 10 | 0.0 to 1.3 |

The worst fixed sample once the cache has refilled (1.3) times 1.5 is under 5, and the best broken sample (10.6) times
0.5 is over 5. While the cache refills a correct fix can still fail: wait a minute or two. A busy disk makes each
refault slower, so a single sample taken during the refill can jump (12.7 was seen once).

Only part of the refaults counts as stall time: the kernel counts the wait for a page it still remembers as part of the
working set (`workingset_restore_file`, about one refault in eight here). `workingset_refault_file` rises by about
1900 a second in the broken state.

### t2-work

Needs: `m5-db` and `m5-indexer` alive; the indexer in `/db` or `/batch` with at least 180 MiB of anonymous memory;
`m5-db` in `/db`, not frozen or stopped; `db` `memory.max` a number of at most 768M; `data.db` not shrunk or
hole-punched and mapped by `m5-db`; `memory.max` minus `db`'s `anon` at least the file size; three samples of
`/run/m5/stats` fresh, advancing and at least 3200 `ops_s` (80 % of the 4000 the lab asks for). Broken: 0. Fixed: 1.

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
