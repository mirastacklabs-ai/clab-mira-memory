#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-faults: page faults of the database per query, measured over at least 4 s.
# shellcheck source=/dev/null
. /opt/lab/db.sh

na() {
	echo "$1" >&2
	printf 'faults_per_op=NA'
	exit 0
}

# minor faults, field 10 of stat (the name before it has no spaces)
minflt() {
	awk '{print $10}' "/proc/$1/stat" 2>/dev/null
}

now_cs() {
	awk '{printf "%d", $1 * 100}' /proc/uptime
}

# wait for the next update of the counter, so both ends of the window sit on one
next_ops() {
	last=$(stat_ops)
	n=0
	while [ "$n" -lt 80 ]; do
		sleep 0.05
		cur=$(stat_ops)
		if [ -n "$cur" ] && [ "$cur" != "$last" ]; then
			echo "$cur"
			return 0
		fi
		n=$((n + 1))
	done
	return 1
}

pid=$(db_pid) || na "m7-db is not running"
[ "$(conf_mb)" = "$(cat /run/m7/arena_mb 2>/dev/null)" ] || na "arena_mb is not the original value"
db_limited "$pid" || na "m7-db is not in the db cgroup with its memory limit"
o1=$(next_ops) || na "the ops counter is not advancing"
f1=$(minflt "$pid")
t1=$(now_cs)
sleep 4
o2=$(next_ops) || na "the ops counter is not advancing"
f2=$(minflt "$pid")
t2=$(now_cs)
[ "$(db_pid)" = "$pid" ] || na "m7-db changed during the measurement"
db_limited "$pid" || na "m7-db is not in the db cgroup with its memory limit"
if [ -z "$f1" ] || [ -z "$f2" ]; then na "cannot read the fault counter"; fi

ops=$((o2 - o1))
faults=$((f2 - f1))
[ "$ops" -ge 3 ] || na "fewer than 3 queries in the window"
# the database never runs more than 5 queries a second
[ "$((ops * 100))" -le "$(((t2 - t1) * 5 + 200))" ] || na "the ops counter runs faster than the database can"
[ "$faults" -ge "$ops" ] || na "queries counted without page faults"
echo "pid=$pid ops=$ops faults=$faults" >&2
printf 'faults_per_op=%s' "$((faults / ops))"
