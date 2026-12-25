#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-diag: diag_ok=1 when the saved cache and anonymous sizes match app's live memory.stat.
# shellcheck source=labs/m2-page-cache/files/check-lib.sh
. /opt/lab/check-lib.sh
f=/root/results/m2-diag.txt

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = $2 } END { print v }' "$f"
}

ok=NA
if lock 10 && [ -r "$f" ] && api_up; then
	warm 9
	cache=$(get cache_mb)
	anon=$(get anon_mb)
	file=$(stat_of file)
	live=$(stat_of anon)
	if [ -z "$cache" ] || [ -z "$anon" ] || [ -z "$file" ] || [ -z "$live" ]; then
		echo "cache_mb or anon_mb is missing in $f, or memory.stat of $app cannot be read" >&2
	elif [ "$(file_mib)" -lt 300 ]; then
		echo "the page cache of app is below 300 MiB" >&2
	elif awk -v cache="$cache" -v anon="$anon" -v file="$file" -v live="$live" -v mib="$MIB" 'BEGIN {
			num = "^[0-9]+([.][0-9]+)?$"
			if (cache !~ num || anon !~ num) exit 1
			file /= mib; live /= mib
			c = cache - file; if (c < 0) c = -c
			a = anon - live; if (a < 0) a = -a
			exit !(c <= file * 0.02 && a <= 3)
		}'; then
		ok=1
	else
		ok=0
		echo "saved values do not both match the live memory.stat of $app (MiB)" >&2
	fi
else
	echo "no $f yet, or the check could not run" >&2
fi
printf 'diag_ok=%s' "$ok"
