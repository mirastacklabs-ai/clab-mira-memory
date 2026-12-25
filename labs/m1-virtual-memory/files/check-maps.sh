#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-maps: maps_ok=1 when the saved heap, table and big ranges are lines of the
# live map of m1-mapper with the right kind.
f=/root/results/m1-maps.txt

# value of key $1 (case-insensitive, spaces ignored) in $f
get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = tolower($2) } END { print v }' "$f"
}

# the largest private anonymous rw mapping, as printed in maps
biggest() {
	awk 'NF == 5 && $2 == "rw-p" { print $1 }' "$1" | while IFS=- read -r s e; do
		echo "$((0x$e - 0x$s)) $s-$e"
	done | sort -rn | awk 'NR == 1 { print $2 }'
}

ok=0
pid=$(pgrep -o -x m1-mapper)
if [ -r "$f" ] && [ -n "$pid" ]; then
	maps=/proc/$pid/maps
	heap=$(awk '$6 == "[heap]" { print $1; exit }' "$maps")
	table=$(awk '$6 ~ /\/table\.dat$/ { print $1; exit }' "$maps")
	big=$(biggest "$maps")
	if [ -n "$heap" ] && [ -n "$table" ] && [ -n "$big" ] &&
		[ "$(get heap)" = "$heap" ] && [ "$(get table)" = "$table" ] && [ "$(get big)" = "$big" ]; then
		ok=1
	else
		echo "saved ranges do not all match the live map of pid $pid" >&2
	fi
else
	echo "no $f or no m1-mapper" >&2
fi
printf 'maps_ok=%s' "$ok"
