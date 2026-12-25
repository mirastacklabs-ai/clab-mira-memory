# clab-mira-memory — Engineering Plan

## 1. Purpose

Containerlab labs for Linux memory: virtual memory, page cache, OOM, swap,
cgroup limits and huge pages, taught by fixing faults.

## 2. Outcomes

- Read /proc/<pid>/maps, smaps and /proc/meminfo
- Explain free vs available memory and page cache behaviour
- Predict and control OOM killer decisions
- Diagnose leaks, thrashing and container OOM kills
- Configure THP/hugepages and reason about TLB cost

## 3. Real vs Modelled

| Real | Modelled / Limited |
|---|---|
| VM subsystem, page cache, OOM killer, swap, cgroup v2 memory, THP, PSI | Large memory scale (VM 6 GiB; scenarios scaled down) |
| /proc, vmstat, smem | NUMA |

Host-level OOM, swap and THP faults change the VM. Cgroup faults stay inside nodes.

## 4. Depends On

- mira-lab-core >= C2; core F6 needed for randomised leak rates
- clab-mira-compute m1 (advisory `requires`)

## 5. course.yaml

```yaml
id: memory
title: Linux Memory
requires: [compute]
vm: {profile: default, memory_gib: 6, swap_gib: 2}
teacher: teacher/instructions.md
show_allowlist: ["free -m", "vmstat 1 5", "cat /proc/*", "cat /sys/fs/cgroup/*", "ps"]
telemetry: {exporters: [host], dashboards: dashboards/}
```

## 6. Lab Catalog

| Folder | Module | Title | Level | Fault (topology `exec:`) | Key checks |
|---|---|---|---|---|---|
| m1-virtual-memory | M1 | Virtual memory & maps | L1 | none (observe) | Regions labelled in /root/results |
| m2-page-cache | M2 | Free vs available | L1 | Large file read fills cache; false alert | Alert threshold uses MemAvailable |
| m3-oom-killer | M3 | Overcommit & OOM | L2 | Wrong service killed under pressure | Critical service survives; oom_score_adj set |
| m4-memory-leak | M4 | Memory leak | L2 | Service leaks N MB/min | Leaking PID + rate saved; limit applied |
| m5-swap-thrashing | M5 | Swap & thrashing | L3 | Working set > RAM, high swappiness | PSI memory `some avg10` below threshold |
| m6-cgroup-limits | M6 | cgroup v2 limits | L3 | memory.max too low → OOM-kill loop | No kills for 5 min; memory.high set |
| m7-hugepages | M7 | Huge pages & TLB | L3 | High page-fault rate on DB-like workload | Fault rate reduced by target % |
| m8-troubleshooting | M8 | Incident: pressure cascade | L4 | Leak + cache eviction + wrong OOM victim | Stable 10 min |

## 7. Telemetry

Host exporter: meminfo, PSI memory, per-cgroup memory.current/events, swap in/out, page faults.
Dashboards: `memory-overview.json`, `node-cgroup-memory.json` (named so `memory-overview` sorts first, which the panel frames).

## 8. Milestones

| Milestone | Scope | Exit criteria |
|---|---|---|
| Y0 | Repo, course.yaml, m1, m2 | Smoke green on both arches |
| Y1 | m3, m4 | OOM outcome reproducible in CI (10/10 runs) |
| Y2 | m5, m6, m7 | PSI checks stable |
| Y3 | m8 | Solution replay passes |
| Y4 | Instructor kit | — |

## 9. Risks

| Risk | Mitigation |
|---|---|
| OOM timing non-deterministic → flaky checks | Check outcomes (service alive, PSI) with time windows, as clab-mira-rdma D39 does for liveness |
| VM memory differs per machine | course.yaml VM profile enforced by `mira doctor` |
| Host OOM in one lab affects telemetry nodes | Run telemetry with oom_score_adj -1000 |
