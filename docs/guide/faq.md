# FAQ

**Is this a simulation?** The kernel is real: paging, page cache, reclaim, PSI, cgroup v2 limits and OOM kills. The
programs are small stand-ins, sizes are scaled to fit a 1 GiB node, and long production windows are shortened.

**What is not covered by real behaviour?** There is no swap device, TLB misses cannot be counted (no hardware counters
in the VM), and NUMA is not covered. Each lab's README has a "What's real vs modelled" section.

**Can a lab crash my machine?** The node and its cgroups are memory-limited, and the labs never change host-wide
memory settings. The containers are privileged, so run them in the lab VM or on a machine meant for labs.

**Why does `free` show gigabytes when the node has 1 GiB?** Containers share the VM's kernel, and `/proc/meminfo` is
the VM's. The node's own numbers are in its cgroup files.

**Do I need the Linux Compute course?** No. It is recommended first.

**Do I need the AI tutor?** No. Hints and solutions are built into `mira`.

**Does looking at the solution count against me?** It is recorded: printing it reveals all hints, and `--apply` marks
the tasks assisted. Use `mira course redo <task>` to do a task yourself.

**Can I run two labs at once?** Not in one docker context. Stop one first.

**Why are my values different from a friend's or a video's?** They are randomised at start.

**Intel Mac or Windows?** `mira` releases are built for `linux/amd64`, `linux/arm64` and `darwin/arm64` only. On
those other machines, use a Linux machine that meets the [requirements](getting-started.md#requirements).

**Where is my progress?** In `~/.mira-lab`, or `$MIRA_LAB_HOME`. `mira course export` writes a summary.
