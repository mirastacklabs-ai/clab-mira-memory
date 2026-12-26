#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# t4-report: the saved report matches the incident, and the service is holding now.
. /opt/lab/common.sh
. /opt/lab/slo-lib.sh
f=/root/results/m8-report.txt

ok=0
if ! [ -r $f ]; then
	echo "no $f" >&2
elif ! pid=$(waitpid_of m4-api) || ! conf=$(leak_conf "$pid"); then
	echo "m4-api is not running under the supervisor as the lab starts it" >&2
elif [ "$(getkey leak $f)" != m4-api ] || [ "$(getkey evictor $f)" != m8-backup ] || [ "$(getkey victim $f)" != m5-db ]; then
	echo "the three names do not all match what happened" >&2
elif ! getkey leak_rate_mb_min $f | awk -v c="$conf" '
	!/^[0-9]+(\.[0-9]+)?$/ || $1 < 0.8 * c || $1 > 1.25 * c { bad = 1 } END { exit bad || NR != 1 }'; then
	echo "leak_rate_mb_min does not match the leak" >&2
elif ! v=$(verdicts 60); then
	echo "the SLO monitor is not running" >&2
elif ! printf '%s\n' "$v" | awk '{ n = length($0); if (n < 60) exit 1; s = substr($0, n - 59); exit !(gsub(/1/, "", s) >= 45) }'; then
	echo "fewer than 45 of the last 60 samples are good" >&2
else
	ok=1
fi
printf 'report_ok=%s' "$ok"
