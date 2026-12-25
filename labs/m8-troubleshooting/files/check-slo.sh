#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# t4-slo: good_pct over the last 300 samples.
. /opt/lab/slo-lib.sh

if v=$(good_pct); then
	tail -n 300 $ring | awk '{ for (i = 3; i <= NF; i++) c[$i]++ } END { for (t in c) printf "%s=%d ", t, c[t] }' >&2
else
	echo "no SLO monitor with 5 minutes of samples behind $ring" >&2
	v=NA
fi
printf 'good_pct=%s' "$v"
