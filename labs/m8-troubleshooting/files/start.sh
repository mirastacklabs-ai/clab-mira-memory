#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M8 deploy-time setup: cgroups, data files, services, monitor.
set -eu

mkdir -p /root/results /etc/m3 /var/log/m3 /var/lib/m8 /run/m3 /run/m4 /run/m5 /run/m8 /root/m8-troubleshooting-src
cp /opt/lab/src/* /root/m8-troubleshooting-src/
make -C /root/m8-troubleshooting-src install
install -m 755 /opt/lab/m3-run /usr/local/bin/m3-run
sh /opt/lab/cg-init.sh

CPU=7
[ "$(nproc)" -ge 8 ] || CPU=$(($(nproc) - 1))

# write $2 MiB of random data to $1 without leaving it in the page cache
mkfile() {
	[ "$(stat -c %s "$1" 2>/dev/null || echo 0)" -eq $(($2 * 1048576)) ] && return 0
	dd if=/dev/urandom of="$1" bs=1M count="$2" iflag=fullblock oflag=direct status=none
	dd of="$1" oflag=nocache conv=notrunc count=0 status=none
}
mkfile /var/lib/m8/data.db 288
mkfile /var/lib/m8/archive.dat 400

# The database's file has been in use for a while: read it in from the database's cgroup, several
# times over, at 16 MiB/s from the disk (the repeat reads come from the cache).
if ! pgrep -x m5-db >/dev/null; then
	# shellcheck disable=SC2016
	sh -c 'echo $$ >/sys/fs/cgroup/svc/db/cgroup.procs
		i=0
		while [ "$i" -lt 288 ]; do
			for _ in 1 2 3 4 5 6 7 8; do
				dd if="$1" of=/dev/null bs=1M skip="$i" count=16 status=none
			done
			i=$((i + 16))
			sleep 1
		done' sh /var/lib/m8/data.db
fi

if [ ! -f /etc/m3/services.conf ]; then
	leak=$((60 + $(od -An -N2 -tu2 /dev/urandom) % 31))
	cat >/etc/m3/services.conf <<-EOT
		# name oom_score_adj cgroup [VAR=value ...]
		m5-db 500 svc/db DATA=/var/lib/m8/data.db RATE=2000 STATS=/run/m5/stats
		m4-api -800 svc/api LEAK_MB_MIN=$leak STATS=/run/m4/api.stats
		m8-backup 0 svc/backup
	EOT
fi

taskset -c "$CPU" setsid -f m3-run </dev/null >>/var/log/m3/m3-run.out 2>&1
pgrep -f '^sh /opt/lab/m8-slo.sh' >/dev/null ||
	setsid -f sh /opt/lab/m8-slo.sh </dev/null >>/var/log/m8-slo.log 2>&1

mkdir -p /run/mira && touch /run/mira/ready
