#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-quiet: quiet=1 when the alert stays OK with app's memory full of page cache.
# shellcheck source=labs/m2-page-cache/files/check-lib.sh
. /opt/lab/check-lib.sh

fill=
cleanup() { [ -z "$fill" ] || rm -f "$fill"; }
trap cleanup EXIT
trap 'exit 1' INT TERM

quiet=NA
if ! api_up; then
	:
elif ! untouched; then
	quiet=0
else
	warm
	if [ "$(file_mib)" -ge 300 ]; then
		# a sparse file: reading it fills the rest of the cgroup with cache, without disk I/O
		fill=$(mktemp /var/lib/m2/tmp.XXXXXX)
		truncate -s $((512 - $(cat "$app/memory.current") / MIB + 32))M "$fill"
		in_app cat "$fill" >/dev/null
		used=$(($(cat "$app/memory.current") / MIB))
		echo "app: current=${used}MiB file=$(file_mib)MiB" >&2
		if [ "$used" -ge 486 ]; then
			run_alert
			case $verdict in
			OK) quiet=1 ;;
			ALERT) quiet=0 ;;
			esac
		fi
		cleanup
		warm
		if [ "$(file_mib)" -lt 300 ]; then
			echo "the page cache of app is below 300 MiB after re-reading the archive" >&2
			quiet=NA
		fi
	else
		echo "the page cache of app is below 300 MiB" >&2
	fi
fi
printf 'quiet=%s' "$quiet"
