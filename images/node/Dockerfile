# SPDX-License-Identifier: Apache-2.0
FROM debian:trixie-slim@sha256:faa19aad47c2bab02ff384beff2e98af8a452d6a089015a639b502e123d48979
# apt's package lists live on a build-time tmpfs, so they never reach a layer.
RUN --mount=type=tmpfs,target=/var/lib/apt/lists \
    apt-get update && apt-get install -y --no-install-recommends \
      procps psmisc sysstat smem strace linux-perf stress-ng gcc libc6-dev make \
      util-linux numactl tini gdb less vim-tiny file python3
LABEL org.opencontainers.image.source=https://github.com/mirastacklabs-ai/clab-mira-memory
ENTRYPOINT ["/usr/bin/tini", "--"]
CMD ["sleep", "infinity"]
