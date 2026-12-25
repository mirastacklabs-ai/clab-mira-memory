#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
f=/root/results/m3-oom.txt
log=/var/log/m3/run.log

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = tolower($2) } END { print v }' "$f"
}

ok=0
if [ -r "$f" ] && [ -r "$log" ]; then
	pid=$(get victim_pid)
	case "$pid" in
	'' | *[!0-9]*) echo "victim_pid is not a number" >&2 ;;
	*)
		if [ "$(get victim)" = m3-db ] && [ "$(get protected)" = m3-batch ] &&
			grep -qE "^[0-9]+ exit name=m3-db pid=$pid status=[0-9]+ signal=9\$" "$log"; then
			ok=1
		else
			echo "saved answers do not all match what happened" >&2
		fi
		;;
	esac
else
	echo "no $f or no $log" >&2
fi
printf 'diag_ok=%s' "$ok"
