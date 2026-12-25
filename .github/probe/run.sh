#!/usr/bin/env bash
# SPDX-License-Identifier: Apache-2.0
# CI threshold probe: sample a lab's checks broken and fixed. Temporary, probe/ branches only.
# Usage: run.sh <lab-id>   (env: MIRA_LAB_HOME, ARCH)
set -uo pipefail
lab=$1
arch=${ARCH:-$(uname -m)}
N=${SAMPLES:-8}
out=probe-out
mkdir -p "$out"
raw=$out/samples.tsv
: >"$raw"

# Checks to probe per lab, as <check-id>:<key>.
case "$lab" in
m5-swap-thrashing) probes="t2-psi:stall_ms_per_s t2-refaults:refaults_per_s t2-work:work_ok" ;;
m7-hugepages) probes="t2-faults:faults_per_op t2-thp:thp_ok" ;;
*) echo "no probe list for $lab" >&2; exit 1 ;;
esac

mira() { .dev/mira lab "$@" --context default; }
trap 'mira stop' EXIT

check_cmd() {
	python3 -c 'import sys, yaml
d = yaml.safe_load(open(sys.argv[1]))
print(next(c["cmd"] for c in d["checks"] if c["id"] == sys.argv[2]))' "labs/$lab/lab.yaml" "$1"
}

sample() { # <state>
	local state=$1 i p id key cmd line val
	for i in $(seq 1 "$N"); do
		for p in $probes; do
			id=${p%%:*}
			key=${p#*:}
			cmd=$(check_cmd "$id")
			line=$(docker exec "$node" sh -c "$cmd" 2>"$out/check.err")
			val=$(printf '%s\n' "$line" | sed -n "s/^$key=//p" | tail -n1)
			printf '%s\t%s\t%s\t%s\n' "$state" "$id" "$i" "${val:-EMPTY}" >>"$raw"
			echo "$state $id #$i $key=${val:-EMPTY} | $(tr '\n' ' ' <"$out/check.err")"
		done
	done
}

# Host memory settings, read only.
host_env() {
	local f thp=/sys/kernel/mm/transparent_hugepage
	echo "kernel=$(uname -r) nproc=$(nproc) swap_kib=$(awk '$1 == "SwapTotal:" {print $2}' /proc/meminfo)"
	for f in "$thp/enabled" "$thp/defrag" "$thp"/hugepages-*kB/enabled /sys/kernel/mm/lru_gen/enabled; do
		echo "${f#/sys/kernel/mm/}: $(cat "$f" 2>/dev/null || echo NA)"
	done
}

mira start "memory/$lab" --no-telemetry || { echo "FAIL: lab start"; docker ps -a; exit 1; }
node=$(docker ps --format '{{.Names}}' | grep -- "$lab.*-node$" | head -n1)
[ -n "$node" ] || { echo "FAIL: no node container"; docker ps -a; exit 1; }
host_env | tee "$out/host.txt"

sample broken
mira check --json >"$out/check-broken.json"
mira solution --apply --yes || { echo "FAIL: solution"; exit 1; }
sample fixed
mira check --json >"$out/check-fixed.json"

range() { # <state> <check>: "min / max (n)", non-numbers counted apart
	awk -F'\t' -v s="$1" -v c="$2" '$1 == s && $2 == c {
		if ($4 !~ /^[0-9]+(\.[0-9]+)?$/) { bad++; next }
		v = $4 + 0; if (!n || v < lo) lo = v; if (!n || v > hi) hi = v; n++ }
		END { if (n) printf "%g / %g (n=%d)", lo, hi, n; else printf "-"; if (bad) printf " +%d NA", bad }' "$raw"
}

{
	echo "| arch | lab | check | broken min/max | fixed min/max |"
	echo "|---|---|---|---|---|"
	for p in $probes; do
		id=${p%%:*}
		echo "| $arch | $lab | $id | $(range broken "$id") | $(range fixed "$id") |"
	done
	echo
	echo '```'
	cat "$out/host.txt"
	echo '```'
} | tee "$out/summary.md"
cat "$out/summary.md" >>"${GITHUB_STEP_SUMMARY:-/dev/null}"
