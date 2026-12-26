# Brief D1: Learner documentation (`docs/guide/`)

| Field | Value |
|---|---|
| Task in plan | F9 (starts when an agent slot frees; reconciled at G1) |
| Owns | `docs/guide/` only, plus a proposed diff for the root `README.md` (send it, don't edit) |
| Worktree | `/Users/aarvee/repos/github/public/clab-mira-memory-wt/docs`, branch `lab/docs` |

## Rules for this brief

- Read the plan ([../2026-12-26-memory-y0-y4.md](../2026-12-26-memory-y0-y4.md), Global Constraints), every lab brief
  here, and the core docs READ-ONLY (`/Users/aarvee/repos/github/public/mira-lab-core` at tag v0.3.0: `README.md`,
  `docs/`, and `mira --help` from `.dev/mira` in your worktree after `make dev-mira`) for install, Colima, the panel
  and the MCP tutor setup. Never edit core.
- Edit only `docs/guide/` in your worktree. Run no labs. `make lint-md` clean. Stage by name, `git commit -s` with the
  trailer; no push; no subagents. Blocker: report and stop.
- No spoilers beyond each lab's own README: walkthroughs teach the concepts and tools, not the fix. Never claim
  fidelity the lab lacks (no swap device, no TLB counters, scaled sizes).

## Deliverables (GitHub-rendered Markdown, linked from the root README)

- `docs/guide/README.md`: index and the learning path.
- `getting-started.md`: requirements (macOS + Colima profile `mira` or Linux + Docker; cgroup v2), downloading `mira`
  v0.3.0 with checksum, `mira course add memory`, start / check / hints / solution / stop, progress, resetting.
- `ai-tutor.md`: what the tutor is (core's MCP server), connecting an MCP client (as core documents it), what it can
  and can't do (`show` allowlist, asks before `apply`), good questions to ask it per lab.
- `concepts.md`: a glossary with one-paragraph answers: pages, VSZ/RSS/PSS/USS, page cache, MemAvailable, reclaim,
  LRU, refaults, PSI, overcommit, OOM score, cgroup v2 memory files, swap and swappiness, THP vs hugetlbfs, TLB.
- `tools.md`: `free`, `vmstat`, `ps`, `pmap`, `smem`, `/proc/<pid>/{maps,smaps,smaps_rollup,status,stat}`,
  `/proc/meminfo`, `/proc/vmstat`, `/proc/pressure/memory`, the cgroup files: what each shows and its trap.
- `labs/mN.md` (8 pages): the story, what you'll learn, the tools you'll use, the questions to ask yourself, links
  to the lab README and the tutor prompts; no answers.
- `troubleshooting.md`: lab won't start, ready timeout, checks NA, a VM with swap or THP `never`, Colima memory.
- `faq.md` and `instructors.md` (points to `teacher/`).

Reply in ≤ 8 lines with commits and the proposed root-README diff path.
