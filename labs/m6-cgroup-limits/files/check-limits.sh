#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-limits: limits_ok=1 when app's memory.max and memory.high fit one job.
# shellcheck source=/dev/null
. /opt/lab/check-lib.sh
cg=/sys/fs/cgroup/app

ok=0
max=$(cat "$cg/memory.max")
high=$(cat "$cg/memory.high")
if job=$(job_mb); then
	case "$max:$high" in
	*[!0-9:]*) echo "memory.max and memory.high must both be numbers, not 'max'" >&2 ;;
	*)
		if [ "$max" -le $((512 * 1048576)) ] && [ "$max" -ge $(((job + 16) * 1048576)) ] &&
			[ "$high" -ge $((job * 1048576)) ] && [ "$high" -ge "$(cat "$cg/memory.peak")" ] &&
			[ "$high" -lt "$max" ]; then
			ok=1
		else
			echo "max=$max high=$high do not fit the job with headroom" >&2
		fi
		;;
	esac
else
	echo "the job settings were changed" >&2
fi
printf 'limits_ok=%s' "$ok"
