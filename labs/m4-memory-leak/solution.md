# M4 solution

Run these on the node. `mira lab status` shows the container name:

```sh
docker exec -it clab-mira-memory-m4-memory-leak-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Task 1: Find the leak

```sh
ps -o pid,rss,comm -C m4-api,m4-worker; sleep 60; ps -o pid,rss,comm -C m4-api,m4-worker
```

The worker is the bigger one at first and does not move. `m4-api` grows by 12 to 72 MiB per minute, different on
every start.

```sh
p=$(pgrep -o -x m4-api)
a=$(awk '$1 == "VmRSS:" {print $2}' /proc/$p/status); sleep 30
b=$(awk '$1 == "VmRSS:" {print $2}' /proc/$p/status)
printf 'pid=%s\nrate_mb_min=%s\n' "$p" $(( (b - a) * 2 / 1024 )) > /root/results/m4-leak.txt
```

## Task 2: Contain it

```sh
cat /proc/$p/cgroup
cat /sys/fs/cgroup/app/api/memory.max
echo 200M > /sys/fs/cgroup/app/api/memory.max
echo 192M > /sys/fs/cgroup/app/api/memory.high
cat /sys/fs/cgroup/app/api/memory.events.local
tail /var/log/m4/run.log
```

If the api already holds more than 200 MiB, writing `memory.max` kills it inside its group and `m4-run` starts a
new one. With only `memory.high`, an api above the limit is slowed down, its reports
come in bursts, and it still grows.

## Apply it all

```sh
mira lab solution --apply
```
