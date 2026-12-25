#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-refaults: file pages the live m5-db's cgroup reads back after evicting them, per second, over 4 s.
# shellcheck source=/dev/null
. /opt/lab/db-cg.sh

na() {
	echo "$1" >&2
	printf 'refaults_per_s=NA'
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
sleep 4
[ "$(db_cg)" = "$cg" ] || na "m5-db changed during the measurement"
sample || na "$cg/memory.stat went away"
echo "$cg: workingset_refault_file $n0 -> $n" >&2
awk -v dn=$((n - n0)) -v dw=$((wall - w0)) 'BEGIN { printf "refaults_per_s=%d", dn / (dw / 1000000000) }'
