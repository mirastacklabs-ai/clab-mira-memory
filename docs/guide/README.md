# Linux Memory: learner guide

Eight labs on a running Linux kernel: you read the evidence, find the fault and fix it, and `mira` checks the result.

## Start here

1. [Getting started](getting-started.md): install `mira`, add the course, run your first lab.
2. [Tools](tools.md) and [concepts](concepts.md): keep them open while you work.
3. [AI tutor](ai-tutor.md): optional, a coach that looks at your running lab.

## Learning path

Take the labs in order: each one uses the tools of the ones before it.

| Lab | Level | You learn to |
|---|---|---|
| [M1: Virtual memory and maps](labs/m1.md) | L1 | read a process's address space |
| [M2: Free vs available](labs/m2.md) | L1 | tell reclaimable memory from used memory |
| [M3: Overcommit and the OOM killer](labs/m3.md) | L2 | predict and control who gets killed |
| [M4: Memory leak](labs/m4.md) | L2 | prove a leak and contain it |
| [M5: Swap and thrashing](labs/m5.md) | L3 | recognise reclaim that hurts |
| [M6: cgroup v2 memory limits](labs/m6.md) | L3 | size a limit from evidence |
| [M7: Huge pages and the TLB](labs/m7.md) | L3 | measure and reduce page faults |
| [M8: Incident](labs/m8.md) | L4 | handle several memory faults at once |

The course recommends Linux Compute first, but does not require it.

## More

- [Troubleshooting](troubleshooting.md)
- [FAQ](faq.md)
- [For instructors](instructors.md)
