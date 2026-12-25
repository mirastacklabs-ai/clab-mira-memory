#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-jobs: jobs_60s = jobs completed over the last 60 samples.
# shellcheck source=/dev/null
. /opt/lab/check-lib.sh
cg=/sys/fs/cgroup/app

# app must be seen holding a job now (one cycle is under 5 s)
busy() {
	i=0
	while [ "$i" -lt 40 ]; do
		[ "$(cat "$cg/memory.current")" -ge $(($1 * 943718)) ] && return 0
		sleep 0.2
		i=$((i + 1))
	done
	return 1
}

v=NA
if ! job=$(job_mb); then
	echo "the job settings were changed" >&2
elif ! w=$(window); then
	echo "need 60 recent samples in /run/m6/mon.log (is m6-mon.sh running?)" >&2
else
	read -r _ j0 j1 _ <<EOT
$w
EOT
	case "$j0$j1" in
	*[!0-9]* | '') echo "no job counter in the samples" >&2 ;;
	*)
		# a counter that did not rise needs no live proof: it fails anyway
		if [ "$j1" -le "$j0" ]; then
			v=$((j1 - j0))
		elif ! worker >/dev/null; then
			echo "no m6-worker running in the app cgroup" >&2
		elif busy "$job"; then
			v=$((j1 - j0))
		else
			echo "the counter rose but app never holds a job" >&2
		fi
		;;
	esac
fi
printf 'jobs_60s=%s' "$v"
