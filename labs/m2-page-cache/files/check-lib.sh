# shellcheck shell=sh
# SPDX-License-Identifier: Apache-2.0
# Shared by the check scripts.
app=/sys/fs/cgroup/app
archive=/var/lib/m2/archive.dat
MIB=1048576

mkdir -p /run/m2

# lock SECONDS: one check at a time, they move memory around in app
lock() {
	exec 9>/run/m2/check.lock
	flock -w "$1" 9 && return 0
	echo "another check is still running" >&2
	return 1
}

# run a command inside the app cgroup
in_app() { sh -c 'echo $$ >"$0/cgroup.procs" && exec "$@"' "$app" "$@" 9>&-; }

# bytes of kind $1 in app's memory.stat
stat_of() { awk -v k="$1" '$1 == k { print $2 }' "$app/memory.stat"; }

file_mib() { echo $(($(stat_of file) / MIB)); }

# the service is alive and charged to app
api_up() {
	for p in $(pgrep -x m2-api); do
		grep -qx "$p" "$app/cgroup.procs" && return 0
	done
	echo "m2-api is not running in $app (mira lab reset restores it)" >&2
	return 1
}

# the cgroup and the alert's settings are as the lab made them
untouched() {
	if [ "$(cat "$app/memory.max")" != $((512 * MIB)) ] || [ "$(cat "$app/memory.swap.max")" != 0 ] ||
		[ "$(cat "$app/memory.high")" != max ]; then
		echo "the limits of $app were changed: memory.max 512M, memory.high max, memory.swap.max 0" >&2
		return 1
	fi
	if [ "$(tr -d ' \t\r' </etc/m2/alert.conf | sort | tr '\n' ' ')" != "cgroup=$app threshold_pct=40 " ]; then
		echo "/etc/m2/alert.conf was changed: cgroup=$app and threshold_pct=40" >&2
		return 1
	fi
}

# have the whole archive in app's page cache again, within $1 seconds
warm() {
	[ "$(file_mib)" -ge $(($(stat -c %s $archive) / MIB - 2)) ] && return 0
	in_app timeout "$1" m2-backup --once >&2
}

# the first word of the alert's first line; the line itself goes to stderr
run_alert() {
	line=$(env -i PATH=/usr/local/bin:/usr/bin:/bin timeout 0.5 /usr/local/bin/m2-memalert 9>&- | head -n1)
	echo "alert said: $line" >&2
	# shellcheck disable=SC2034
	verdict=${line%% *}
}
