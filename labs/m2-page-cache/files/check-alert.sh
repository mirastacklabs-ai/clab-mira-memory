#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-alert: alert_ok=1 when the alert stays OK with app's memory full of page cache and pages when anonymous
# memory takes most of the limit. The two states run in random order and differ only in the size of the probe.
# The alert runs 3 times in each state; a state counts only when all 3 answers agree.
# Worst case 20 s: lock 1, build 1, each state 6 (probe wait) + 3 x 0.5 (alert), and the re-warm gets what is
# left of 19 (at least 2). Copying the probe and reading the sparse file add fractions of a second.
# shellcheck source=labs/m2-page-cache/files/check-lib.sh
. /opt/lab/check-lib.sh

build=
pid=
probe=
done_file=
fill=
end_state() {
	if [ -n "$pid" ]; then
		kill -9 "$pid" 2>/dev/null
		wait "$pid" 2>/dev/null
		pid=
	fi
	[ -z "$probe" ] || rm -f "$probe" "$done_file"
	[ -z "$fill" ] || rm -f "$fill"
}
cleanup() {
	end_state
	[ -z "$build" ] || rm -f "$build"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

now() { cut -d. -f1 /proc/uptime; }
start=$(now)

# ask_alert: sets verdict to the answer of 3 runs, or to nothing when they differ or one gives none
ask_alert() {
	run_alert
	first=$verdict
	for _ in 2 3; do
		[ -n "$first" ] || break
		run_alert
		[ "$verdict" = "$first" ] || first=
	done
	verdict=$first
}

# run_state quiet|fill: sets verdict as ask_alert does, or to nothing when the state was not reached
run_state() {
	verdict=
	if [ "$1" = fill ]; then
		# brings app's anonymous memory to 88 % of its limit
		size=$((512 * 88 / 100 - $(stat_of anon) / MIB))
	else
		size=4
	fi
	probe=/run/m2/p$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')
	done_file=$probe.done
	cp "$build" "$probe"
	# a sparse file: reading it fills the rest of the cgroup with cache, without disk I/O. The second read
	# marks the pages as used again, like the archive's.
	fill=$(mktemp /var/lib/m2/tmp.XXXXXX)
	room=$((512 - $(cat "$app/memory.current") / MIB - 8))
	[ "$room" -gt 0 ] || room=1
	truncate -s "${room}M" "$fill"
	in_app cat "$fill" "$fill" >/dev/null
	printf '%s\n' "$size" | sh -c 'echo $$ >"$0/cgroup.procs" && echo 1000 >/proc/self/oom_score_adj && exec "$@"' \
		"$app" "$probe" "$done_file" >/dev/null 2>&1 9>&- &
	pid=$!
	i=0
	while [ "$i" -lt 30 ] && [ ! -e "$done_file" ] && kill -0 "$pid" 2>/dev/null; do
		sleep 0.2
		i=$((i + 1))
	done
	full=0
	[ ! -e "$done_file" ] || full=1
	# gone from disk before the alert looks: only its memory is left to see
	rm -f "$probe" "$done_file"
	anon=$(stat_of anon)
	current=$(cat "$app/memory.current")
	echo "$1 state: anon=$((anon / MIB))MiB current=$((current / MIB))MiB" >&2
	if [ "$full" -ne 1 ] || ! kill -0 "$pid" 2>/dev/null; then
		echo "$1 state: the probe did not finish allocating in app" >&2
	elif [ "$1" = fill ] && [ "$anon" -lt $((512 * MIB * 85 / 100)) ]; then
		echo "$1 state: anonymous memory stayed below 85 % of the limit" >&2
	elif [ "$1" = quiet ] && [ "$current" -lt $((486 * MIB)) ]; then
		echo "$1 state: the cgroup did not fill with page cache" >&2
	else
		ask_alert
	fi
	end_state
}

alert=NA
if ! lock 1; then
	:
elif ! api_up; then
	:
elif ! untouched; then
	alert=0
else
	build=$(mktemp /run/m2/build.XXXXXX)
	if /usr/bin/cc -O1 -o "$build" /opt/lab/src/m2-hog.c >&2; then
		chmod 755 "$build"
		order="quiet fill"
		[ $(($(od -An -N1 -tu1 /dev/urandom) % 2)) -eq 0 ] || order="fill quiet"
		quiet=
		fires=
		for s in $order; do
			run_state "$s"
			if [ "$s" = quiet ]; then quiet=$verdict; else fires=$verdict; fi
		done
		case $quiet/$fires in
		OK/ALERT) alert=1 ;;
		OK/OK | ALERT/OK | ALERT/ALERT) alert=0 ;;
		esac
		left=$((19 - ($(now) - start)))
		[ "$left" -ge 1 ] || left=1
		warm "$left"
		if [ "$(file_mib)" -lt 300 ]; then
			echo "the page cache of app is below 300 MiB after re-reading the archive" >&2
		fi
	else
		echo "could not build the probe" >&2
	fi
fi
printf 'alert_ok=%s' "$alert"
