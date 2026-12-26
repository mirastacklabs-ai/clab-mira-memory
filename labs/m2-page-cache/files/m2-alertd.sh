#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# The monitoring system: run the alert every 5 s and keep its lines.
while :; do
	line=$(/usr/local/bin/m2-memalert 2>&1 | head -n1)
	echo "$(date +%T) $line" >>/run/m2/alert.log
	sleep 5
done
