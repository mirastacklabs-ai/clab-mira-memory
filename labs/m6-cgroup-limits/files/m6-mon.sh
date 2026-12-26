#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Every second: "<unix ts> <oom_kill> <high> <jobs>" to /run/m6/mon.log (600 to 1200 lines kept).
log=/run/m6/mon.log
while :; do
	ev=$(awk '$1 == "oom_kill" { k = $2 } $1 == "high" { h = $2 } END { print k, h }' /sys/fs/cgroup/app/memory.events)
	jobs=$(sed -n 's/^jobs=\([0-9]*\) .*/\1/p' /run/m6/jobs 2>/dev/null)
	echo "$(date +%s) $ev ${jobs:-NA}" >>"$log"
	if [ "$(wc -l <"$log")" -gt 1200 ]; then
		tail -n 600 "$log" >"$log.tmp" && mv "$log.tmp" "$log"
	fi
	sleep 1
done
