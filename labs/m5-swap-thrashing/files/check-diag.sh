#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-diag: diag_ok=1 when the saved diagnosis names the stalling cgroup and the live process that pins memory there.
f=/root/results/m5-diag.txt

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = $2 } END { print v }' "$f"
}

# start time, in clock ticks since boot
started() {
	awk '{ print $22 }' "/proc/$1/stat"
}

ok=0
pid=$(pgrep -o -x m5-indexer)
db=$(pgrep -o -x m5-db)
latest=$(($(started 1) + 300 * $(getconf CLK_TCK)))
# the lab starts the indexer first
if [ -n "$pid" ] && { [ "$(started "$pid")" -gt "$latest" ] ||
	{ [ -n "$db" ] && [ "$(started "$pid")" -gt "$(started "$db")" ]; }; }; then
	echo "m5-indexer was restarted after the lab started" >&2
	pid=
fi
if [ -r "$f" ] && [ -n "$pid" ] && [ "$(awk '$1 == "RssAnon:" { print $2 }' "/proc/$pid/status")" -ge 184320 ]; then
	saved=$(get cgroup)
	# While the indexer is still in /db the saved path must be exactly that; after a move, one that ends in /db.
	if [ "$(awk -F: '$1 == 0 { print $3 }' "/proc/$pid/cgroup")" = /db ] && [ "$saved" != /db ]; then saved=; fi
	case "$saved" in
	*/db)
		if [ "$(get hog)" = m5-indexer ] && [ "$(get hog_pid)" = "$pid" ]; then ok=1; fi
		;;
	esac
	[ "$ok" = 1 ] || echo "the saved diagnosis does not match the live system" >&2
else
	echo "no $f, or no m5-indexer holding its memory" >&2
fi
printf 'diag_ok=%s' "$ok"
