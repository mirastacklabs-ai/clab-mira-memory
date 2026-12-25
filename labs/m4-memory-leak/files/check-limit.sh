#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-limit: every api process is in app/api, held under a limit, and the service still serves.
# shellcheck source=/dev/null
. /opt/lab/common.sh
stats=/run/m4/api.stats

held() {
	for p in $(pgrep -x m4-api); do
		c=$(cgof "$p")
		[ -n "$c" ] || continue
		# m4-run restarts into app/api: a child cgroup would block the next start
		if [ "$c" != /app/api ]; then
			echo "pid $p is in $c, not in /app/api" >&2
			return 1
		fi
		l=$(lim "$c")
		if [ -z "$l" ] || [ "$l" -gt 268435456 ] || [ "$l" -lt 67108864 ]; then
			echo "pid $p in $c needs a limit between 64 and 256 MiB" >&2
			return 1
		fi
	done
}
# the live api pid, waiting up to 3 s for a restart
livepid() {
	for _ in 1 2 3 4 5 6; do
		p=$(apipid)
		[ -z "$p" ] || break
		sleep 0.5
	done
	echo "$p"
}
# pid, requests served, time of the last report, write calls made
sample() {
	p=$(livepid)
	[ -n "$p" ] || { echo "0 0 0 0"; return 0; }
	r=$(sed -n 's/^requests=\([0-9]*\) .*/\1/p' $stats 2>/dev/null)
	t=$(sed -n 's/.* ts=\([0-9]*\)$/\1/p' $stats 2>/dev/null)
	w=$(awk '$1 == "syscw:" {print $2}' "/proc/$p/io" 2>/dev/null)
	echo "$p ${r:-0} ${t:-0} ${w:-0}"
}
# the service answered between samples $1 and $2; after a restart only the report time is comparable
advanced() {
	# shellcheck disable=SC2086
	set -- $1 $2
	[ "$5" != 0 ] && [ "$7" -gt "$3" ] || return 1
	if [ "$5" = "$1" ]; then [ "$6" -gt "$2" ] && [ "$8" -gt "$4" ]; else [ "$8" -gt 0 ]; fi
}

ok=0
pid=$(livepid)
if [ -z "$pid" ] || [ -z "$(conf "$pid")" ]; then
	echo "m4-api is not running under m4-run as the lab starts it" >&2
elif held; then
	base=$(sample)
	i=0
	while [ "$i" -lt 12 ]; do
		sleep 0.5
		now=$(sample)
		# no api after sample()'s 3 s wait: give up, to stay under 20 s
		case "$now" in "0 "*) break ;; esac
		if advanced "$base" "$now"; then ok=1; break; fi
		i=$((i + 1))
	done
	[ "$ok" = 1 ] || echo "the api is not serving: no new report within 6 s" >&2
	if [ "$ok" = 1 ] && ! held; then ok=0; fi
fi
printf 'limit_ok=%s' "$ok"
