#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# Read the monitor's verdicts from the running monitor itself: nothing here trusts a file it wrote.

cmd_of() { tr '\0' ' ' 2>/dev/null <"/proc/$1/cmdline"; }
is_monitor() { case "$(cmd_of "$1") " in "sh /opt/lab/m8-slo.sh "*) return 0 ;; esac; return 1; }
switches() { awk '$1 == "voluntary_ctxt_switches:" { print $2 }' "/proc/$1/status" 2>/dev/null; }

# the pid of the one monitor that holds the lock file (its own forks share its command line: skip them)
monitor() {
	found=
	for m in $(pgrep -f '^sh /opt/lab/m8-slo\.sh'); do
		parent=$(awk '$1 == "PPid:" { print $2 }' "/proc/$m/status" 2>/dev/null)
		[ -n "$parent" ] || continue
		is_monitor "$parent" && continue
		is_monitor "$m" && found="$found$m "
	done
	found=${found% }
	case "$found" in '' | *[!0-9]*) return 1 ;; esac
	[ "$(readlink "/proc/$found/fd/9" 2>/dev/null)" = /run/m8/slo.lock ] && echo "$found"
}

# true when pid $1 runs or sleeps and went to sleep again during the last 1.2 s
alive() {
	case "$(awk '$1 == "State:" { print $2 }' "/proc/$1/status" 2>/dev/null)" in
	R | S) ;;
	*) return 1 ;;
	esac
	s0=$(switches "$1")
	sleep 1.2
	s1=$(switches "$1")
	[ -n "$s0" ] && [ -n "$s1" ] && [ "$s1" -gt "$s0" ]
}

# the verdicts, oldest first, of a live monitor that is at least $1 seconds old
verdicts() {
	for _ in 1 2 3 4 5; do
		if m=$(monitor) && [ "$(ps -o etimes= -p "$m" | tr -d ' ')" -ge "$1" ] && alive "$m"; then
			b=$(tr '\0' '\n' 2>/dev/null <"/proc/$m/cmdline" | sed -n 3p)
			case "$b" in
			'' | *[!01]*) ;;
			*)
				echo "$b"
				return 0
				;;
			esac
		fi
		sleep 0.3
	done
	return 1
}

# share of good verdicts over the last 300, only from a monitor at least 300 s old
good_pct() {
	v=$(verdicts 300) && [ "${#v}" -eq 300 ] || return 1
	printf '%s' "$v" | tr -d 0 | wc -c | awk '{ printf "%d", $1 / 3 }'
}
