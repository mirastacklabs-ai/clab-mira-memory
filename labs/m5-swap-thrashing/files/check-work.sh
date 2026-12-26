#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-work: work_ok=1 when the two processes still do their work under real limits.
data=/var/lib/m5/data.db
stats=/run/m5/stats
rate=4000
min_bytes=$((272 * 1048576))
max_limit=$((768 * 1048576))
batch_limit=$((160 * 1048576))

fail() {
	echo "$1" >&2
	printf 'work_ok=0'
	exit 0
}

db=$(pgrep -o -x m5-db)
hog=$(pgrep -o -x m5-indexer)
{ [ -n "$db" ] && [ -n "$hog" ]; } || fail "m5-db and m5-indexer must both be running"
# start time, in clock ticks since boot
started() {
	awk '{ print $22 }' "/proc/$1/stat"
}
latest=$(($(started 1) + 300 * $(getconf CLK_TCK)))
{ [ "$(started "$db")" -le "$latest" ] && [ "$(started "$hog")" -le "$latest" ]; } ||
	fail "m5-db or m5-indexer was restarted after the lab started"
# the lab starts the indexer first
[ "$(started "$hog")" -le "$(started "$db")" ] || fail "m5-indexer was restarted after the lab started"
bmax=$(cat /sys/fs/cgroup/batch/memory.max 2>/dev/null)
case "$bmax" in
'' | max) fail "batch needs its memory.max" ;;
esac
[ "$bmax" -le "$batch_limit" ] || fail "batch memory.max=$bmax: it must not be raised above 160M"
[ -f "$data" ] || fail "no $data"
[ "$(awk '$1 == "RssAnon:" { print $2 }' "/proc/$hog/status")" -ge 184320 ] ||
	fail "m5-indexer no longer holds its index"

case "$(awk -F: '$1 == 0 { print $3 }' "/proc/$hog/cgroup")" in
/db | /batch) ;;
*) fail "m5-indexer must run in /db or /batch" ;;
esac
path=$(awk -F: '$1 == 0 { print $3 }' "/proc/$db/cgroup")
[ "$path" = /db ] || fail "m5-db is in $path, not in /db"
cg=/sys/fs/cgroup/db
grep -qx 'frozen 0' $cg/cgroup.events || fail "$cg is frozen"
max=$(cat $cg/memory.max)
{ [ "$max" != max ] && [ "$max" -le "$max_limit" ]; } || fail "db memory.max=$max: needs a real limit of at most 768M"

size=$(stat -c %s "$data")
{ [ "$size" -ge "$min_bytes" ] && [ $(($(stat -c %b "$data") * $(stat -c %B "$data"))) -ge "$min_bytes" ]; } ||
	fail "the data file has shrunk"
ino=$(stat -c %i "$data")
mapped=$(awk -v ino="$ino" '$1 ~ /^[0-9a-f]+-[0-9a-f]+$/ { on = ($5 == ino && $6 ~ /\/data\.db$/); next }
	on && $1 == "Size:" { kb += $2 } END { print kb * 1024 }' "/proc/$db/smaps")
[ "$mapped" -ge "$min_bytes" ] || fail "m5-db maps $mapped bytes of the data file"

anon=$(awk '$1 == "anon" { print $2 }' $cg/memory.stat)
[ $((max - anon)) -ge "$size" ] ||
	fail "db has room for $((max - anon)) bytes of file pages, the data file is $size"
# the indexer's memory stays charged to db when it moves; if db lacks it, it was started elsewhere
[ "$anon" -ge $((180 * 1048576)) ] || fail "the index is no longer charged to db"

prev=0
for i in 1 2 3; do
	[ "$i" = 1 ] || sleep 1.2
	read -r ops ops_s ts <<-EOT
		$(sed -n 's/^ops=\([0-9]*\) ops_s=\([0-9]*\) ts=\([0-9]*\)$/\1 \2 \3/p' $stats)
	EOT
	{ [ -n "$ts" ] && [ $(($(date +%s) - ts)) -le 5 ]; } || fail "$stats is missing or stale"
	{ [ "$ops_s" -ge $((rate * 8 / 10)) ] && [ "$ops" -gt "$prev" ]; } || fail "throughput too low: ops_s=$ops_s ops=$ops"
	prev=$ops
done
case "$(awk '$1 == "State:" { print $2 }' "/proc/$db/status")" in
R | S | D) ;;
*) fail "m5-db is stopped" ;;
esac
printf 'work_ok=1'
