# clab-mira-memory

The Linux Memory course (labs m1–m8) for mira-lab-core. Plan: `docs/plans/2026-12-26-memory-y0-y4.md`.
Lab briefs: `docs/plans/labs/mN.md`. Instructor kit: `teacher/`. Template course (read-only): `../clab-mira-compute`.

## Execution standard: parallel by default (owner's rule)

- Go all in with async, parallel execution through subagents. Never run independent work one item at a time.
- Dispatch every independent task in the same turn: authors, reviewers, the answer-key sync and CI. Start a review
  the moment a branch is pushed, while CI runs.
- Pressure-sensitive lab runs (m5, m8: thrashing, PSI, SLOs) can't share one VM in parallel: the copies disturb
  each other. Measure their thresholds as ONE parallel GitHub Actions matrix on separate runners (a temporary probe
  branch with a draft PR, deleted afterwards), not as back-to-back local runs.
- When investigating a flake, run enough copies at once to catch it in one round, and make the failure path print its
  diagnosis to stdout first. Core keeps only a step's stdout in its error.
- The orchestrator only waits on work that is actually running.

## Course rules

- Core floor: `core: ">=0.3.0"` (the AI tutor: `teacher:`, `show_allowlist`, `telemetry: {exporters: [host]}` with two
  dashboards); no `vm:` block. Labs set `topology.defaults.kind: linux` and run scripts as `sh /opt/lab/x.sh` (installed files
  lose exec bits). `lab verify` never deploys telemetry; `lab start` adds Grafana and VictoriaMetrics (~365 MiB, Grafana on
  port 13000), so development runs use `lab start --no-telemetry`, and only one telemetry lab runs at a time.
- Tutor session rules live in `teacher/session-rules.md`; `make sync-rules` copies them into every lab's teacher.md.
- Node image: `ghcr.io/mirastacklabs-ai/mira-memory-node:<version>` (debian:trixie-slim, tini). Fault apps compile
  at lab start.
- Memory safety: every node sets containerlab `memory:` (at most `1Gb`); every lab cgroup sets `memory.max` and
  `memory.swap.max 0`. Never write host-wide knobs (`/proc/sys/vm/*`, `/sys/kernel/mm/*`, `drop_caches`).
- Checks read per-cgroup or per-process kernel counters (`memory.events`, `memory.pressure` totals, `memory.stat`,
  `/proc/<pid>/stat|smaps`), never VM-wide `/proc/meminfo` or sliding timing windows.
- `expect.regex` sees raw stdout, so print values with `printf 'key=%s'`.
- Every check needs live process or state evidence. A hand-written answer file alone must fail.
- Thresholds follow plan §5: threshold ≥ 1.5 × worst fixed value and ≤ 0.5 × best broken value, over at least 5
  broken and 5 fixed runs on both architectures. The last hint stops one step before the answer.
- m8 reuses m3, m4 and m5 files byte-identically: `make sync-m8`, checked by `make sync-m8-check`.
- CPU pins: m3 → CPU 4, m5 → CPU 6, m7 → CPU 5, m8 → CPU 7 (compute owns 1–3). Never run two labs that pin the same CPU at once.

## Commands (containers only; install nothing on the host)

- `make lint` runs all checks; `make dev-mira` downloads core v0.3.0 into `.dev/mira` (checksum verified).
- After every lab edit: `.dev/mira course add ./`, or verify tests the old installed copy.
- `MIRA_LAB_HOME` must be under `$HOME` (Colima mounts only `$HOME`); use `.dev/home`, never `~/.mira` or `~/.mira-lab`.
- Verify: `.dev/mira lab verify <lab-id> --course memory --context colima-mira-memory --verbose`; `--all` for the gate.
- CI: lint, then the image on amd64 and arm64, then a replay of every lab on ubuntu-24.04 and ubuntu-24.04-arm.
- `lab verify` names its containers `mira-verify-*` (`lab start` uses `clab-mira-memory-<lab>-node`) and hides
  solution stdout when the lab passes. CI steps run under `bash -e`: samplers need `set +e`.

## Lab VM (colima-mira-memory)

- Memory's own VM since 26 Dec (owner's call): profile `mira-memory`, 8 CPUs (m8 pins CPU 7), 6 GiB, no swap, stock
  Colima kernel 6.8, which is what `mira vm up` gives learners. At most 2 labs at once (`.dev/vm-slot`). Never modify, start or stop
  another Colima profile, and leave `colima-mira` (now network's) alone. `colima start` switches the global docker
  context: set it back afterwards. Stop the VM (`colima stop mira-memory`) when no memory work is running.

## Workflow

- Opus plans and reviews (qa-reviewer, read-only, P0–P3); Sonnet implements. One git worktree per lab branch.
- Merge lab branches into `y0-y4`; the PR goes to main. Squash-merge and tag only after CI is green.
- Never touch clab-mira-rdma, clab-mira-compute, other course repos, mira-lab-core (file issues only), `~/.mira`,
  `~/.mira-lab`.
- Stage files by name. Secrets go only in a gitignored `.env.local`.
