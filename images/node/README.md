# Node image

`ghcr.io/mirastacklabs-ai/mira-memory-node:<course version>` is the one image every lab runs, for linux/amd64 and
linux/arm64. It holds tools only; lab apps are compiled from `labs/<id>/files/src/` when the lab starts.

| Package | Gives |
|---|---|
| procps, psmisc, sysstat | `ps`, `free`, `vmstat`, `pmap`, `pgrep`, `killall`, `pidstat`, `sar` |
| smem | per-process USS, PSS and RSS |
| strace, linux-perf, gdb | `strace`, `perf`, `gdb` |
| stress-ng | memory load generators |
| gcc, libc6-dev, make | building the lab apps |
| util-linux, numactl | `taskset`, `setsid`, `prlimit`, `unshare`, `numactl` |
| python3 | `smem` needs it; small scripts |
| tini | PID 1: reaps orphans |
| less, vim-tiny (`vi`), file | editing and looking around |

## Changing the image

Only the course controller changes the Dockerfile: every lab shares it. Lab authors send the exact change to the
controller instead. After a change run `make image image-smoke`.
