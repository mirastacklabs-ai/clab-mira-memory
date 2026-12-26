# M2 solution

Run these on the node. `mira lab status` shows the container name:

```sh
docker exec -it clab-mira-memory-m2-page-cache-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Task 1: Read the real numbers

```sh
free -m
cd /sys/fs/cgroup/app
cat memory.max memory.current
grep -E '^(anon|file|active_file|inactive_file) ' memory.stat
awk '$1 == "file" {c = int($2 / 1048576)} $1 == "anon" {a = int($2 / 1048576)}
  END {printf "cache_mb=%d\nanon_mb=%d\n", c, a}' memory.stat > /root/results/m2-diag.txt
```

`free` describes the whole VM. `memory.current` is close to the limit, but most of it is `file`: the archive's page
cache. The sizes differ on every start.

## Task 2: Fix the alert

The fault is `used_pct=$((current * 100 / max))`: it counts page cache as used. Subtract it:

```sh
sed -i 's|^used_pct=.*|file=$(awk '\''$1 == "file" {print $2}'\'' "$cg/memory.stat")\nused_pct=$(((current - file) * 100 / max))|' \
  /usr/local/bin/m2-memalert
/usr/local/bin/m2-memalert
```

The line now starts `OK`, with `used_pct` near 10. It still pages when the service's own allocations reach 40 % of the
limit.

## Apply it all

```sh
mira lab solution --apply
```
