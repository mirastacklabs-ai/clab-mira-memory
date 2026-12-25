#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu

mkdir -p /root/results /etc/m3 /run/m3 /var/log/m3 /root/m3-oom-killer-src
sh /opt/lab/cg-init.sh
cp /opt/lab/src/* /root/m3-oom-killer-src/
make -C /root/m3-oom-killer-src install
install -m 755 /opt/lab/m3-run /usr/local/bin/m3-run

if [ ! -f /etc/m3/services.conf ]; then
	db_mb=$((120 + $(od -An -N2 -tu2 /dev/urandom) % 31))
	cat >/etc/m3/services.conf <<-EOT
		# name oom_score_adj cgroup [VAR=value ...]
		m3-db 500 svc DB_MB=$db_mb
		m3-cache 0 svc CACHE_MB=60
		m3-batch -900 svc BATCH_MB=220
	EOT
fi

cpu=1
[ "$(nproc)" -gt 1 ] || cpu=0
taskset -c "$cpu" setsid -f m3-run </dev/null >>/var/log/m3/m3-run.out 2>&1

mkdir -p /run/mira && touch /run/mira/ready
