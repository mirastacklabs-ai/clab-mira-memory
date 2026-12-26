#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-nokill: kills_60s=0 only on kernel evidence: the running worker is at least
# 60 s old and app's oom_kill, oom and max counters stand still for 4 s.
# Otherwise it prints the kills seen, or NA.
# shellcheck source=/dev/null
. /opt/lab/check-lib.sh

# whole seconds since pid $1 started (stat field 22 is $20 after the name)
age() {
	awk -v hz="$(getconf CLK_TCK)" 'NR == FNR { up = $1; next }
		{ sub(/.*\) /, ""); print int(up - $20 / hz) }' /proc/uptime "/proc/$1/stat" 2>/dev/null
}

counters() {
	echo "$(events oom_kill) $(events oom) $(events max)"
}

p=$(worker) || p=
old=0
[ -z "$p" ] || old=$(age "$p")
before=$(counters)
sleep 4
after=$(counters)

v=NA
if [ -z "$p" ] || [ "$(readlink "/proc/$p/exe")" != /usr/local/bin/m6-worker ]; then
	echo "no m6-worker kept running in the app cgroup" >&2
elif [ "${old:-0}" -lt 60 ]; then
	echo "the worker started ${old:-0} s ago: it has to live for 60 s" >&2
elif [ "$before" != "$after" ]; then
	echo "app still hits its limit (oom_kill oom max): $before, 4 s later $after" >&2
else
	v=0
fi
if [ "$v" != 0 ]; then
	# for the learner only: kills over the sampled minute, else over these 4 s
	n=0
	if w=$(window); then
		read -r k0 _ <<EOT
$w
EOT
		n=$((${after%% *} - k0))
	fi
	[ "$n" -gt 0 ] || n=$((${after%% *} - ${before%% *}))
	[ "$n" -le 0 ] || v=$n
fi
printf 'kills_60s=%s' "$v"
