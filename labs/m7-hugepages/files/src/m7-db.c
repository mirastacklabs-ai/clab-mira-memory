// SPDX-License-Identifier: Apache-2.0
#define _GNU_SOURCE
#include <errno.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)
#define PAGE 4096UL
#define HUGE_SIZE (2 * MIB)
#define READS 100000
#define PERIOD_NS 500000000L

static void die(const char *what)
{
	perror(what);
	exit(1);
}

static void read_conf(const char *path, size_t *arena_mb, int *hugepages)
{
	char line[128];
	FILE *f = fopen(path, "r");
	if (!f)
		die(path);
	while (fgets(line, sizeof line, f)) {
		line[strcspn(line, "\r\n")] = '\0';
		if (strncmp(line, "arena_mb=", 9) == 0)
			*arena_mb = strtoul(line + 9, NULL, 10);
		else if (strncmp(line, "hugepages=", 10) == 0)
			*hugepages = strcmp(line + 10, "on") == 0;
	}
	fclose(f);
	if (*arena_mb < 2 || *arena_mb > 256) {
		fprintf(stderr, "%s: arena_mb must be 2 to 256\n", path);
		exit(1);
	}
}

static void write_file(const char *tmp, const char *path, const char *text)
{
	FILE *f = fopen(tmp, "w");
	if (!f || fputs(text, f) < 0 || fclose(f) != 0 || rename(tmp, path) != 0)
		die(path);
}

static void add_ns(struct timespec *t, long ns)
{
	t->tv_nsec += ns;
	while (t->tv_nsec >= 1000000000L) {
		t->tv_nsec -= 1000000000L;
		t->tv_sec++;
	}
}

static int before(const struct timespec *a, const struct timespec *b)
{
	return a->tv_sec < b->tv_sec || (a->tv_sec == b->tv_sec && a->tv_nsec < b->tv_nsec);
}

int main(void)
{
	size_t arena_mb = 0;
	int hugepages = 0;
	read_conf("/etc/m7/db.conf", &arena_mb, &hugepages);
	size_t len = arena_mb * MIB;
	size_t reserve = len + HUGE_SIZE + 2 * PAGE;

	char text[128];
	snprintf(text, sizeof text, "%ld\n", (long)getpid());
	write_file("/run/m7/db.pid.tmp", "/run/m7/db.pid", text);

	uint64_t x = 0x9e3779b97f4a7c15ULL ^ (uint64_t)getpid();
	volatile uint64_t sink = 0;
	unsigned long long ops = 0;
	time_t written = 0;
	struct timespec next, now;
	clock_gettime(CLOCK_MONOTONIC, &next);

	for (;;) {
		// The arena sits between inaccessible pages, so it stays one mapping of len bytes.
		unsigned char *res = mmap(NULL, reserve, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
		if (res == MAP_FAILED)
			die("mmap");
		unsigned char *arena = (unsigned char *)(((uintptr_t)res + PAGE + HUGE_SIZE - 1) & ~(HUGE_SIZE - 1));
		if (mprotect(arena, len, PROT_READ | PROT_WRITE) != 0)
			die("mprotect");
		if (hugepages && madvise(arena, len, MADV_HUGEPAGE) != 0)
			die("madvise");
		for (size_t off = 0; off < len; off += PAGE)
			arena[off] = (unsigned char)((off >> 12) | 1); // non-zero pages
		for (int i = 0; i < READS; i++) {
			x ^= x << 13;
			x ^= x >> 7;
			x ^= x << 17;
			uint64_t v;
			memcpy(&v, arena + (x % (len / 8)) * 8, sizeof v);
			sink += v;
		}

		ops++;
		time_t t = time(NULL);
		if (t != written) {
			snprintf(text, sizeof text, "ops=%llu ts=%lld\n", ops, (long long)t);
			write_file("/run/m7/stats.tmp", "/run/m7/stats", text);
			written = t;
		}

		// At most one query per period. The arena stays mapped while waiting.
		add_ns(&next, PERIOD_NS);
		clock_gettime(CLOCK_MONOTONIC, &now);
		if (before(&next, &now)) {
			next = now;
			add_ns(&next, PERIOD_NS / 2);
		}
		while (clock_nanosleep(CLOCK_MONOTONIC, TIMER_ABSTIME, &next, NULL) == EINTR)
			;
		if (munmap(res, reserve) != 0)
			die("munmap");
	}
}
