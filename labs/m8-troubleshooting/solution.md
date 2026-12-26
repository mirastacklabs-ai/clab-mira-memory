# M8 solution

Run these as root inside the node (if your current Docker context is not the one `mira lab status` names, add
`--context <that context>` after `docker`):

```sh
docker exec -it clab-mira-memory-m8-troubleshooting-node bash
```

## Task 1: Stop the leak spreading

`ps -o pid,rss,comm -C m4-api,m5-db,m8-backup` twice shows `m4-api` growing. It is in `/svc/api`, which has no
limit of its own.

```sh
echo 192M > /sys/fs/cgroup/svc/api/memory.high
echo 200M > /sys/fs/cgroup/svc/api/memory.max
```

## Task 2: Protect the database's cache

`cat /sys/fs/cgroup/svc/*/memory.pressure` shows the database stalling, and `memory.stat` shows the backup's
cgroup full of file cache. Cap the group that streams:

```sh
echo 64M > /sys/fs/cgroup/svc/backup/memory.max
```

The other accepted fix is `echo 320M > /sys/fs/cgroup/svc/db/memory.low`. The database reads its pages back by
itself in a few minutes. To do it sooner, read its file from inside its own cgroup (so the pages are charged to
it), at 4 MiB a second (the backup reads 8 and the database some):

```sh
sh -c 'echo $$ >/sys/fs/cgroup/svc/db/cgroup.procs
  i=0
  while [ "$i" -lt 288 ]; do
    dd if=/var/lib/m8/data.db of=/dev/null bs=1M skip="$i" count=4 status=none
    i=$((i + 4))
    sleep 1
  done'
```

## Task 3: Pick the right victim

In `/etc/m3/services.conf` set `-1000` for `m5-db` and `0` for `m4-api`, then make the running processes match.
Do not restart the database: a restart costs good seconds.

```sh
echo -1000 > /proc/$(pgrep -o -x m5-db)/oom_score_adj
echo 0 > /proc/$(pgrep -o -x m4-api)/oom_score_adj
```

## Task 4: Hold the SLO and report

Wait until the last 300 lines of `/run/m8/slo` are at least 90 % good, then write `/root/results/m8-report.txt`
with `leak=m4-api`, `evictor=m8-backup`, `victim=m5-db` and `leak_rate_mb_min=` the measured rate (MiB per
minute; the lab picks a rate from 45 to 110).

## Apply it all

```sh
mira lab solution --apply --yes
```
