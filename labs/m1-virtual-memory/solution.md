# M1 solution

Run these on the node (`docker exec -it clab-mira-memory-m1-virtual-memory-node bash`).

## Task 1: Map the regions

```sh
p=$(pgrep -o -x m1-mapper)
cat /proc/$p/maps
heap=$(awk '$6 == "[heap]" {print $1; exit}' /proc/$p/maps)
table=$(awk '$6 ~ /\/table\.dat$/ {print $1; exit}' /proc/$p/maps)
big=$(awk 'NF == 5 && $2 == "rw-p" {print $1}' /proc/$p/maps |
  while IFS=- read -r s e; do echo "$((0x$e - 0x$s)) $s-$e"; done | sort -rn | awk 'NR == 1 {print $2}')
printf 'heap=%s\ntable=%s\nbig=%s\n' "$heap" "$table" "$big" > /root/results/m1-maps.txt
```

The big region is 48 to 79 MiB; its size is different on every start.

## Task 2: Resident versus virtual

```sh
pmap -x $p
grep -A8 "^${big%-*}-" /proc/$p/smaps
grep -A8 'rw-s.*/dev/zero' /proc/$p/smaps
```

Copy `Size` and `Rss` of the big block, and `Rss` and `Pss` of the shared block, into `/root/results/m1-rss.txt`:

```text
big_size_kb=<n>
big_rss_kb=<n>
shared_rss_kb=16384
shared_pss_kb=8192
```

`Rss` of the big region is 25 to 75 % of its `Size`: only those pages were written. Both processes touched all of
the shared region, so each is charged half of it in `Pss`.

## Apply it all

```sh
mira lab solution --apply
```
