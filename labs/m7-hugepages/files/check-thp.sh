#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-thp: thp_ok=1 when the live arena, at its original size, is backed by huge pages that the program asked for.
# shellcheck source=/dev/null
. /opt/lab/db.sh

ok=0
a=$(cat /run/m7/arena_mb 2>/dev/null)
if pid=$(db_pid) && db_limited "$pid" && [ -n "$a" ] && [ "$(conf_mb)" = "$a" ]; then
	kb=$((a * 1024))
	o1=$(stat_ops)
	huge=0
	i=0
	while [ "$i" -lt 10 ] && [ "$huge" = 0 ]; do
		# flag hg, and at least 25 % of the arena in huge pages
		if arena_blocks "$pid" "$kb" | awk -v kb="$kb" '$2 == 1 && $1 * 4 >= kb { f = 1 } END { exit !f }'; then
			huge=1
		fi
		i=$((i + 1))
		sleep 0.07
	done
	i=0
	while [ "$i" -lt 60 ] && [ "$(stat_ops)" = "$o1" ]; do
		i=$((i + 1))
		sleep 0.05
	done
	o2=$(stat_ops)
	if [ "$huge" = 1 ] && [ -n "$o1" ] && [ -n "$o2" ] && [ "$o2" -gt "$o1" ] && [ "$(db_pid)" = "$pid" ]; then
		ok=1
	else
		echo "pid $pid: huge=$huge ops $o1 -> $o2" >&2
	fi
else
	echo "m7-db is not running in its cgroup, or arena_mb is not the original value" >&2
fi
printf 'thp_ok=%s' "$ok"
