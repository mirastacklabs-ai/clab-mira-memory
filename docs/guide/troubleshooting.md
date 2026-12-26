# Troubleshooting

First: `mira lab status`, and on Linux `mira doctor`. `mira doctor` checks a Linux machine; on a macOS host it reports
the operating system as unsupported, which is expected.

## The lab will not start

| Message or symptom | Do this |
|---|---|
| Docker cannot be reached | macOS: `mira vm status`, then `mira vm up`. Linux: check that the Docker service runs |
| `a lab ... is already active` | `mira lab stop` |
| a containerlab lab with that name already exists | a leftover container: remove it with `docker rm -f` (on another context than your current one, add `--context <that context>`) |
| the image cannot be pulled | check your network and that the VM can reach `ghcr.io` |
| `no active lab in this docker context` | you are on another context than the one you started in: check `--context` and `MIRA_DOCKER_CONTEXT` |
| the course needs a newer core | `mira version`: you need v0.3.0 or newer |

If a lab is stuck and `stop` fails, `mira lab stop --force` clears its state.

## The lab is not ready in time

`start` waits until the lab's starting state is in place. On a slow or busy machine it can time out. Look with
`mira lab status`, then `mira lab reset`. Close other containers that use much CPU or memory.

M7 needs Transparent Huge Pages to be available. On the machine that runs Docker:

```sh
cat /sys/kernel/mm/transparent_hugepage/enabled
```

The bracketed word is the mode. With `[never]`, M7 cannot become ready. This setting affects the whole machine, so
the course never changes it; the lab VM from `mira vm up` is the simplest way to get a suitable kernel.

## A check shows NA or "could not run"

`NA` means the check could not measure: a process it needs is not running, or it has not collected enough data.

- Is the lab's workload still running? `ps -e -o pid,rss,comm`. Stopping it is never the fix.
- Some checks need a time window: wait a few minutes after your change and check again.
- If you changed more than you meant to, `mira lab reset`.

## A check fails although your answer looks right

Sizes, addresses and pids change at every start or restart. Read them again and rewrite the file in `/root/results`.
Keep the `key=value` format of the lab's README.

## My machine has swap

That is fine. Lab cgroups set `memory.swap.max` to 0, so they do not use it. Keep it that way.

## The Colima VM runs short of memory

Each lab node is capped at 1 GiB, and the `mira-lab` VM has 8 GiB. If the VM is short of memory, stop other
containers or other VMs on your Mac. `mira vm up` raises the VM's memory only when a course asks for more. If it asks
for a change, stop your lab, run `mira vm down`, then `mira vm up`.

## The tutor does not answer or talks about another course

Run `mira course use memory` and restart your MCP client. Check that the client's `mira` is the one you installed.
See [the AI tutor](ai-tutor.md).
