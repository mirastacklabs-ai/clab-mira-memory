# M7 solution

Run these on the node (`docker exec -it clab-mira-memory-m7-hugepages-node bash`).

## Task 1: Measure the faults

```sh
cat /sys/kernel/mm/transparent_hugepage/enabled     # always [madvise] never
cat /etc/m7/db.conf
p=$(cat /run/m7/db.pid)
grep -B1 -A24 "^Size: *$(($(sed -n 's/^arena_mb=//p' /etc/m7/db.conf) * 1024)) kB" /proc/$p/smaps
printf 'thp_mode=madvise\narena_kb=<Size>\n' > /root/results/m7-diag.txt
```

Use your host's mode and the `Size` you read. The arena is 96 to 160 MiB and differs on every start.

## Task 2: Use huge pages

The host is in `madvise` mode, and the database does not ask (`hugepages=off`), so every query takes one fault per
4 KiB page: the arena in MiB times 256.

```sh
sed -i 's/^hugepages=.*/hugepages=on/' /etc/m7/db.conf
m7-ctl restart
grep -E 'AnonHugePages|VmFlags' /proc/$(cat /run/m7/db.pid)/smaps
```

The arena now shows `hg` in `VmFlags` and `AnonHugePages` close to its `Size`; faults drop to about one per 2 MiB.

## Apply it all

```sh
mira lab solution --apply
```
