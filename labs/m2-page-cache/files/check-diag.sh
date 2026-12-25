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

ok=0
if [ -r "$f" ] && api_up; then
	warm
	if awk -v cache="$(get cache_mb)" -v anon="$(get anon_mb)" \
		-v file="$(stat_of file)" -v live="$(stat_of anon)" -v mib="$MIB" 'BEGIN {
			num = "^[0-9]+([.][0-9]+)?$"
			if (cache !~ num || anon !~ num) exit 1
			file /= mib; live /= mib
			c = cache - file; if (c < 0) c = -c
			a = anon - live; if (a < 0) a = -a
			exit !(file >= 300 && c <= file * 0.02 && a <= 3)
		}'; then
		ok=1
	else
		echo "saved values do not both match the live memory.stat of $app (MiB)" >&2
	fi
else
	echo "no $f" >&2
fi
printf 'diag_ok=%s' "$ok"
