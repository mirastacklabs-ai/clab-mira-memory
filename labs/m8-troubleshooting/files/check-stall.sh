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
b=$(svcpid m8-backup) && b=$(cgof "$b") || b=
if ! remedy "$b"; then
	echo "neither the backup's cache is capped nor the database's working set protected" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi

CG=$cg/svc/db SECS=6 exec sh /opt/lab/check-psi.sh
