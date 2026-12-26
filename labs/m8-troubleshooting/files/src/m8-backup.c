// SPDX-License-Identifier: Apache-2.0
// Nightly-style backup: stream a file in 1 MiB blocks, read each block back several times to verify it, wrap around.
// Environment: ARCHIVE (file), STATS (stats file).
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define BLOCK (1UL << 20)
#define VERIFY_PASSES 15 /* the repeat reads come from the cache */
#define STEP_NS 125000000L /* 8 blocks a second */
#define NS 1000000000L

static unsigned char first[BLOCK], again[BLOCK];

static const char *env(const char *name, const char *fallback)
{
	const char *v = getenv(name);
	return v && *v ? v : fallback;
}

static void write_stats(const char *path, unsigned long long bytes)
{
	char tmp[512];
	snprintf(tmp, sizeof tmp, "%s.tmp", path);
	FILE *f = fopen(tmp, "w");
	if (!f)
		return;
	fprintf(f, "bytes=%llu ts=%lld\n", bytes, (long long)time(NULL));
	if (fclose(f) == 0 && rename(tmp, path) != 0)
		perror("rename");
}

int main(void)
{
	const char *archive = env("ARCHIVE", "/var/lib/m8/archive.dat");
	const char *stats = env("STATS", "/run/m8/backup.stats");
	int fd = open(archive, O_RDONLY);
	if (fd < 0) {
		perror(archive);
		return 1;
	}
	/* no readahead: under memory pressure it is thrown away unread and read again, past the pace */
	posix_fadvise(fd, 0, 0, POSIX_FADV_RANDOM);

	unsigned long long bytes = 0;
	off_t off = 0;
	time_t written = 0;
	struct timespec next, now;
	clock_gettime(CLOCK_MONOTONIC, &next);
	for (;;) {
		ssize_t n = pread(fd, first, BLOCK, off);
		if (n < 0 || (n == 0 && off == 0)) {
			perror(archive);
			return 1;
		}
		if (n == 0) {
			off = 0;
			continue;
		}
		for (int pass = 0; pass < VERIFY_PASSES; pass++)
			if (pread(fd, again, (size_t)n, off) != n || memcmp(first, again, (size_t)n) != 0) {
				fprintf(stderr, "verify failed at %lld\n", (long long)off);
				break;
			}
		off += n;
		bytes += (unsigned long long)n;
		if (time(NULL) != written) {
			written = time(NULL);
			write_stats(stats, bytes);
		}
		next.tv_nsec += STEP_NS;
		if (next.tv_nsec >= NS) {
			next.tv_nsec -= NS;
			next.tv_sec++;
		}
		/* no catching up after a stall: the read rate never exceeds the pace */
		clock_gettime(CLOCK_MONOTONIC, &now);
		if ((now.tv_sec - next.tv_sec) * NS + now.tv_nsec - next.tv_nsec > STEP_NS)
			next = now;
		while (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL) == EINTR)
			;
	}
}
