#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Shared by the check scripts.
cg=/sys/fs/cgroup/app

# pid of a running (not stopped) m6-worker inside app; waits up to 3 s for one
worker() {
	for _ in 1 2 3 4 5 6 7 8 9 10 11 12; do
		for p in $(pgrep -x m6-worker); do
			[ "$(cat "/proc/$p/cgroup" 2>/dev/null)" = "0::/app" ] || continue
			[ "$(readlink "/proc/$p/exe")" = /usr/local/bin/m6-worker ] || continue
			case "$(awk '$1 == "State:" { print $2 }' "/proc/$p/status" 2>/dev/null)" in
			R | S | D) echo "$p"; return 0 ;;
			esac
		done
		sleep 0.25
	done
	return 1
}

# the job size in MiB; fails when the running worker was given another one
job_mb() {
	f=$(cat /run/m6/job_mb 2>/dev/null)
	case "$f" in 1[2-4][0-9] | 150) ;; *) return 1 ;; esac
	for p in $(pgrep -x m6-worker); do
		e=$(tr '\0' '\n' <"/proc/$p/environ" 2>/dev/null | sed -n 's/^JOB_MB=//p')
		[ -z "$e" ] || [ "$e" = "$f" ] || return 1
	done
	echo "$f"
}

events() {
	awk -v k="$1" '$1 == k { print $2 }' "$cg/memory.events"
}

# "<oom_kill first> <jobs first> <jobs last> <oom_kill last>" over the last 60
# lines of mon.log, which m6-mon.sh must still be writing
window() {
	log=/run/m6/mon.log
	pgrep -f '/usr/local/bin/m6-mon\.sh' >/dev/null || return 1
	[ $(($(date +%s) - $(stat -c %Y "$log" 2>/dev/null || echo 0))) -le 5 ] || return 1
	tail -n 60 "$log" | awk -v now="$(date +%s)" '
		NR == 1 { t = $1; k = $2; j = $4 }
		{ last = $1; kl = $2; jl = $4 }
		END {
			if (NR < 60 || now - last > 5 || last - t < 55 || last - t > 120) exit 1
			print k, j, jl, kl
		}'
}
