#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# Helpers shared by the monitor and the checks.
cg=/sys/fs/cgroup
conffile=/etc/m3/services.conf

# cgroup path of pid $1
cgof() { sed -n 's/^0:://p' "/proc/$1/cgroup" 2>/dev/null; }

# pid of the service $1 as the supervisor runs it; empty if there is none
svcpid() {
	for p in $(pgrep -x "$1"); do
		e=$(readlink "/proc/$p/exe" 2>/dev/null)
		[ "${e% (deleted)}" = "/usr/local/bin/$1" ] || continue
		pp=$(awk '$1 == "PPid:" { print $2 }' "/proc/$p/status" 2>/dev/null)
		[ "$(cat "/proc/$pp/comm" 2>/dev/null)" = m3-run ] && { echo "$p"; return 0; }
	done
	return 1
}

# the same, waiting up to 4 s for a restart
waitpid_of() {
	for _ in 1 2 3 4 5 6 7 8; do
		svcpid "$1" && return 0
		sleep 0.5
	done
	return 1
}

# true when pid $1 can run: not stopped, not dead, its cgroup not frozen
runnable() {
	case "$(awk '$1 == "State:" { print $2 }' "/proc/$1/status" 2>/dev/null)" in
	R | S | D) ;;
	*) return 1 ;;
	esac
	! grep -qx 'frozen 1' "$cg$(cgof "$1")/cgroup.events" 2>/dev/null
}

# value of variable $2 in the environment of pid $1
envof() { tr '\0' '\n' <"/proc/$1/environ" 2>/dev/null | sed -n "s/^$2=//p"; }

# oom_score_adj of service $1 in the supervisor's conf
conf_adj() { sed 's/#.*//' $conffile 2>/dev/null | awk -v n="$1" '$1 == n { print $2; exit }'; }

# svc still has its limit
svc_capped() {
	v=$(cat $cg/svc/memory.max 2>/dev/null)
	case "$v" in '' | *[!0-9]*) return 1 ;; esac
	[ "$v" -le 671088640 ]
}

# the database pid $1 still does the whole job: same file, same size, same rate
db_whole() {
	[ "$(envof "$1" DATA)" = /var/lib/m8/data.db ] && [ "$(envof "$1" RATE)" = 2000 ] &&
		[ "$(stat -c %s /var/lib/m8/data.db 2>/dev/null || echo 0)" -ge 301989888 ]
}

# the configured leak rate of api pid $1, empty outside the range the lab starts with
leak_conf() {
	v=$(envof "$1" LEAK_MB_MIN)
	case "$v" in '' | *[!0-9]*) return 1 ;; esac
	[ "$v" -ge 45 ] && [ "$v" -le 110 ] && echo "$v"
}

# smallest memory.max or memory.high (bytes) from cgroup path $1 up to /svc/api; empty if none is set
lim() {
	d=$1
	best=
	while :; do
		case "$d" in /svc/api | /svc/api/*) ;; *) break ;; esac
		for f in memory.max memory.high; do
			v=$(cat "$cg$d/$f" 2>/dev/null)
			case "$v" in '' | *[!0-9]*) continue ;; esac
			if [ -z "$best" ] || [ "$v" -lt "$best" ]; then best=$v; fi
		done
		d=${d%/*}
	done
	echo "$best"
}

# the cgroup path $1 is held under a limit of 32 to 256 MiB (the monitor and check-leak.sh)
api_capped() {
	l=$(lim "$1")
	[ -n "$l" ] && [ "$l" -ge 33554432 ] && [ "$l" -le 268435456 ]
}

# true when file $1 holds a number of at most $2 bytes
atmost() {
	v=$(cat "$1" 2>/dev/null)
	case "$v" in '' | *[!0-9]*) return 1 ;; esac
	[ "$v" -le "$2" ]
}

# one of the two stall remedies is in place: the backup is capped at 96 MiB, anywhere from its cgroup $1 up to
# /svc/backup, or the database's working set of 320 MiB is protected
remedy() {
	d=${1:-/svc/backup}
	while :; do
		case "$d" in /svc/backup | /svc/backup/*) ;; *) break ;; esac
		atmost "$cg$d/memory.max" 100663296 && return 0
		atmost "$cg$d/memory.high" 100663296 && return 0
		d=${d%/*}
	done
	for f in memory.low memory.min; do
		v=$(cat "$cg/svc/db/$f" 2>/dev/null)
		[ "$v" = max ] && return 0
		[ "${v:-0}" -ge 335544320 ] && return 0
	done
	return 1
}

# value of key $1 in the file $2 of key=value lines; keys and values are case-insensitive
getkey() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = tolower($2) } END { print v }' "$2" 2>/dev/null
}
