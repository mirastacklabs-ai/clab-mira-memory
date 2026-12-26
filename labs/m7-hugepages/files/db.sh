# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=sh
# Shared by the checks: find the live database and its arena.

# the arena size in MiB, 96 to 160, a multiple of 2: it follows from the start time of PID 1, which nobody can change
arena_a() {
	echo $((96 + 2 * ($(awk '{print $22}' /proc/1/stat) % 33)))
}

# true when pid $1 maps an arena of $2 kB (it is unmapped for a moment between queries, so try a few times)
arena_live() {
	n=0
	while [ "$n" -lt 10 ]; do
		[ -n "$(arena_blocks "$1" "$2")" ] && return 0
		n=$((n + 1))
		sleep 0.07
	done
	return 1
}

# pid of the database if it is the installed program, alive and not stopped
db_pid() {
	p=$(cat /run/m7/db.pid 2>/dev/null) || return 1
	case "$p" in '' | *[!0-9]*) return 1 ;; esac
	[ "$(readlink "/proc/$p/exe" 2>/dev/null)" = /usr/local/bin/m7-db ] || return 1
	case "$(awk '$1 == "State:" {print $2}' "/proc/$p/status" 2>/dev/null)" in R | S | D) ;; *) return 1 ;; esac
	echo "$p"
}

# true when pid $1 is in the db cgroup and that cgroup still has its limit
db_limited() {
	[ "$(cat "/proc/$1/cgroup" 2>/dev/null)" = 0::/db ] &&
		[ "$(cat /sys/fs/cgroup/db/memory.max 2>/dev/null)" = 536870912 ]
}

stat_ops() {
	sed -n 's/^ops=\([0-9][0-9]*\) .*/\1/p' /run/m7/stats 2>/dev/null
}

conf_mb() {
	sed -n 's/^arena_mb=\([0-9][0-9]*\)[[:space:]]*$/\1/p' /etc/m7/db.conf 2>/dev/null | tail -n 1
}

# "AnonHugePages hg" of each mapping of pid $1 whose Size is $2 kB
arena_blocks() {
	awk -v want="$2" '
		$1 ~ /^[0-9a-f]+-[0-9a-f]+$/ { size = 0; next }
		$1 == "Size:" { size = $2 }
		$1 == "AnonHugePages:" { ahp = $2 }
		$1 == "VmFlags:" && size == want {
			hg = 0
			for (i = 2; i <= NF; i++) if ($i == "hg") hg = 1
			print ahp + 0, hg
		}' "/proc/$1/smaps" 2>/dev/null
}
