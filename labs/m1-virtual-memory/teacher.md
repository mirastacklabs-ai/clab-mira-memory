# M1 teacher notes

## Learning goals

- Read `/proc/<pid>/maps`: range, permissions, backing file, `[heap]`, `[stack]`.
- Say why virtual size and resident size differ (demand paging).
- Tell file-backed from anonymous memory, and private from shared.
- Say what PSS adds to RSS.

## Concepts by task

- t1: address space, mappings, permissions, heap, file-backed `mmap`, anonymous `mmap`.
- t2: `Size`, `Rss`, `Pss`, demand paging, shared memory after `fork`.

## Checks

### t1-maps

Compares `heap`, `table` and `big` with the live map of `m1-mapper`. Addresses are randomised by ASLR, so another
run's answers fail. Measured on arm64 over 5 starts: `maps_ok=0` before, `maps_ok=1` after.

### t2-rss

Needs `big_size_kb` equal to the live `Size`, `big_rss_kb` and `shared_rss_kb` within 2 % of live `Rss`,
`shared_pss_kb` within 10 % of live `Pss`, `big_rss_kb` below `big_size_kb`, and `m1-peer` still running. Measured on
arm64 over 5 starts: `rss_ok=0` before, `rss_ok=1` after.

## Sim pitfalls

- `free` and `/proc/meminfo` show the whole VM, not the 1 GiB node.
- PIDs and addresses change on every start, so saved files become stale.
- Killing `m1-peer` makes the shared region private (`Pss` equals `Rss`); run `mira lab reset`.
- The kernel may split or join anonymous mappings. The program fences its big region with inaccessible pages, so it
  stays one line.

## If stuck

- Ask which lines of `maps` have a name, and what the names say.
- For the big region, ask how to get a size from `start-end` (hexadecimal subtraction, or `pmap`).
- For t2, ask what the program would need to do for `Rss` to reach `Size`.
