#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-fires: fires=1 when the alert pages while anonymous memory takes most of app's limit.
# shellcheck source=labs/m2-page-cache/files/check-lib.sh
. /opt/lab/check-lib.sh

pid=
probe=
done_file=
cleanup() {
	if [ -n "$pid" ]; then
		kill -9 "$pid" 2>/dev/null
		wait "$pid" 2>/dev/null
		pid=
	fi
	[ -z "$probe" ] || rm -f "$probe" "$done_file"
}
trap cleanup EXIT
trap 'exit 1' INT TERM

fires=NA
if ! api_up; then
	:
elif ! untouched; then
	fires=0
else
	probe=/run/m2/p$(od -An -N4 -tx4 /dev/urandom | tr -d ' ')
	done_file=$probe.done
	cp /usr/local/bin/m2-hog "$probe"
	# the probe brings app's anonymous memory to 88 % of its limit
	size=$((512 * 88 / 100 - $(stat_of anon) / MIB))
	if [ "$size" -gt 0 ]; then
		sh -c 'echo $$ >"$0/cgroup.procs" && echo 1000 >/proc/self/oom_score_adj && exec "$@"' \
			"$app" "$probe" "$size" "$done_file" </dev/null >/dev/null 2>&1 9>&- &
		pid=$!
	fi
	i=0
	while [ -n "$pid" ] && [ "$i" -lt 60 ] && [ ! -e "$done_file" ] && kill -0 "$pid" 2>/dev/null; do
		sleep 0.2
		i=$((i + 1))
	done
	# gone from disk before the alert looks: only its memory is left to see
	full=0
	[ ! -e "$done_file" ] || full=1
	rm -f "$probe" "$done_file"
	if [ "$full" -eq 1 ] && kill -0 "$pid" 2>/dev/null; then
		echo "app: anon=$(($(stat_of anon) / MIB))MiB current=$(($(cat "$app/memory.current") / MIB))MiB" >&2
		run_alert
		case $verdict in
		ALERT) fires=1 ;;
		OK) fires=0 ;;
		esac
	else
		echo "the probe did not finish allocating in app" >&2
	fi
	cleanup
	warm
	if [ "$(file_mib)" -lt 300 ]; then
		echo "the page cache of app is below 300 MiB after re-reading the archive" >&2
		fires=NA
	fi
fi
printf 'fires=%s' "$fires"
