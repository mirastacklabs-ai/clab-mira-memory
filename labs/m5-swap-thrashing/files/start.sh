#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M5 deploy-time setup: cgroups, data file, apps.
set -eu

mkdir -p /root/results /run/m5 /var/lib/m5 /root/m5-swap-thrashing-src
cp /opt/lab/src/* /root/m5-swap-thrashing-src/
make -C /root/m5-swap-thrashing-src install

CPU=6
[ "$(nproc)" -ge 8 ] || CPU=$(($(nproc) - 1))
sh /opt/lab/cg-init.sh

data=/var/lib/m5/data.db
if ! pgrep -x m5-db >/dev/null; then
	size=$((272 + $(od -An -N2 -tu2 /dev/urandom) % 33))
	# O_DIRECT: the file reaches the disk without staying in the page cache. 16 MiB a second: the disk is shared.
	rm -f $data
	i=0
	while [ "$i" -lt "$size" ]; do
		n=$((size - i))
		[ "$n" -le 16 ] || n=16
		dd if=/dev/urandom of=$data bs=1M count="$n" seek="$i" iflag=fullblock oflag=direct conv=notrunc status=none
		i=$((i + n))
		sleep 1
	done
	# Drop whatever pages of this one file are still cached.
	dd of=$data oflag=nocache conv=notrunc count=0 status=none
fi

# run "$2..." in cgroup $1 on the lab's CPU, detached
start() {
	group=$1
	shift
	# shellcheck disable=SC2016
	setsid -f sh -c 'echo $$ >"/sys/fs/cgroup/$1/cgroup.procs" && shift && exec taskset -c "$@"' \
		sh "$group" "$CPU" "$@" </dev/null >>"/var/log/$1.log" 2>&1
}

if ! pgrep -x m5-indexer >/dev/null; then
	start db m5-indexer
	i=0
	until p=$(pgrep -o -x m5-indexer) && [ "$(awk '$1 == "RssAnon:" {print $2}' "/proc/$p/status")" -ge 196608 ]; do
		i=$((i + 1))
		[ "$i" -lt 60 ] || { echo "m5-indexer did not come up" >&2; exit 1; }
		sleep 1
	done
fi

if ! pgrep -x m5-db >/dev/null; then
	# Warm the cache from inside the db's cgroup, at 16 MiB/s.
	# shellcheck disable=SC2016
	sh -c 'echo $$ >/sys/fs/cgroup/db/cgroup.procs
		n=$(($(stat -c %s "$1") / 1048576))
		i=0
		while [ "$i" -lt "$n" ]; do
			dd if="$1" of=/dev/null bs=1M skip="$i" count=16 status=none
			i=$((i + 16))
			sleep 1
		done' sh $data
	RATE=4000 start db m5-db
fi

mkdir -p /run/mira && touch /run/mira/ready
