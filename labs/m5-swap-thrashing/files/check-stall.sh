#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-psi: the stall time of the cgroup the live m5-db is in, only while the db can run.
# shellcheck source=/dev/null
. /opt/lab/db-cg.sh
if ! cg=$(db_cg); then
	echo "no running m5-db" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi
CG=$cg SECS=8 exec sh /opt/lab/check-psi.sh
