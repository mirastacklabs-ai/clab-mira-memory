#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t1-leak: the saved pid and rate match the live api.
# shellcheck source=/dev/null
. /opt/lab/common.sh
f=/root/results/m4-leak.txt

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = $2 } END { print v }' "$f" 2>/dev/null
}
rss() { awk '$1 == "Rss:" {print $2}' "/proc/$1/smaps_rollup" 2>/dev/null; }
up() { awk '{print $1}' /proc/uptime; }

pid=$(apipid)
[ -n "$pid" ] || { echo "m4-api is not running under m4-run" >&2; printf 'leak_ok=NA'; exit 0; }
a=$(rss "$pid")
t0=$(up)
sleep 6
b=$(rss "$pid")
t1=$(up)
if [ -z "$a" ] || [ -z "$b" ]; then echo "m4-api $pid exited during the measurement: check again" >&2; printf 'leak_ok=NA'; exit 0; fi
live=$(awk -v a="$a" -v b="$b" -v t0="$t0" -v t1="$t1" 'BEGIN {printf "%.2f", (b - a) / 1024 * 60 / (t1 - t0)}')

# a limit is being pressed against
full=0
l=$(lim "$(cgof "$pid")")
cur=$(cat "/sys/fs/cgroup$(cgof "$pid")/memory.current" 2>/dev/null)
[ -n "$l" ] && [ -n "$cur" ] && [ $((cur * 10)) -ge $((l * 9)) ] && full=1
conf=$(conf "$pid")

vpid=$(get pid)
vrate=$(get rate_mb_min)
# the previous api, if it was killed for memory, still counts as the right answer
last=$(awk '$2 == "exit" {l = $0} END {if (l ~ / status=137$/) {split(l, w, /[ =]/); print w[4]}}' /var/log/m4/run.log 2>/dev/null)

near() {
	awk -v v="$1" -v r="$2" 'BEGIN { exit !(v ~ /^[0-9]+([.][0-9]+)?$/ && r + 0 > 0 && v + 0 >= 0.8 * r && v + 0 <= 1.25 * r) }'
}

ok=0
if [ -n "$conf" ] && [ -n "$vpid" ] && { [ "$vpid" = "$pid" ] || [ "$vpid" = "$last" ]; }; then
	if near "$vrate" "$live" || { [ "$full" = 1 ] && near "$vrate" "$conf"; }; then ok=1; fi
fi
[ "$ok" = 1 ] || echo "saved pid and rate do not match the live api (is $f current?)" >&2
echo "live=$live full=$full" >&2
printf 'leak_ok=%s' "$ok"
