// SPDX-License-Identifier: Apache-2.0
#include <fcntl.h>
#include <pthread.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <time.h>
#include <unistd.h>

static const char *stats;

/* sleep to the next tick, without catching up after a long stall */
static void tick(struct timespec *next)
{
	struct timespec now;

	next->tv_nsec += 250000000;
	if (next->tv_nsec >= 1000000000) {
		next->tv_nsec -= 1000000000;
		next->tv_sec++;
	}
	clock_gettime(CLOCK_MONOTONIC, &now);
	if (now.tv_sec - next->tv_sec > 1)
		*next = now;
	clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, next, NULL);
}

static void *serve(void *arg)
{
	char tmp[512], line[64];
	unsigned long long requests = 0;
	time_t written = 0;
	struct timespec next;

	(void)arg;
	snprintf(tmp, sizeof(tmp), "%s", stats);
	for (char *s = strchr(tmp + 1, '/'); s; s = strchr(s + 1, '/')) {
		*s = '\0';
		mkdir(tmp, 0755);
		*s = '/';
	}
	snprintf(tmp, sizeof(tmp), "%s.tmp", stats);
	clock_gettime(CLOCK_MONOTONIC, &next);
	for (;;) {
		requests++;
		if (time(NULL) != written) {
			int fd = open(tmp, O_WRONLY | O_CREAT | O_TRUNC, 0644);

			written = time(NULL);
			if (fd >= 0) {
				int n = snprintf(line, sizeof(line), "requests=%llu ts=%lld\n",
						 requests, (long long)written);
				int ok = write(fd, line, n) == n;

				if (close(fd) == 0 && ok)
					rename(tmp, stats);
			}
		}
		tick(&next);
	}
	return NULL;
}

int main(void)
{
	const char *rate = getenv("LEAK_MB_MIN");
	double mb_min = rate ? atof(rate) : 30;
	size_t step;
	struct timespec next;
	pthread_t server;

	stats = getenv("STATS");
	if (!stats || !*stats)
		stats = "/run/m4/api.stats";
	if (mb_min <= 0)
		mb_min = 30;
	/* no huge pages: RSS must grow smoothly, not in 2 MiB steps */
	prctl(PR_SET_THP_DISABLE, 1, 0, 0, 0);
	step = (size_t)(mb_min * 1048576 / 240);
	if (pthread_create(&server, NULL, serve, NULL) != 0) {
		perror("pthread_create");
		return 1;
	}
	clock_gettime(CLOCK_MONOTONIC, &next);

	for (;;) {
		char *p = malloc(step);

		if (p)
			memset(p, 1, step);
		tick(&next);
	}
}
