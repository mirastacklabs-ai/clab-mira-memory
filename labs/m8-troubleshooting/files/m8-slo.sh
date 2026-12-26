#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# shellcheck disable=SC1091,SC2154,SC2086
# SLO monitor: one sample a second. The last 300 verdicts live in this process's own command line (it re-execs
# itself with them), which is what the checks read; /run/m8/slo is for people: <unix ts> <good 0|1> <reason tokens>.
# Tokens: restart stale slow stall cache victim uncapped layout down.
# Arguments, none at the start: verdict bits, database pid, refaults and time of the last sample, the same of the
# one before, PSI total, seconds the api and the backup have been away.
. /opt/lab/common.sh

K=10          # ms of database memory stall allowed per second
R=100         # pages of its file the database may read back per second, over the last two samples
DOWN_GRACE=15 # seconds the api or the backup may be away (a restart)
ring=/run/m8/slo
lock=/run/m8/slo.lock

# one monitor only: a second one would empty the file. The lock is kept across the exec.
if [ "$(readlink "/proc/$$/fd/9" 2>/dev/null)" != $lock ]; then
	mkdir -p /run/m8
	exec 9>$lock
	flock -n 9 || {
		echo "m8-slo: already running" >&2
		exit 1
	}
fi
if [ $# -ne 9 ]; then
	: >"$ring"
	set -- '' - - - - - - 0 0
fi
bits=$1 last_db=$2 rf1=$3 ns1=$4 rf2=$5 ns2=$6 last_total=$7 away_api=$8 away_backup=$9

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

r=
db=$(svcpid m5-db)
api=$(svcpid m4-api)
backup=$(svcpid m8-backup)
bcg=
[ -z "$backup" ] || bcg=$(cgof "$backup")

[ -n "$db" ] && [ "$db" = "$last_db" ] || r="$r restart"

s=$(db_stats)
[ -s /run/m5/stats ] || s=stale
[ -z "$s" ] || r="$r $s"

total=$(psi_total)
rf=$(refaults)
ns=$(date +%s%N)
stall=0
if [ -n "$total" ] && [ "$last_total" != - ] && [ "$ns1" != - ]; then
	[ $(((total - last_total) * 1000000)) -le $((K * (ns - ns1))) ] || stall=1
else
	stall=1
fi
if [ -n "$rf" ] && [ "$rf2" != - ] && [ "$ns2" != - ]; then
	[ $(((rf - rf2) * 1000000000)) -le $((R * (ns - ns2))) ] || stall=1
else
	stall=1
fi
[ "$stall" = 0 ] || r="$r stall"

remedy "$bcg" || r="$r cache"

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
[ -z "$backup" ] || case "$bcg" in /svc/backup | /svc/backup/*) ;; *) ok=0 ;; esac
[ "$ok" = 1 ] || r="$r layout"

if [ -n "$api" ] && runnable "$api"; then away_api=0; else away_api=$((away_api + 1)); fi
if [ -n "$backup" ] && runnable "$backup"; then away_backup=0; else away_backup=$((away_backup + 1)); fi
[ "$away_api" -le $DOWN_GRACE ] && [ "$away_backup" -le $DOWN_GRACE ] || r="$r down"

if [ -z "$r" ]; then good=1; else good=0; fi

# seconds nobody sampled (the monitor stopped) are bad ones
if [ "$ns1" != - ]; then
	gap=$(((ns - ns1) / 1000000000))
	[ "$gap" -le 300 ] || gap=300
	while [ "$gap" -gt 3 ]; do
		bits=${bits}0
		gap=$((gap - 1))
	done
fi
bits=$bits$good
# no more verdicts than this process has lived seconds
age=$(ps -o etimes= -p $$ | tr -d ' ')
[ "${#bits}" -le $((${age:-0} + 2)) ] || bits=$good
while [ "${#bits}" -gt 300 ]; do bits=${bits#?}; done

echo "$(date +%s) $good$r" >>"$ring"
tail -n 900 "$ring" >"$ring.tmp" && mv "$ring.tmp" "$ring"
# sleep to the next full second, so 300 samples are 300 s
sleep "$(date +%N | awk '{ s = 1 - $1 / 1e9; printf "%.3f", (s < 0.05 ? s + 1 : s) }')"
exec sh /opt/lab/m8-slo.sh "$bits" "${db:--}" "${rf:--}" "$ns" "$rf1" "$ns1" "${total:--}" "$away_api" "$away_backup"
