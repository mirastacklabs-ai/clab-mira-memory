#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-psi: the stall time of the cgroup the live m5-db is in, only while the db can run and no longer thrashes.
# The kernel counts only part of the refaults as stall time, so a thrashing db can look quiet: a reading counts only
# if the db hardly read evicted pages back in the same window (the limit of t2-refaults).
# shellcheck source=/dev/null
. /opt/lab/db-cg.sh
max_refaults=100

na() {
	echo "$1" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
}

sample() {
	n=$(awk '$1 == "workingset_refault_file" { print $2 }' "$cg/memory.stat" 2>/dev/null)
	wall=$(date +%s%N)
	[ -n "$n" ]
}

cg=$(db_cg) || na "no running m5-db"
sample || na "no workingset_refault_file in $cg/memory.stat"
n0=$n
w0=$wall
stall=$(CG=$cg SECS=8 sh /opt/lab/check-psi.sh)
[ "$(db_cg)" = "$cg" ] || na "m5-db changed during the measurement"
sample || na "$cg/memory.stat went away"
rate=$(awk -v dn=$((n - n0)) -v dw=$((wall - w0)) 'BEGIN { printf "%d", dn / (dw / 1000000000) }')
[ "$rate" -le "$max_refaults" ] ||
	na "$stall, but m5-db still reads $rate evicted pages back per second: it is still thrashing"
printf '%s' "$stall"
