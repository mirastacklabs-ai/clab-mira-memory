#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# t2-backup: the backup still makes progress and every service is still where it belongs.
. /opt/lab/common.sh
stats=/run/m8/backup.stats

bytes() { sed -n 's/^bytes=\([0-9]*\) .*/\1/p' $stats 2>/dev/null; }
rchar() { awk '$1 == "rchar:" { print $2 }' "/proc/$1/io" 2>/dev/null; }

placed() {
	svc_capped || { echo "svc has no 640M limit" >&2; return 1; }
	for s in db:m5-db api:m4-api backup:m8-backup; do
		p=$(waitpid_of "${s#*:}") || { echo "${s#*:} is not running under the supervisor" >&2; return 1; }
		case "$(cgof "$p")" in
		"/svc/${s%:*}" | "/svc/${s%:*}"/*) ;;
		*) echo "${s#*:} is not in /svc/${s%:*}" >&2; return 1 ;;
		esac
	done
}

ok=0
if placed && pid=$(svcpid m8-backup) && runnable "$pid"; then
	b0=$(bytes) r0=$(rchar "$pid")
	sleep 2.5
	b1=$(bytes) r1=$(rchar "$pid")
	if [ -n "$b0" ] && [ -n "$b1" ] && [ "$(svcpid m8-backup)" = "$pid" ] &&
		[ $((b1 - b0)) -ge 8388608 ] && [ $((r1 - r0)) -ge 16777216 ]; then
		ok=1
	else
		echo "the backup is not making progress: bytes $b0 -> $b1" >&2
	fi
fi
printf 'backup_ok=%s' "$ok"
