#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# CI threshold probe for m8-troubleshooting. Temporary, probe/ branches only.
# Usage: m8.sh <cascade|partial|fixed|verify>   (env: MIRA_LAB_HOME, ARCH)
set -uo pipefail
phase=$1
lab=m8-troubleshooting
arch=${ARCH:-$(uname -m)}
out=probe-out
mkdir -p "$out"
raw=$out/samples.tsv
: >"$raw"
say() { echo "$*" | tee -a "$out/summary.md"; }
finish() { cat "$out/summary.md" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"; }
record() { # <check> <value> [note]
	printf '%s\t%s\t%s\n' "$phase" "$1" "${2:-EMPTY}" >>"$raw"
	echo "$phase $1 = ${2:-EMPTY} ${3:-}"
}

if [ "$phase" = verify ]; then
	t0=$(date +%s)
	.dev/mira lab verify "$lab" --course memory --context default --verbose 2>&1 | tee "$out/verify.log"
	rc=${PIPESTATUS[0]}
	res=PASS
	[ "$rc" = 0 ] || res=FAIL
	record verify_result "$res"
	record verify_s "$(($(date +%s) - t0))"
	say "$arch verify: $res rc=$rc duration_s=$(($(date +%s) - t0))"
	finish
	exit "$rc"
fi

mira() { .dev/mira lab "$@" --context default; }
trap 'finish; mira stop' EXIT
in_node() { docker exec "$node" sh -c "$1"; }

mira start "memory/$lab" --no-telemetry || { echo "FAIL: lab start"; docker ps -a; exit 1; }
node=$(docker ps --format '{{.Names}}' | grep -- "$lab.*-node$" | head -n1)
[ -n "$node" ] || { echo "FAIL: no node container"; docker ps -a; exit 1; }

# per-second recorder: ns, svc's own oom count, backup pid and disk bytes read, db pid and disk bytes read
docker exec -d "$node" sh -c '
	io() { awk "\$1 == \"read_bytes:\" { print \$2 }" /proc/$1/io 2>/dev/null; }
	while :; do
		b=$(pgrep -o -x m8-backup); d=$(pgrep -o -x m5-db)
		bb=$(io ${b:-0}); db=$(io ${d:-0})
		o=$(awk "\$1 == \"oom\" { print \$2 }" /sys/fs/cgroup/svc/memory.events.local)
		echo "$(date +%s%N) ${o:-0} ${b:-0} ${bb:-0} ${d:-0} ${db:-0}" >>/root/probe-rec
		sleep 1
	done'
api_info=$(in_node 'p=$(pgrep -o -x m4-api); echo "$(($(date +%s) - $(ps -o etimes= -p $p))) $(tr "\0" "\n" </proc/$p/environ | sed -n "s/^LEAK_MB_MIN=//p")"')
read -r api_start leak <<<"$api_info"
age() { echo $(($(date +%s) - api_start)); }
say "$arch $phase: kernel=$(uname -r) nproc=$(nproc) lru_gen=$(cat /sys/kernel/mm/lru_gen/enabled) leak_mb_min=$leak"

solution_cmd() {
	python3 -c 'import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
print("\n".join(s["cmd"] for s in d["solution"] if s["task"] == sys.argv[2]))' "labs/$lab/lab.yaml" "$1"
}

slo() { # <check name>
	local v
	v=$(docker exec "$node" sh /opt/lab/check-slo.sh 2>"$out/check.err")
	record "$1" "${v#good_pct=}" "t=$(age)s $(tr '\n' ' ' <"$out/check.err")"
}

stall() { # raw 6 s window, and the check's own answer
	local v rss
	rss=$(in_node 'awk "\$1 == \"VmRSS:\" { print int(\$2 / 1024) }" /proc/$(pgrep -o -x m4-api)/status' 2>/dev/null)
	v=$(in_node 'CG=/sys/fs/cgroup/svc/db SECS=6 sh /opt/lab/check-psi.sh' 2>/dev/null)
	record t2_raw "${v#stall_ms_per_s=}" "api_rss_mb=$rss t=$(age)s"
	[ "${rss:-0}" -lt 260 ] || record t2_raw_api260 "${v#stall_ms_per_s=}"
	v=$(docker exec "$node" sh /opt/lab/check-stall.sh 2>/dev/null)
	record t2_check "${v#stall_ms_per_s=}"
}

# disk rates over non-overlapping 5 s windows, MiB/s, from epoch $1
rates() { # <prefix> <from epoch>
	docker exec "$node" cat /root/probe-rec >"$out/rec.tsv"
	awk -v from="$2" -v p="$1" -v ph="$phase" '
		$1 / 1e9 < from { next }
		!n || $3 != bp || $5 != dp { t = $1; bb = $4; db = $6; bp = $3; dp = $5; n = 1; next }
		$1 - t >= 4.9e9 {
			s = ($1 - t) / 1e9
			b = ($4 - bb) / 1048576 / s; d = ($6 - db) / 1048576 / s
			printf "%s\t%sbackup_mib_s\t%.2f\n%s\t%sdb_mib_s\t%.2f\n%s\t%stotal_mib_s\t%.2f\n", ph, p, b, ph, p, d, ph, p, b + d
			t = $1; bb = $4; db = $6
		}' "$out/rec.tsv" >>"$raw"
}

oom_seen() { in_node "awk '\$2 > 0 {f = 1} END {exit !f}' /root/probe-rec" 2>/dev/null; }

first_oom() {
	local e
	docker exec "$node" cat /root/probe-rec >"$out/rec.tsv"
	e=$(awk '$2 > 0 { printf "%d", $1 / 1e9; exit }' "$out/rec.tsv")
	if [ -n "$e" ]; then
		record first_oom_s "$((e - api_start))"
		say "$arch $phase first svc OOM kill: $((e - api_start)) s after the API start"
	else
		say "$arch $phase first svc OOM kill: none in $(age) s"
	fi
}

from=$(date +%s)
case "$phase" in
cascade)
	n=0
	while :; do
		if [ "$(age)" -ge 305 ]; then
			slo good_pct
			n=$((n + 1))
		fi
		stall
		if [ "$n" -ge 5 ] && oom_seen; then break; fi
		[ "$(age)" -lt 1200 ] || break
		sleep 15
	done
	rates "" "$from"
	first_oom
	;;
partial)
	for t in t1 t3; do
		cmd=$(solution_cmd "$t")
		[ -n "$cmd" ] || { echo "FAIL: no solution for $t"; exit 1; }
		timeout 120 docker exec "$node" sh -c "$cmd" || { echo "FAIL: solution $t"; exit 1; }
	done
	from=$(date +%s)
	sleep 310
	for i in 1 2 3; do
		[ "$i" = 1 ] || sleep 240
		slo good_pct
		for _ in 1 2 3 4 5; do
			stall
			sleep 4
		done
	done
	rates "" "$from"
	first_oom
	;;
fixed)
	mira solution --apply --yes || { echo "FAIL: solution"; docker exec "$node" tail -n 20 /run/m8/slo; exit 1; }
	from=$(date +%s)
	say "$arch fixed: solution done $(age) s after the API start"
	record from_epoch "$from"
	rates solution_ "$api_start"
	slo good_pct_at_end
	for i in 1 2; do
		for _ in 1 2 3 4 5; do
			stall
			sleep 4
		done
		sleep $((300 - $(date +%s) + from + 300 * (i - 1)))
		slo "good_pct_later$i"
	done
	mira check --json >"$out/check-fixed.json"
	rates "" "$from"
	first_oom
	;;
esac
docker exec "$node" cat /var/log/m3/run.log >"$out/run.log" 2>/dev/null
docker exec "$node" cat /run/m8/slo >"$out/slo.txt" 2>/dev/null
exit 0
