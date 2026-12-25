#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-psi: the stall time of the cgroup the live m5-db is in, only while the db can run.
pid=$(pgrep -o -x m5-db)
path=
[ -z "$pid" ] || path=$(awk -F: '$1 == 0 { print $3 }' "/proc/$pid/cgroup")
state=$([ -z "$pid" ] || awk '$1 == "State:" { print $2 }' "/proc/$pid/status")
case "$state" in
R | S | D) ;;
*) path= ;;
esac
if [ -z "$path" ] || grep -qx 'frozen 1' "/sys/fs/cgroup$path/cgroup.events" 2>/dev/null; then
	echo "no running m5-db" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi
CG=/sys/fs/cgroup$path SECS=8 exec sh /opt/lab/check-psi.sh
