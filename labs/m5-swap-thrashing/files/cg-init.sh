#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# Move every process to init/, enable the memory controller, create the capped cgroups.
set -eu
cg=/sys/fs/cgroup
case "$(cut -d: -f3 /proc/1/cgroup)" in
/ | /init) ;;
*)
	echo "cg-init: not a private cgroup namespace" >&2
	exit 1
	;;
esac
mkdir -p $cg/init $cg/db $cg/batch
i=0
while :; do
	# shellcheck disable=SC2013
	for p in $(cat $cg/cgroup.procs); do
		echo "$p" 2>/dev/null >$cg/init/cgroup.procs || true
	done
	if echo +memory 2>/dev/null >$cg/cgroup.subtree_control; then
		break
	fi
	i=$((i + 1))
	[ "$i" -lt 50 ] || { echo "cg-init: cannot enable the memory controller" >&2; exit 1; }
done
echo 352M >$cg/db/memory.max
echo 0 >$cg/db/memory.swap.max
echo 160M >$cg/batch/memory.max
echo 0 >$cg/batch/memory.swap.max
