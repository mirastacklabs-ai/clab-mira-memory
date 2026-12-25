#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# t3-victim: the database is protected and the api is not, in the conf and in the running processes.
. /opt/lab/common.sh

num() { printf '%s' "$1" | grep -qE '^[+-]?[0-9]+$'; }
live() { p=$(waitpid_of "$1") && cat "/proc/$p/oom_score_adj" 2>/dev/null; }

db=$(conf_adj m5-db) api=$(conf_adj m4-api)
ldb=$(live m5-db) lapi=$(live m4-api)

ok=0
if num "$db" && num "$api" && num "$ldb" && num "$lapi" &&
	[ "$db" -le -500 ] && [ "$ldb" -le -500 ] && [ "$api" -ge 0 ] && [ "$lapi" -ge 0 ]; then
	ok=1
else
	echo "conf m5-db=$db m4-api=$api, live m5-db=$ldb m4-api=$lapi" >&2
fi
printf 'victim_ok=%s' "$ok"
