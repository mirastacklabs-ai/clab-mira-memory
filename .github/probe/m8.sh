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

if [ "$phase" = verify ]; then
	t0=$(date +%s)
	.dev/mira lab verify "$lab" --course memory --context default --verbose 2>&1 | tee "$out/verify.log"
	rc=${PIPESTATUS[0]}
	res=PASS
	[ "$rc" = 0 ] || res=FAIL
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

# per-second recorder: epoch, db stall ms/s, db refaults/s, svc's own oom count
docker exec -d "$node" sh -c '
	d=/sys/fs/cgroup/svc; lt= lr= ln=
	while :; do
		t=$(awk "\$1 == \"some\" { sub(/^total=/, \"\", \$5); print \$5 }" $d/db/memory.pressure)
		r=$(awk "\$1 == \"workingset_refault_file\" { print \$2 }" $d/db/memory.stat)
		o=$(awk "\$1 == \"oom\" { print \$2 }" $d/memory.events.local)
		n=$(date +%s%N)
		[ -z "$lt" ] || awk -v dt=$((t - lt)) -v dr=$((r - lr)) -v dn=$((n - ln)) -v o="$o" -v e="$(date +%s)" \
			"BEGIN { printf \"%d %.2f %.1f %d\\n\", e, dt / 1000 / (dn / 1e9), dr / (dn / 1e9), o }" >>/root/probe-rec
		lt=$t lr=$r ln=$n
		sleep 1
	done'
api_info=$(in_node 'p=$(pgrep -o -x m4-api); echo "$(($(date +%s) - $(ps -o etimes= -p $p))) $(tr "\0" "\n" </proc/$p/environ | sed -n "s/^LEAK_MB_MIN=//p")"')
read -r api_start leak <<<"$api_info"
say "$arch $phase: kernel=$(uname -r) nproc=$(nproc) swap_kib=$(awk '$1 == "SwapTotal:" {print $2}' /proc/meminfo) lru_gen=$(cat /sys/kernel/mm/lru_gen/enabled) leak_mb_min=$leak"

solution_cmd() {
	python3 -c 'import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
print("\n".join(s["cmd"] for s in d["solution"] if s["task"] == sys.argv[2]))' "labs/$lab/lab.yaml" "$1"
}

record() { # <state> <check> <i> <value> [note]
	printf '%s\t%s\t%s\t%s\n' "$1" "$2" "$3" "${4:-EMPTY}" >>"$raw"
	echo "$1 $2 #$3 = ${4:-EMPTY} ${5:-} t=$(($(date +%s) - api_start))s"
}

# 6 non-overlapping 300 s windows for t4-slo, and two stall samples at each
windows() { # <state>
	local i j v
	for i in 1 2 3 4 5 6; do
		[ "$i" = 1 ] || sleep 295
		v=$(docker exec "$node" sh /opt/lab/check-slo.sh 2>"$out/check.err")
		record "$1" t4-slo "$i" "${v#good_pct=}" "$(tr '\n' ' ' <"$out/check.err")"
		for j in a b; do
			v=$(docker exec "$node" sh /opt/lab/check-stall.sh 2>/dev/null)
			record "$1" t2-stall-check "$i$j" "${v#stall_ms_per_s=}"
			v=$(in_node 'CG=/sys/fs/cgroup/svc/db SECS=6 sh /opt/lab/check-psi.sh' 2>/dev/null)
			record "$1" t2-stall-raw "$i$j" "${v#stall_ms_per_s=}"
		done
	done
}

dist() { # <label> <from epoch>: min p50 p95 max of the per-second series
	local col name
	for col in 2 3; do
		name=stall_ms_per_s
		[ "$col" = 2 ] || name=refaults_per_s
		awk -v f="$2" -v c="$col" '$1 >= f { print $c }' "$out/rec.tsv" | sort -g |
			awk -v l="$arch $1 per-second $name" '{ v[NR] = $1 }
				END { if (NR) printf "%s: min=%s p50=%s p95=%s max=%s n=%d\n", l, v[1], v[int((NR + 1) / 2)], v[int(NR * 0.95 + 0.999)], v[NR], NR }' |
			tee -a "$out/summary.md"
	done
}

range() { # <state> <check>
	awk -F'\t' -v s="$1" -v c="$2" '$1 == s && $2 == c {
		if ($4 !~ /^[0-9]+(\.[0-9]+)?$/) { bad++; next }
		v = $4 + 0; if (!n || v < lo) lo = v; if (!n || v > hi) hi = v; n++ }
		END { if (n) printf "%g / %g (n=%d)", lo, hi, n; else printf "-"; if (bad) printf " +%d NA", bad }' "$raw"
}

fetch() {
	docker exec "$node" cat /root/probe-rec >"$out/rec.tsv"
	docker exec "$node" cat /var/log/m3/run.log >"$out/run.log" 2>/dev/null
	docker exec "$node" cat /run/m8/slo >"$out/slo.txt" 2>/dev/null
}

first_oom() {
	local e
	e=$(awk '$4 > 0 { print $1; exit }' "$out/rec.tsv")
	if [ -n "$e" ]; then
		say "$arch $phase first svc OOM kill: $((e - api_start)) s after the API start (leak $leak MiB/min)"
	else
		say "$arch $phase first svc OOM kill: none in $(($(date +%s) - api_start)) s"
	fi
}

case "$phase" in
cascade)
	from=$(date +%s)
	until in_node "awk '\$4 > 0 {f = 1} END {exit !f}' /root/probe-rec" 2>/dev/null; do
		[ $(($(date +%s) - api_start)) -lt 1200 ] || break
		sleep 10
	done
	sleep 60
	fetch
	first_oom
	dist broken-untouched "$from"
	;;
partial)
	for t in t1 t3; do
		cmd=$(solution_cmd "$t")
		[ -n "$cmd" ] || { echo "FAIL: no solution for $t"; exit 1; }
		timeout 120 docker exec "$node" sh -c "$cmd" || { echo "FAIL: solution $t"; exit 1; }
	done
	from=$(date +%s)
	sleep 330
	windows partial
	fetch
	first_oom
	dist partial "$((from + 180))"
	;;
fixed)
	mira solution --apply --yes || { echo "FAIL: solution"; fetch; tail -n 20 "$out/slo.txt"; exit 1; }
	from=$(date +%s)
	say "$arch fixed: solution done $((from - api_start)) s after the API start"
	windows fixed
	mira check --json >"$out/check-fixed.json"
	fetch
	first_oom
	dist fixed "$from"
	;;
esac
if [ "$phase" != cascade ]; then
	for c in t4-slo t2-stall-check t2-stall-raw; do
		say "$arch $phase $c min/max: $(range "$phase" "$c")"
	done
fi
