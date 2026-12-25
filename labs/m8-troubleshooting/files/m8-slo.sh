#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# SLO monitor: one line a second in /run/m8/slo: <unix ts> <good 0|1> <reason tokens>.
# Tokens: restart stale slow stall victim uncapped layout down.
. /opt/lab/common.sh

K=10          # ms of database memory stall allowed per second
R=100         # pages of its file the database may read back per second
DOWN_GRACE=15 # seconds the api or the backup may be away (a restart)
ring=/run/m8/slo
sum=/run/m8/slo.sum

mkdir -p /run/m8
# one monitor only: a second one would empty the file and add samples of its own
exec 9>/run/m8/slo.lock
flock -n 9 || {
	echo "m8-slo: already running" >&2
	exit 1
}
: >"$ring"
rm -f "$sum"

db_stats() {
	awk -v now="$(date +%s)" '{
		for (i = 1; i <= NF; i++) { split($i, a, "="); s[a[1]] = a[2] }
	}
	END {
		if (s["ts"] == "" || now - s["ts"] > 5) print "stale"
		else if (s["ops_s"] < 1600) print "slow"
	}' /run/m5/stats 2>/dev/null || echo stale
}

refaults() { awk '$1 == "workingset_refault_file" { print $2 }' $cg/svc/db/memory.stat 2>/dev/null; }

psi_total() { awk '$1 == "some" { sub(/^total=/, "", $5); print $5 }' $cg/svc/db/memory.pressure 2>/dev/null; }

adj() { cat "/proc/$1/oom_score_adj" 2>/dev/null; }

last_db='' last_rf='' last_total='' last_ns='' away_api=0 away_backup=0
while :; do
	r=
	db=$(svcpid m5-db)
	api=$(svcpid m4-api)
	backup=$(svcpid m8-backup)

	[ -n "$db" ] && [ "$db" = "$last_db" ] || r="$r restart"
	last_db=$db

	s=$(db_stats)
	[ -s /run/m5/stats ] || s=stale
	[ -z "$s" ] || r="$r $s"

	total=$(psi_total)
	rf=$(refaults)
	ns=$(date +%s%N)
	if [ -n "$total" ] && [ -n "$last_total" ] && [ -n "$rf" ] && [ -n "$last_rf" ]; then
		[ $(((total - last_total) * 1000000)) -le $((K * (ns - last_ns))) ] &&
			[ $(((rf - last_rf) * 1000000000)) -le $((R * (ns - last_ns))) ] || r="$r stall"
	else
		r="$r stall"
	fi
	last_total=$total last_rf=$rf last_ns=$ns

	ok=1
	[ -z "$db" ] || { a=$(adj "$db"); [ -z "$a" ] || [ "$a" -le -500 ] || ok=0; }
	[ -z "$api" ] || { a=$(adj "$api"); [ -z "$a" ] || [ "$a" -ge 0 ] || ok=0; }
	c=$(conf_adj m5-db)
	[ -n "$c" ] && [ "$c" -le -500 ] 2>/dev/null || ok=0
	c=$(conf_adj m4-api)
	[ -n "$c" ] && [ "$c" -ge 0 ] 2>/dev/null || ok=0
	[ "$ok" = 1 ] || r="$r victim"

	[ -z "$api" ] || api_capped "$(cgof "$api")" || r="$r uncapped"

	ok=1
	svc_capped || ok=0
	if [ -n "$db" ]; then
		[ "$(cgof "$db")" = /svc/db ] && db_whole "$db" || ok=0
	fi
	[ -z "$api" ] || case "$(cgof "$api")" in /svc/api | /svc/api/*) ;; *) ok=0 ;; esac
	[ -z "$backup" ] || case "$(cgof "$backup")" in /svc/backup | /svc/backup/*) ;; *) ok=0 ;; esac
	[ "$ok" = 1 ] || r="$r layout"

	if [ -n "$api" ] && runnable "$api"; then away_api=0; else away_api=$((away_api + 1)); fi
	if [ -n "$backup" ] && runnable "$backup"; then away_backup=0; else away_backup=$((away_backup + 1)); fi
	[ "$away_api" -le $DOWN_GRACE ] && [ "$away_backup" -le $DOWN_GRACE ] || r="$r down"

	if [ -z "$r" ]; then good=1; else good=0; fi
	echo "$(date +%s) $good$r" >>"$ring"
	tail -n 900 "$ring" >"$ring.tmp" && mv "$ring.tmp" "$ring"
	tail -n 300 "$ring" | awk -v pid=$$ '{ n++; g += $2 } END { printf "window_s=%d good_pct=%.1f pid=%d\n", n, 100 * g / n, pid }' \
		>"$sum.tmp" && mv "$sum.tmp" "$sum"
	# sleep to the next full second, so 300 samples are 300 s
	sleep "$(date +%N | awk '{ s = 1 - $1 / 1e9; printf "%.3f", (s < 0.05 ? s + 1 : s) }')"
done
