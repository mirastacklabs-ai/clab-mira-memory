# M5 solution

Run these on the node (`docker exec -it clab-mira-memory-m5-swap-thrashing-node bash`).

## Task 1: Find the squeeze

```sh
grep . /sys/fs/cgroup/*/memory.pressure
cg=/sys/fs/cgroup/db
grep -E '^(anon|file|workingset_refault_file) ' $cg/memory.stat
ps -o pid,rss,comm -p "$(paste -sd, $cg/cgroup.procs)"
p=$(pgrep -o -x m5-indexer)
printf 'cgroup=%s\nhog=m5-indexer\nhog_pid=%s\n' "$(awk -F: '{print $3}' /proc/$p/cgroup)" "$p" \
  > /root/results/m5-diag.txt
```

`db` stalls. Its limit is 352 MiB; `m5-indexer` holds 192 MiB of anonymous memory in it, which leaves about 160 MiB of
page cache for a data file of 272 to 304 MiB.

## Task 2: Stop the thrashing

Give the database's cgroup room for the file and for what is already charged to it:

```sh
echo 512M > /sys/fs/cgroup/db/memory.max
# read the file back once from inside db, at 16 MiB/s, so the cache fills in about 20 s
sh -c 'echo $$ >/sys/fs/cgroup/db/cgroup.procs
  n=$(($(stat -c %s /var/lib/m5/data.db) / 1048576)); i=0
  while [ "$i" -lt "$n" ]; do
    dd if=/var/lib/m5/data.db of=/dev/null bs=1M skip="$i" count=16 status=none; i=$((i + 16)); sleep 1
  done'
sh /opt/lab/check-refaults.sh           # repeat until both are close to 0
sh /opt/lab/check-psi.sh
```

Moving the indexer is not a fix. It looks like one, but its 192 MiB stay charged to `db`:

```sh
echo "$p" > /sys/fs/cgroup/batch/cgroup.procs
cat /sys/fs/cgroup/db/memory.current    # unchanged
```

## Apply it all

```sh
mira lab solution --apply
```

It raises `db`'s limit to 512M, warms the cache and waits for the refaults and stalls to end.
