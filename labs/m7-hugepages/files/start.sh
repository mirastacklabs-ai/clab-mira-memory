#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M7 deploy-time setup: cgroup, build, config and start of the database.
set -eu

sh /opt/lab/cg-init.sh
mkdir -p /root/results /run/m7 /etc/m7 /root/m7-hugepages-src
cp /opt/lab/src/* /root/m7-hugepages-src/
make -C /root/m7-hugepages-src install
install -m 755 /opt/lab/m7-ctl /usr/local/bin/m7-ctl

if [ ! -f /etc/m7/db.conf ]; then
	# 96 to 160 MiB, a multiple of 2
	a=$((96 + 2 * ($(od -An -N2 -tu2 /dev/urandom | tr -d ' ') % 33)))
	printf 'arena_mb=%s\nhugepages=off\n' "$a" >/etc/m7/db.conf
	echo "$a" >/run/m7/arena_mb
fi

m7-ctl start

mkdir -p /run/mira && touch /run/mira/ready
