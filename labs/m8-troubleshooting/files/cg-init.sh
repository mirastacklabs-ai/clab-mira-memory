#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
set -eu
cg=/sys/fs/cgroup

case "$(cut -d: -f3 /proc/1/cgroup)" in
/ | /init) ;;
*)
	echo "cg-init: not a private cgroup namespace" >&2
	exit 1
	;;
esac

mkdir -p $cg/init $cg/svc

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

echo 640M >$cg/svc/memory.max
echo 0 >$cg/svc/memory.swap.max
echo +memory >$cg/svc/cgroup.subtree_control
for c in db api backup; do
	mkdir -p $cg/svc/$c
	echo max >$cg/svc/$c/memory.max
	echo 0 >$cg/svc/$c/memory.swap.max
done
