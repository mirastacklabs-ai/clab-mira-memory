#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M2 deploy-time setup: cgroup, apps, the archive, the alert and its runner.
set -eu

app=/sys/fs/cgroup/app
mkdir -p /root/results /run/m2 /var/lib/m2 /etc/m2 /root/m2-page-cache-src
sh /opt/lab/cg-init.sh
cp /opt/lab/src/* /root/m2-page-cache-src/
make -C /root/m2-page-cache-src install

# run a command inside the app cgroup
in_app() { sh -c 'echo $$ >"$0/cgroup.procs" && exec "$@"' "$app" "$@"; }

# a random number in [$1, $2]
rand() { echo $(($1 + $(od -An -N2 -tu2 /dev/urandom) % ($2 - $1 + 1))); }

pgrep -x m2-api >/dev/null ||
	in_app setsid -f m2-api "$(rand 40 60)" </dev/null >>/var/log/m2-api.log 2>&1

if [ ! -s /var/lib/m2/archive.dat ]; then
	in_app dd if=/dev/urandom of=/var/lib/m2/archive.dat bs=1M count="$(rand 360 420)" iflag=fullblock \
		conv=fsync status=none
fi
in_app m2-backup --once

pgrep -x m2-backup >/dev/null ||
	in_app setsid -f m2-backup </dev/null >>/var/log/m2-backup.log 2>&1

install -m 755 /opt/lab/m2-memalert /usr/local/bin/m2-memalert
printf 'cgroup=%s\nthreshold_pct=40\n' "$app" >/etc/m2/alert.conf
pgrep -f m2-alertd.sh >/dev/null ||
	setsid -f sh /opt/lab/m2-alertd.sh </dev/null >>/var/log/m2-alertd.log 2>&1

mkdir -p /run/mira && touch /run/mira/ready
