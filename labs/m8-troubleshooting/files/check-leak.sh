#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086,SC2015
# t1-leak: every api process is held under a limit at or below svc/api, and the service still serves.
. /opt/lab/common.sh
stats=/run/m4/api.stats

held() {
	for p in $(pgrep -x m4-api); do
		c=$(cgof "$p")
		[ -n "$c" ] || continue
		l=$(lim "$c")
		[ -n "$l" ] && [ "$l" -le 268435456 ] && [ "$l" -ge 33554432 ] || {
			echo "pid $p in $c needs a limit between 32 and 256 MiB at or below /svc/api" >&2
			return 1
		}
	done
}

# pid, requests served, time of the last report, write calls made
sample() {
	p=$(waitpid_of m4-api) || { echo "0 0 0 0"; return 0; }
	r=$(sed -n 's/^requests=\([0-9]*\) .*/\1/p' $stats 2>/dev/null)
	t=$(sed -n 's/.* ts=\([0-9]*\)$/\1/p' $stats 2>/dev/null)
	w=$(awk '$1 == "syscw:" { print $2 }' "/proc/$p/io" 2>/dev/null)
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
end=$(($(date +%s) + 15))
if ! pid=$(waitpid_of m4-api) || ! leak_conf "$pid" >/dev/null || ! runnable "$pid"; then
	echo "m4-api is not running under the supervisor as the lab starts it" >&2
elif held; then
	base=$(sample)
	# by wall time: a sample can itself wait seconds for a restart
	while [ "$(date +%s)" -lt "$end" ]; do
		sleep 0.5
		if advanced "$base" "$(sample)"; then
			ok=1
			break
		fi
	done
	[ "$ok" = 1 ] || echo "the api is not serving: no new report in time" >&2
	if [ "$ok" = 1 ] && ! held; then ok=0; fi
fi
printf 'leak_ok=%s' "$ok"
