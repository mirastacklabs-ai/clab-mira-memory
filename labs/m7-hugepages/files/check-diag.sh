#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-diag: diag_ok=1 when the saved THP mode and arena size match the live ones.
# shellcheck source=/dev/null
. /opt/lab/db.sh
f=/root/results/m7-diag.txt

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[][ \t\r]/, "", $2) }
		key == k { v = tolower($2) } END { print v }' "$f"
}

ok=0
if [ -r "$f" ] && pid=$(db_pid); then
	mode=$(sed -n 's/.*\[\([a-z+]*\)\].*/\1/p' /sys/kernel/mm/transparent_hugepage/enabled)
	saved_mode=$(get thp_mode)
	kb=$(get arena_kb)
	want=$(($(arena_a) * 1024))
	# live evidence: the running database really maps an arena of that size
	if [ -n "$mode" ] && [ "$saved_mode" = "$mode" ] && [ "$kb" = "$want" ] && arena_live "$pid" "$want"; then
		ok=1
	fi
	[ "$ok" = 1 ] || echo "thp_mode or arena_kb do not match the live database (pid $pid)" >&2
else
	echo "no $f, or m7-db is not running" >&2
fi
printf 'diag_ok=%s' "$ok"
