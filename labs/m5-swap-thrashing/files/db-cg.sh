# SPDX-License-Identifier: Apache-2.0
# shellcheck shell=sh
# Shared by the checks: the cgroup directory of the live m5-db, only while the db can run.
db_cg() {
	pid=$(pgrep -o -x m5-db) || return 1
	path=$(awk -F: '$1 == 0 { print $3 }' "/proc/$pid/cgroup")
	case "$(awk '$1 == "State:" { print $2 }' "/proc/$pid/status")" in
	R | S | D) ;;
	*) return 1 ;;
	esac
	[ -n "$path" ] && ! grep -qx 'frozen 1' "/sys/fs/cgroup$path/cgroup.events" 2>/dev/null || return 1
	echo "/sys/fs/cgroup$path"
}
