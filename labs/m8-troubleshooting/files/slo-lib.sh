#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# Read the monitor's samples, only from the running monitor.
ring=/run/m8/slo
sum=/run/m8/slo.sum

field() {
	awk -v k="$1" '{ for (i = 1; i <= NF; i++) { split($i, a, "="); if (a[1] == k) print a[2] } }' "$sum" 2>/dev/null
}

# the pid named in the summary, when it is the monitor, it holds the lock and the samples are at most 5 s old
monitor() {
	p=$(field pid)
	case "$p" in '' | *[!0-9]*) return 1 ;; esac
	[ "$(tr '\0' ' ' 2>/dev/null <"/proc/$p/cmdline")" = "sh /opt/lab/m8-slo.sh " ] &&
		[ "$(readlink "/proc/$p/fd/9" 2>/dev/null)" = /run/m8/slo.lock ] &&
		[ $(($(date +%s) - $(stat -c %Y $ring))) -le 5 ] && echo "$p"
}

# share of good samples over the last 300, only from a monitor at least 300 s old whose two files agree
good_pct() {
	p=$(monitor) && [ "$(ps -o etimes= -p "$p" | tr -d ' ')" -ge 300 ] || return 1
	# the monitor may replace the two files between our reads: try again
	for _ in 1 2 3 4 5; do
		share=$(tail -n 300 $ring | awk '{ n++; g += $2 } END { if (n == 300) printf "%.1f", 100 * g / n }')
		if [ -n "$share" ] && [ "$(field window_s)" = 300 ] && [ "$(field good_pct)" = "$share" ]; then
			echo "${share%.*}"
			return 0
		fi
		sleep 0.3
	done
	return 1
}
