# M3 solution

Get a shell on the node: `mira lab status` shows the container name, then

```sh
docker exec -it clab-mira-memory-m3-oom-killer-node bash
```

After `mira vm up` you need no `--context`. If your current Docker context is not the one `mira lab status`
names, add `--context <that context>` after `docker`.

## Task 1: Who died, and why?

```sh
cat /sys/fs/cgroup/svc/memory.max /sys/fs/cgroup/svc/memory.events
tail -n 20 /var/log/m3/run.log
for n in m3-db m3-cache m3-batch; do
  for p in $(pgrep -x $n); do echo "$n adj=$(cat /proc/$p/oom_score_adj) score=$(cat /proc/$p/oom_score)"; done
done
pid=$(sed -nE 's/^[0-9]+ exit name=m3-db pid=([0-9]+) status=[0-9]+ signal=9$/\1/p' /var/log/m3/run.log | tail -n 1)
printf 'victim=m3-db\nvictim_pid=%s\nprotected=m3-batch\n' "$pid" > /root/results/m3-oom.txt
```

The database holds 120 to 150 MiB, the cache 60 and the batch job grows to 220: more than the 320 MiB of `svc`. The
database is picked because it has `oom_score_adj` 500, and the batch job is spared because it has -900.

## Task 2: Protect the database

```sh
sed -i -E 's/^(m3-db[[:space:]]+)[+-]?[0-9]+/\1-1000/; s/^(m3-batch[[:space:]]+)[+-]?[0-9]+/\10/' /etc/m3/services.conf
pkill -TERM -x m3-db
pkill -TERM -x m3-batch
```

The supervisor restarts both with the new values. Any database value of -500 or lower and any batch value of 0 or
higher also works. Watch `memory.events`: `oom_kill` still rises, but the database keeps its PID and
`/run/m3/db.stats` keeps counting.

Writing `/proc/<pid>/oom_score_adj` alone is lost at the next restart. Raising `memory.max` or shrinking the batch job
hides the shortage instead of choosing who pays for it.

## Apply it all

```sh
mira lab solution --apply
```
