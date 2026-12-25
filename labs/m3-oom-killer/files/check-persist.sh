#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
conf=/etc/m3/services.conf

num() { printf '%s' "$1" | grep -qE '^[+-]?[0-9]+$'; }
conf_adj() { sed 's/#.*//' $conf | awk -v n="$1" '$1 == n { print $2; exit }'; }

pid=
i=0
while [ "$i" -lt 5 ]; do
	pid=$(pgrep -o -x m3-db) && break
	i=$((i + 1))
	sleep 1
done
live=
[ -z "$pid" ] || live=$(cat "/proc/$pid/oom_score_adj" 2>/dev/null)
db=$(conf_adj m3-db)
batch=$(conf_adj m3-batch)

ok=0
if num "$live" && num "$db" && num "$batch" && [ "$live" -le -500 ] && [ "$db" -le -500 ] && [ "$batch" -ge 0 ]; then
	ok=1
	for p in $(pgrep -x m3-batch); do
		a=$(cat "/proc/$p/oom_score_adj" 2>/dev/null) || continue
		[ "$a" -ge 0 ] || ok=0
	done
fi
[ "$ok" -eq 1 ] || echo "live m3-db adj=$live, conf m3-db adj=$db, conf m3-batch adj=$batch" >&2
printf 'persist=%s' "$ok"
