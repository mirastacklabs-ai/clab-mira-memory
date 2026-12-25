#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-nokill: kills_60s = OOM kills in app over the last 60 samples.
# shellcheck source=/dev/null
. /opt/lab/check-lib.sh

v=NA
if ! worker >/dev/null; then
	echo "no m6-worker running in the app cgroup" >&2
else
	# the last sample must agree with the live counter; it lags by up to 1 s
	i=0
	while [ "$i" -lt 12 ]; do
		if ! w=$(window); then
			echo "need 60 recent samples in /run/m6/mon.log (is m6-mon.sh running?)" >&2
			break
		fi
		read -r k0 _ _ kl <<EOT
$w
EOT
		live=$(events oom_kill)
		if [ "$kl" = "$live" ]; then
			v=$((live - k0))
			break
		fi
		sleep 0.25
		i=$((i + 1))
	done
	[ "$i" -lt 12 ] || echo "/run/m6/mon.log does not agree with memory.events" >&2
fi
printf 'kills_60s=%s' "$v"
