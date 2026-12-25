#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Helpers shared by the checks.
cg=/sys/fs/cgroup

# cgroup path of pid $1
cgof() { sed -n 's/^0:://p' "/proc/$1/cgroup" 2>/dev/null; }

# smallest memory.max or memory.high (bytes) from cgroup path $1 up to /app/api; empty if none is set
lim() {
	d=$1
	best=
	while :; do
		case "$d" in /app/api | /app/api/*) ;; *) break ;; esac
		for f in memory.max memory.high; do
			v=$(cat "$cg$d/$f" 2>/dev/null)
			case "$v" in '' | max | *[!0-9]*) continue ;; esac
			if [ -z "$best" ] || [ "$v" -lt "$best" ]; then best=$v; fi
		done
		d=${d%/*}
	done
	echo "$best"
}

# the m4-api process started by m4-run
apipid() {
	for p in $(pgrep -x m4-api); do
		pp=$(awk '$1 == "PPid:" {print $2}' "/proc/$p/status" 2>/dev/null)
		[ "$(cat "/proc/$pp/comm" 2>/dev/null)" = m4-run ] && { echo "$p"; return; }
	done
}

# configured LEAK_MB_MIN of pid $1, empty outside the range the lab starts with
conf() {
	tr '\0' '\n' <"/proc/$1/environ" 2>/dev/null |
		awk -F= '$1 == "LEAK_MB_MIN" && $2 ~ /^[0-9]+$/ && $2 >= 12 && $2 <= 72 {print $2}'
}
