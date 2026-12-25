#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M4 deploy-time setup: cgroups, build, start the services.
set -eu

mkdir -p /root/results /run/m4 /var/log/m4 /root/m4-memory-leak-src
cp /opt/lab/src/* /root/m4-memory-leak-src/
make -C /root/m4-memory-leak-src install
install -m 755 /opt/lab/m4-run /usr/local/bin/m4-run

sh /opt/lab/cg-init.sh

rand() { echo $(($1 + $(od -An -N2 -tu2 /dev/urandom) % ($2 - $1 + 1))); }

if ! pgrep -x m4-worker >/dev/null; then
	WORKER_MIB=$(rand 180 220) setsid -f sh -c 'echo $$ >/sys/fs/cgroup/app/worker/cgroup.procs && echo $$ >/run/m4/worker.pid && exec m4-worker' </dev/null >>/var/log/m4/worker.log 2>&1
fi
if ! pgrep -x m4-run >/dev/null; then
	LEAK_MB_MIN=$(rand 12 72) setsid -f m4-run </dev/null >>/var/log/m4/run.err 2>&1
fi

mkdir -p /run/mira && touch /run/mira/ready
