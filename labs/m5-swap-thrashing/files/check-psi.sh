#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Memory stall time of a cgroup: stall_ms_per_s=<ms of "some" stall per second of wall time>.
# Environment: CG (cgroup directory), SECS (measuring window).
CG=${CG:-/sys/fs/cgroup/db}
SECS=${SECS:-4}

sample() {
	total=$(awk '$1 == "some" { sub(/^total=/, "", $5); print $5 }' "$CG/memory.pressure" 2>/dev/null)
	wall=$(date +%s%N)
	[ -n "$total" ]
}

if ! sample; then
	echo "no $CG/memory.pressure" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi
t0=$total
w0=$wall
sleep "$SECS"
if ! sample; then
	echo "$CG/memory.pressure went away" >&2
	printf 'stall_ms_per_s=NA'
	exit 0
fi
echo "$CG: some total ${t0} -> ${total} us" >&2
awk -v dt=$((total - t0)) -v dw=$((wall - w0)) \
	'BEGIN { if (dw <= 0) printf "stall_ms_per_s=NA"; else printf "stall_ms_per_s=%.1f", (dt / 1000) / (dw / 1000000000) }'
