#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
log=/var/log/m3/run.log
svc=/sys/fs/cgroup/svc

kills() { awk '$1 == "oom_kill" { print $2 }' $svc/memory.events; }
ops() { sed -n 's/^ops=\([0-9]*\) .*/\1/p' /run/m3/db.stats 2>/dev/null; }
killed() { grep -cE " exit name=$1 pid=[0-9]+ status=[0-9]+ signal=9\$" $log 2>/dev/null; }

pid=
i=0
while [ "$i" -lt 3 ]; do
	pid=$(pgrep -o -x m3-db) && [ -s /run/m3/db.stats ] && break
	i=$((i + 1))
	sleep 1
done

k0=$(kills)
o0=$(ops)
db0=$(killed m3-db)
batch0=$(killed m3-batch)

rose=0
i=0
while [ "$i" -lt 13 ]; do
	sleep 1
	if [ "$(kills)" -gt "$k0" ]; then
		rose=1
		break
	fi
	i=$((i + 1))
done
if [ "$rose" -ne 1 ]; then
	echo "no OOM kill in svc while watching" >&2
	printf 'survive=NA'
	exit 0
fi
sleep 3

ok=0
o1=$(ops)
if [ -z "$pid" ] || [ "$(pgrep -x m3-db)" != "$pid" ] || [ "$(killed m3-db)" -ne "$db0" ]; then
	echo "m3-db did not survive the OOM kill" >&2
elif [ "$(readlink "/proc/$pid/exe")" != /usr/local/bin/m3-db ] || [ "$(cat "/proc/$pid/cgroup")" != 0::/svc ]; then
	echo "pid $pid is not the m3-db service in svc" >&2
elif [ "$(awk '$1 == "VmRSS:" { print $2 }' "/proc/$pid/status")" -lt 102400 ]; then
	echo "m3-db no longer holds its data" >&2
elif [ -z "$o1" ] || [ "$o1" -le "${o0:-0}" ]; then
	echo "m3-db is alive but its ops counter does not advance" >&2
elif [ "$(killed m3-batch)" -le "$batch0" ]; then
	echo "the batch job was not the one the kernel killed" >&2
else
	ok=1
fi
printf 'survive=%s' "$ok"
