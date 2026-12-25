# The AI tutor

`mira mcp` is a [Model Context Protocol](https://modelcontextprotocol.io) server built into `mira`. It gives your AI
client a teaching method, this course's notes, and tools that act on your running lab. The model is the one in your
client: `mira` ships none. It is optional; every lab works without it.

## Connect

The server speaks MCP over stdio. With Claude Code, as `mira` documents it:

```sh
claude mcp add mira -- mira mcp
```

For another MCP client, register a stdio server with command `mira` and argument `mcp`, following that client's own
documentation. If the client cannot find `mira`, use its full path.

`mira mcp` takes two flags:

- `--course memory`: the course to serve when no lab is running (default: the current one);
- `--context <docker context>`: where the labs run (same default as the other commands).

Each server process serves one course, chosen when it starts. If you switch course, restart the server (or your
client). `mira course use memory` makes this course the current one.

## Use it

Start a lab, or ask the tutor to. The server offers four prompts, which many clients show as commands:

| Prompt | Use it to |
|---|---|
| `start` | find out where you are and what is next |
| `stuck` | get help with a failing check, one hint at a time |
| `explain` | have a node, counter or output explained (optional `target`) |
| `quiz` | answer three questions on the current task's concepts |

## What it can do

- Read your course record, the lab's README, checks and teacher notes.
- Run the checks. Results are recorded as yours, as with `mira lab check`.
- Reveal hints. They count in the same record as `mira lab hint`.
- Start, resume, redo, reset and stop labs. Reset discards your changes.
- Run read-only commands on the node (`show`).
- Demonstrate (`apply`, `demo_fix`), when you ask. The task is then marked **assisted** and no longer counts as your
  pass. `mira course redo <task>` lets you earn it again.

## What it cannot do

`show` runs one command without a shell: no pipes, redirects or globs. In this course it admits `free`, `vmstat`,
`ps`, `pidstat`, `top -b`, a fixed list of `/proc` and cgroup files, and your `/root/results` files.

| It can read | It cannot read with `show` |
|---|---|
| `/proc/meminfo`, `/proc/vmstat`, `/proc/pressure/memory` | `/proc/<pid>/maps`, `smaps`, `smaps_rollup` |
| `/proc/<pid>/status`, `stat`, `statm`, `cgroup`, `comm` | `/proc/<pid>/oom_score`, `oom_score_adj`, `environ` |
| `memory.current`, `max`, `stat`, `events`, `pressure` | `memory.high`, `memory.peak`, `memory.low` |
| `cgroup.procs` | logs, `dmesg`, `pmap`, `smem` |

For the right-hand column, run the command yourself and paste the output into the chat. The tutor also cannot mark a
task as passed: only the checks do.

## Safety

The tutor is instructed to ask before it changes anything. That is an instruction to a model, not a lock. `apply` and
`demo_fix` run commands as root inside privileged containers on the lab VM, which can reach your home directory.
**Set your client to ask you before each tool call**, at least for those two, and read the command before you allow
it.

What you paste, and what the tools return, goes to your AI client's provider under its terms.

## Good questions to ask

| Lab | Ask |
|---|---|
| M1 | "Why is this mapping bigger than the memory it uses? Quiz me on it." |
| M2 | "Here is my `free -m` output. Which number would you watch, and why? Ask me first." |
| M3 | "How does the kernel choose a victim? Don't tell me which process it will pick." |
| M4 | "How do I tell a leak from a process that is just big?" |
| M5 | "What does this `memory.pressure` line say? What should I read next?" |
| M6 | "What is the difference between `memory.high` and `memory.max`? Check my reasoning." |
| M7 | "Why would a bigger page mean fewer faults? Let me estimate the number." |
| M8 | "Coach my triage. Ask what I have ruled out before you give a hint." |

In any lab: "I expected X and saw Y. What should I question?"
