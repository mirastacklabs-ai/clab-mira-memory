#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# t2-rss: rss_ok=1 when the saved sizes match the live smaps blocks of the big
# region and of the region m1-mapper shares with m1-peer.
f=/root/results/m1-rss.txt

get() {
	awk -F= -v k="$1" '{ key = tolower($1); gsub(/[ \t\r]/, "", key); gsub(/[ \t\r]/, "", $2) }
		key == k { v = $2 } END { print v }' "$f"
}

# "Size Rss Pss" (kB) of the smaps block whose range is $2
block() {
	awk -v r="$2" '$1 ~ /^[0-9a-f]+-[0-9a-f]+$/ { on = ($1 == r); next }
		on && $1 == "Size:" { size = $2 }
		on && $1 == "Rss:" { rss = $2 }
		on && $1 == "Pss:" { pss = $2 }
		END { if (size != "") print size, rss, pss }' "$1"
}

# within $1 percent: saved $2 against live $3
near() {
	awk -v pct="$1" -v v="$2" -v live="$3" 'BEGIN {
		if (v !~ /^[0-9]+$/ || live + 0 <= 0) exit 1
		d = v - live; if (d < 0) d = -d
		exit !(d * 100 <= pct * live)
	}'
}

ok=0
pid=$(pgrep -o -x m1-mapper)
if [ -r "$f" ] && [ -n "$pid" ] && pgrep -x -P "$pid" m1-peer >/dev/null; then
	maps=/proc/$pid/maps
	big=$(awk 'NF == 5 && $2 == "rw-p" { print $1 }' "$maps" | while IFS=- read -r s e; do
		echo "$((0x$e - 0x$s)) $s-$e"
	done | sort -rn | awk 'NR == 1 { print $2 }')
	shared=$(awk '$2 == "rw-s" && $6 == "/dev/zero" { print $1; exit }' "$maps")
	read -r bsize brss _ <<-EOT
		$(block "/proc/$pid/smaps" "$big")
	EOT
	read -r _ srss spss <<-EOT
		$(block "/proc/$pid/smaps" "$shared")
	EOT
	vsize=$(get big_size_kb)
	vrss=$(get big_rss_kb)
	if [ -n "$bsize" ] && [ "$vsize" = "$bsize" ] && near 2 "$vrss" "$brss" && [ "$vrss" -lt "$vsize" ] &&
		near 2 "$(get shared_rss_kb)" "$srss" && near 10 "$(get shared_pss_kb)" "$spss"; then
		ok=1
	else
		echo "saved values do not all match the live smaps of pid $pid" >&2
	fi
else
	echo "no $f, or m1-mapper and its m1-peer are not both running" >&2
fi
printf 'rss_ok=%s' "$ok"
