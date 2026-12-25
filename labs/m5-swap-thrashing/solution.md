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
sh /opt/lab/check-psi.sh                # repeat until it is close to 0; this takes a minute or two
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

It raises `db`'s limit to 512M and waits for the stalls to end.
