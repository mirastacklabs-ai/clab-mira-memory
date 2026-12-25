#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-diag: diag_ok=1 when the saved kill count and peak match the live app cgroup.
# shellcheck source=/dev/null
. /opt/lab/check-lib.sh
cg=/sys/fs/cgroup/app
f=/root/results/m6-diag.txt

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = $2 } END { print v }' "$f"
}

ok=0
if [ -r "$f" ] && job=$(job_mb); then
	kills=$(get oom_kills)
	peak=$(get peak_mb)
	live=$(events oom_kill)
	seen=$(cat "$cg/memory.peak")
	mib=$(((seen + 524288) / 1048576))
	if awk -v k="$kills" -v p="$peak" -v live="$live" -v job="$job" -v mib="$mib" 'BEGIN {
		if (k !~ /^[0-9]+$/ || p !~ /^[0-9]+$/) exit 1
		exit !(k + 0 >= 2 && k + 0 <= live + 0 && k + 0 >= live - 2 &&
			p + 0 >= job + 0 && p + 0 >= mib - 3 && p + 0 <= mib + 3)
	}'; then
		# a peak below one job means no job has fitted in app yet
		if [ "$seen" -ge $((job * 1048576)) ]; then
			ok=1
		else
			echo "app has not held a whole job yet: its peak is still the limit, not the need" >&2
		fi
	else
		echo "saved values do not match the live app cgroup" >&2
	fi
else
	echo "no $f, or the job settings were changed" >&2
fi
printf 'diag_ok=%s' "$ok"
