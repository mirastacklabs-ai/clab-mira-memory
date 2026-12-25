#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Move every process to init/, enable the memory controller, create the service cgroups.
set -eu
cg=/sys/fs/cgroup
case "$(cut -d: -f3 /proc/1/cgroup)" in
/ | /init) ;;
*) echo "cg-init: not a private cgroup namespace" >&2; exit 1 ;;
esac
mkdir -p $cg/init $cg/app
i=0
while :; do
	# shellcheck disable=SC2013
	for p in $(cat $cg/cgroup.procs); do
		echo "$p" 2>/dev/null >$cg/init/cgroup.procs || true
	done
	if echo +memory 2>/dev/null >$cg/cgroup.subtree_control; then break; fi
	i=$((i + 1))
	[ "$i" -lt 50 ] || { echo "cg-init: cannot enable the memory controller" >&2; exit 1; }
done
echo 768M >$cg/app/memory.max
echo 0 >$cg/app/memory.swap.max
echo +memory >$cg/app/cgroup.subtree_control
mkdir -p $cg/app/api $cg/app/worker
echo 0 >$cg/app/api/memory.swap.max
echo 320M >$cg/app/worker/memory.max
echo 0 >$cg/app/worker/memory.swap.max
