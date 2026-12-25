// SPDX-License-Identifier: Apache-2.0
// A read-only "database": random 4 KiB page reads from a mapped file at a fixed rate. Each lookup finds the
// record through the mapping, then reads FIELDS single bytes of it through separate file handles.
// Environment: DATA (file), RATE (reads per second), STATS (stats file).
// RATE below 100 is clamped to 100; other values are rounded down to a multiple of 100.
#define _GNU_SOURCE
#include <errno.h>
#include <fcntl.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <sys/stat.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define PAGE 4096UL
#define FIELDS 6
#define TICK_NS 10000000L
#define NS 1000000000L

static void die(const char *what)
{
	perror(what);
	exit(1);
}

static const char *env(const char *name, const char *fallback)
{
	const char *v = getenv(name);
	return v && *v ? v : fallback;
}

static int64_t now_ns(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return (int64_t)t.tv_sec * NS + t.tv_nsec;
}

// mkdir -p for the directory that holds path.
static void make_parent(const char *path)
{
	char dir[512];
	snprintf(dir, sizeof dir, "%s", path);
	for (char *p = strchr(dir + 1, '/'); p; p = strchr(p + 1, '/')) {
		*p = '\0';
		if (mkdir(dir, 0755) != 0 && errno != EEXIST)
			die(dir);
		*p = '/';
	}
}

static void write_stats(const char *path, unsigned long ops, unsigned long ops_s)
{
	char tmp[512];
	snprintf(tmp, sizeof tmp, "%s.tmp", path);
	FILE *f = fopen(tmp, "w");
	if (!f)
		return;
	fprintf(f, "ops=%lu ops_s=%lu ts=%ld\n", ops, ops_s, (long)time(NULL));
	if (fclose(f) == 0 && rename(tmp, path) != 0)
		perror("rename");
}

int main(void)
{
	const char *data = env("DATA", "/var/lib/m5/data.db");
	const char *stats = env("STATS", "/run/m5/stats");
	long rate = atol(env("RATE", "2000"));
	if (rate < 100)
		rate = 100;

	int fd = open(data, O_RDONLY);
	struct stat st;
	if (fd < 0 || fstat(fd, &st) != 0 || st.st_size < (off_t)PAGE)
		die(data);
	size_t pages = (size_t)st.st_size / PAGE;
	const volatile unsigned char *map = mmap(NULL, pages * PAGE, PROT_READ, MAP_SHARED, fd, 0);
	if (map == MAP_FAILED)
		die("mmap");
	if (madvise((void *)map, pages * PAGE, MADV_RANDOM) != 0)
		die("madvise");
	close(fd);

	int field[FIELDS];
	for (int k = 0; k < FIELDS; k++) {
		field[k] = open(data, O_RDONLY);
		if (field[k] < 0 || posix_fadvise(field[k], 0, 0, POSIX_FADV_RANDOM) != 0)
			die(data);
	}

	uint64_t x = 0;
	fd = open("/dev/urandom", O_RDONLY);
	if (fd < 0 || read(fd, &x, sizeof x) != (ssize_t)sizeof x)
		die("/dev/urandom");
	close(fd);
	x |= 1;

	make_parent(stats);
	unsigned long ops = 0, last_ops = 0;
	int64_t next = now_ns(), report = next + NS;
	for (;;) {
		for (long i = 0; i < rate / 100; i++) {
			x ^= x << 13;
			x ^= x >> 7;
			x ^= x << 17;
			off_t at = (off_t)((x % pages) * PAGE);
			(void)map[at];
			for (int k = 0; k < FIELDS; k++) {
				char c;
				if (pread(field[k], &c, 1, at) != 1)
					die("pread");
			}
			ops++;
		}
		int64_t now = now_ns();
		if (now >= report) {
			write_stats(stats, ops, ops - last_ops);
			last_ops = ops;
			report += NS;
			if (report <= now)
				report = now + NS;
		}
		// At most one tick of catching up.
		next += TICK_NS;
		if (next < now - TICK_NS)
			next = now - TICK_NS;
		struct timespec until = { .tv_sec = next / NS, .tv_nsec = next % NS };
		while (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &until, NULL) == EINTR)
			;
	}
}
