#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# t2-stall: memory stall of the database's cgroup, only while the whole database runs there.
. /opt/lab/common.sh

if ! pid=$(svcpid m5-db) || ! runnable "$pid" || [ "$(cgof "$pid")" != /svc/db ] || ! db_whole "$pid"; then
	echo "no m5-db running in /svc/db with its whole data file at its normal rate" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi
# one of the two remedies is in place
atmost() { v=$(cat "$cg/svc/$1" 2>/dev/null); case "$v" in '' | *[!0-9]*) return 1 ;; esac; [ "$v" -le "$2" ]; }
atleast() { v=$(cat "$cg/svc/$1" 2>/dev/null); [ "$v" = max ] && return 0; [ "${v:-0}" -ge "$2" ]; }
if ! atmost backup/memory.max 100663296 && ! atmost backup/memory.high 100663296 &&
	! atleast db/memory.low 335544320 && ! atleast db/memory.min 335544320; then
	echo "neither the backup's cache is capped nor the database's working set protected" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi

CG=$cg/svc/db SECS=6 exec sh /opt/lab/check-psi.sh
