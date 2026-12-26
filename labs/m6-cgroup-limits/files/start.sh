#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M6 deploy-time setup: build the app, create the cgroup, start the service.
set -eu

mkdir -p /root/results /run/m6 /var/log/m6 /root/m6-cgroup-limits-src
cp /opt/lab/src/* /root/m6-cgroup-limits-src/
make -C /root/m6-cgroup-limits-src install
install -m 755 /opt/lab/m6-run /usr/local/bin/m6-run
install -m 755 /opt/lab/m6-mon.sh /usr/local/bin/m6-mon.sh

if ! pgrep -x m6-run >/dev/null; then
	sh /opt/lab/cg-init.sh
	[ -s /run/m6/job_mb ] || echo $((120 + $(od -An -N2 -tu2 /dev/urandom) % 31)) >/run/m6/job_mb
	JOB_MB=$(cat /run/m6/job_mb)
	export JOB_MB
	sh -c 'echo $$ >/sys/fs/cgroup/app/cgroup.procs && exec setsid -f m6-run </dev/null >>/var/log/m6/run.log 2>&1'
fi
pgrep -f m6-mon.sh >/dev/null || setsid -f m6-mon.sh </dev/null >>/var/log/m6/mon.err 2>&1

mkdir -p /run/mira && touch /run/mira/ready
