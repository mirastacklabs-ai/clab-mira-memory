# M6 solution

Run these on the node (`docker exec -it clab-mira-memory-m6-cgroup-limits-node bash`).

## Task 1: Measure the need

```sh
cd /sys/fs/cgroup/app
cat memory.max memory.events             # 96 MiB; oom_kill keeps rising
tail -5 /var/log/m6/run.log              # status 137: killed
echo 512M > memory.max                   # out of the way, for measuring
watch -n1 cat /run/m6/jobs               # wait for the counter to rise
echo $(( $(cat memory.peak) / 1048576 )) # one job's peak, MiB
printf 'oom_kills=%s\npeak_mb=%s\n' "$(awk '$1 == "oom_kill" {print $2}' memory.events)" \
  "$(( $(cat memory.peak) / 1048576 ))" > /root/results/m6-diag.txt
```

The peak is about 121 to 153 MiB; it differs from start to start.

## Task 2: Fit the limit

With a peak of `P` MiB, leave room above it and put the brake in between, for example:

```sh
P=$(( $(cat memory.peak) / 1048576 ))
echo $((P + 64))M > memory.max
echo $((P + 24))M > memory.high
sleep 70; cat memory.events; cat /run/m6/jobs
```

`oom_kill` and `high` stay still and the job counter rises by about 17 a minute.

## Apply it all

```sh
mira lab solution --apply
```
