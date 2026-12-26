#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# t4-slo: good_pct over the last 300 samples, read from the running monitor.
. /opt/lab/slo-lib.sh
ring=/run/m8/slo

if v=$(good_pct); then
	[ ! -r $ring ] || tail -n 300 $ring | awk '{ for (i = 3; i <= NF; i++) c[$i]++ } END { for (t in c) printf "%s=%d ", t, c[t] }' >&2
else
	echo "no running SLO monitor with 5 minutes of samples" >&2
	v=NA
fi
printf 'good_pct=%s' "$v"
