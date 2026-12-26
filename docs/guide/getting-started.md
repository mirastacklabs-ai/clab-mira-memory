# Getting started

## Requirements

| | macOS | Linux |
|---|---|---|
| Machine | Apple Silicon (`mira` releases carry `darwin/arm64` only) | `amd64` or `arm64` |
| Software | [Colima](https://github.com/abiosoft/colima) and the Docker CLI | Docker Engine |
| Kernel | provided by the lab VM | 6.8 or newer, with cgroup v2 |
| Resources | the lab VM takes 4 CPUs, 8 GiB RAM, 40 GiB disk | at least 4 CPUs and 8 GiB RAM |

The course needs `mira` **v0.3.0 or newer**. You do not need to install containerlab: `mira` runs it in a container.

## 1. Install `mira`

```sh
v=0.3.0 os=darwin arch=arm64   # Linux: os=linux, arch=amd64 or arm64
base=https://github.com/mirastacklabs-ai/mira-lab-core/releases/download/v$v
curl -fLO "$base/mira_${v}_${os}_${arch}.tar.gz"
curl -fLO "$base/checksums.txt"
shasum -a 256 --ignore-missing -c checksums.txt
tar -xzf "mira_${v}_${os}_${arch}.tar.gz" mira
```

The checksum line must end in `OK`. Move `mira` to a directory on your `PATH`, then run `mira version`. The releases
also carry a cosign signature of `checksums.txt`; the
[mira-lab-core README](https://github.com/mirastacklabs-ai/mira-lab-core#install) shows how to verify it.

## 2. Add the course

```sh
mira course add memory
```

This downloads the latest release of the course. `mira course list` shows what is installed.

## 3. Create the lab VM (macOS)

```sh
mira vm up --dry-run   # show what it would do
mira vm up             # create or start the VM
mira vm status
```

The VM is a Colima profile named `mira-lab`; its docker context is `colima-mira-lab`, which `mira` then uses by
default. `mira vm` never touches your other Colima profiles. To use another context, pass `--context` or set
`MIRA_DOCKER_CONTEXT`.

On Linux, skip this step; `mira doctor` checks that your machine can run the labs.

## 4. Run your first lab

```sh
mira lab start memory/m1
```

The command prints the path of the task sheet (the lab's README). `mira lab status` shows the running containers.
The first start is slower: it pulls images.

### Open a shell on the node

Every lab has one node, called `node`. Its container is `clab-mira-memory-<lab-id>-node`; `mira lab status` names it.
After `mira vm up` you need no `--context`:

```sh
docker exec -it clab-mira-memory-m1-virtual-memory-node bash
```

If your current Docker context is not the one `mira lab status` names (you switched it, or you run the labs in your own
VM), add `--context <that context>` after `docker`.

The lab ids are `m1-virtual-memory`, `m2-page-cache`, `m3-oom-killer`, `m4-memory-leak`, `m5-swap-thrashing`,
`m6-cgroup-limits`, `m7-hugepages` and `m8-troubleshooting`. `exit` leaves the shell; the lab keeps running.

### Check your work and get help

| Command | What it does |
|---|---|
| `mira lab check` | runs the checks; `--task t1` runs one task's checks |
| `mira lab hint` | reveals the next hint for the first failing check; `--check <id>` picks one |
| `mira lab solution` | prints the worked solution; every hint then counts as revealed |
| `mira lab solution --apply` | runs the solution in the lab after asking; every task is marked assisted |
| `mira lab status` | names the lab's containers and docker context |
| `mira lab panel` | opens a local page (`http://127.0.0.1:13100`) with tasks, checks, hints and a dashboard |

### Dashboards

`mira lab start` also starts Grafana (port 13000) and VictoriaMetrics beside the lab. They need about 365 MiB of the
VM's memory. `mira lab start --no-telemetry memory/m1` skips them; checks work the same either way.

| Dashboard | File | Shows |
|---|---|---|
| Memory overview (whole VM) | `dashboards/memory-overview.json` | available memory, page cache, stalls, swap |
| Memory by cgroup (per container) | `dashboards/node-cgroup-memory.json` | each container's memory, stalls and CPU |

`mira lab panel` frames the memory overview.

### Stop

```sh
mira lab stop       # destroy the running lab
mira vm down        # macOS: stop the VM when you are done for the day
```

Only one lab runs at a time per docker context: stop it before you start another.

## Progress

| Command | What it does |
|---|---|
| `mira course` | labs done, tasks passed, hints used |
| `mira course export --output progress.md` | writes a summary (`--format json` for JSON) |
| `mira course resume [lab]` | starts a lab and replays your earlier tasks, so you land on the current one |

Progress is kept in `~/.mira-lab` (or `$MIRA_LAB_HOME`) and survives `lab stop` and course upgrades.

## Resetting

| Command | What it resets |
|---|---|
| `mira lab reset` | the running lab, back to its broken starting state; hint levels are cleared |
| `mira course redo <task>` | resets the lab, replays earlier tasks and clears that task's assisted mark |
| `mira course forget [lab]` | deletes recorded progress (asks first) |

Sizes, process ids and addresses are randomised at every start: values you saved before a reset are stale.

## Upgrading and removing

`mira course add memory` again upgrades the course and keeps progress. `mira course remove memory` uninstalls it and
keeps progress; add `--purge` to delete that too.
