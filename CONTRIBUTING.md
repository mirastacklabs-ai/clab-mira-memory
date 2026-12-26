# Contributing

The plan and the lab briefs are in `docs/plans/`. The lab contract in the plan binds every lab; `labs/m1-virtual-memory`
is the reference to copy.

## Rules

- Tools run in containers; install nothing on the host. `make dev-mira` downloads `mira` into the gitignored `.dev/`.
- Labs run on memory's own VM, docker context `colima-mira-memory` (Colima profile `mira-memory`, stock kernel 6.8);
  lint and image builds use `colima`. Never modify, start or stop another Colima profile.
- Keep at most two labs up at once. Take a VM slot before `mira lab start` or `mira lab verify` and release it afterwards:
  `sh <main checkout>/.dev/vm-slot acquire|release <lab-id>` (at most two memory labs at once).
- Every node sets `memory: 1Gb`; every lab cgroup sets `memory.max` and `memory.swap.max 0`. Never write
  `/proc/sys/vm/*`, `/sys/kernel/mm/*` or `drop_caches`.
- Stage files by name and sign off commits (`git commit -s`).
- Shared files (`images/`, `Makefile`, `course.yaml`, `.github/`, root docs) change through the course controller.
- `make lint` must be clean. `make help` lists the targets.

## Dev loop

```sh
# controller, once per Dockerfile change:
make image image-smoke

# author, in their own worktree:
git -C <main checkout> worktree add <main checkout>-wt/<lab> -b lab/<lab> y0-y4
cd <main checkout>-wt/<lab>
make dev-mira
export MIRA_LAB_HOME="$PWD/.dev/home" MIRA_DOCKER_CONTEXT=colima-mira-memory
.dev/mira course add ./                        # again after every edit, with the lab stopped
sh <main checkout>/.dev/vm-slot acquire <lab-id>
.dev/mira lab start memory/<alias>
.dev/mira lab check                            # must fail
.dev/mira lab solution --apply --yes
.dev/mira lab check                            # must pass
.dev/mira lab stop
.dev/mira lab verify memory/<alias> --verbose > .dev/verify.log 2>&1
sh <main checkout>/.dev/vm-slot release <lab-id>
```

Never pass `--name` to `mira lab start`: the default name keeps containers unique per lab.

## Things that bite

- `expect.regex` sees the raw stdout. A trailing newline defeats `$`, so print an anchored value with
  `printf 'key=%s' "$v"`, not `echo`.
- Files are installed without the exec bit: run scripts as `sh /opt/lab/x.sh`, or `install -m 755` them in `start.sh`.
- Every topology sets `topology.defaults.kind: linux`. Telemetry comes from course.yaml; develop with `lab start --no-telemetry`.
- A node shares the VM's kernel: `/proc/meminfo` and `/proc/pressure` are VM-wide, so checks never read them.
