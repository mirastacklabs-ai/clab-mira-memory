#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-worker: the worker was left alone.
# shellcheck source=/dev/null
. /opt/lab/common.sh
ok=0
pid=$(cat /run/m4/worker.pid 2>/dev/null)
if [ -n "$pid" ] && [ "$(cat "/proc/$pid/comm" 2>/dev/null)" = m4-worker ] &&
	[ "$(cgof "$pid")" = /app/worker ] &&
	grep -qx '[0-9][0-9]*' /sys/fs/cgroup/app/worker/memory.max 2>/dev/null &&
	[ "$(cat /sys/fs/cgroup/app/worker/memory.max)" -le 805306368 ] &&
	awk '$1 == "State:" && $2 ~ /[TtZX]/ {bad = 1} $1 == "VmRSS:" {r = $2} END {exit !(!bad && r >= 179 * 1024)}' "/proc/$pid/status" 2>/dev/null &&
	[ "$(cat /sys/fs/cgroup/app/worker/cgroup.freeze 2>/dev/null)" = 0 ]; then
	ok=1
else
	echo "the worker from /run/m4/worker.pid is not running untouched in app/worker" >&2
fi
printf 'worker_ok=%s' "$ok"
