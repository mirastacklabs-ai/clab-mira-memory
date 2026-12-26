// SPDX-License-Identifier: Apache-2.0
#define _GNU_SOURCE
#include <fcntl.h>
#include <malloc.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <sys/prctl.h>
#include <sys/stat.h>
#include <sys/types.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)
#define PAGE 4096UL
#define SHARED_LEN (16 * MIB)
#define HEAP_CHUNK (64 * 1024)

static void die(const char *what)
{
	perror(what);
	exit(1);
}

// Touch [p, p+len) at no more than 1 MiB per 10 ms.
static void touch(unsigned char *p, size_t len)
{
	for (size_t off = 0; off < len; off += PAGE) {
		p[off] = 1;
		if (off % MIB == 0)
			usleep(10000);
	}
}

// A private anonymous region between two inaccessible pages, so that it stays
// one mapping of exactly len bytes.
static unsigned char *fenced(size_t len)
{
	unsigned char *base = mmap(NULL, len + 2 * PAGE, PROT_NONE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	if (base == MAP_FAILED)
		die("mmap");
	if (mprotect(base + PAGE, len, PROT_READ | PROT_WRITE) != 0)
		die("mprotect");
	return base + PAGE;
}

static void make_table(const char *path, size_t len)
{
	static unsigned char buf[MIB];
	int in = open("/dev/urandom", O_RDONLY);
	int out = open(path, O_WRONLY | O_CREAT | O_TRUNC, 0644);
	if (in < 0 || out < 0)
		die(path);
	for (size_t done = 0; done < len; done += MIB) {
		if (read(in, buf, MIB) != (ssize_t)MIB || write(out, buf, MIB) != (ssize_t)MIB)
			die(path);
		usleep(10000);
	}
	close(in);
	close(out);
}

int main(void)
{
	uint16_t r[4];
	int fd = open("/dev/urandom", O_RDONLY);
	if (fd < 0 || read(fd, r, sizeof r) != (ssize_t)sizeof r)
		die("/dev/urandom");
	close(fd);
	size_t big_len = (48 + r[0] % 32) * MIB;
	size_t percent = 25 + r[1] % 51;
	size_t file_len = (8 + r[2] % 8) * MIB;

	mallopt(M_MMAP_THRESHOLD, (int)MIB);

	mkdir("/var/lib/m1", 0755);
	make_table("/var/lib/m1/table.dat", file_len);
	fd = open("/var/lib/m1/table.dat", O_RDONLY);
	if (fd < 0)
		die("table.dat");
	volatile unsigned char *table = mmap(NULL, file_len, PROT_READ, MAP_SHARED, fd, 0);
	if (table == MAP_FAILED)
		die("mmap table");
	close(fd);
	unsigned sum = 0;
	for (size_t off = 0; off < file_len; off += PAGE)
		sum += table[off];

	unsigned char *big = fenced(big_len);
	// The child does not get this region, so it stays private to this process.
	if (madvise(big, big_len, MADV_DONTFORK) != 0)
		die("madvise");
	touch(big, big_len / PAGE * percent / 100 * PAGE);

	for (size_t done = 0; done < 4 * MIB; done += HEAP_CHUNK) {
		unsigned char *chunk = malloc(HEAP_CHUNK);
		if (!chunk)
			die("malloc");
		memset(chunk, (int)(sum & 0xff), HEAP_CHUNK);
		if (done % MIB == 0)
			usleep(10000);
	}

	unsigned char *shared = mmap(NULL, SHARED_LEN, PROT_READ | PROT_WRITE, MAP_SHARED | MAP_ANONYMOUS, -1, 0);
	if (shared == MAP_FAILED)
		die("mmap shared");
	touch(shared, SHARED_LEN);

	int done[2];
	if (pipe(done) != 0)
		die("pipe");
	pid_t child = fork();
	if (child < 0)
		die("fork");
	if (child == 0) {
		close(done[0]);
		prctl(PR_SET_NAME, "m1-peer", 0, 0, 0);
		touch(shared, SHARED_LEN);
		if (write(done[1], "x", 1) != 1)
			die("pipe");
		close(done[1]);
		for (;;)
			pause();
	}
	close(done[1]);
	char c;
	if (read(done[0], &c, 1) != 1)
		die("peer");
	close(done[0]);

	FILE *state = fopen("/run/m1/state", "w");
	if (!state || fputs("ready\n", state) < 0 || fclose(state) != 0)
		die("/run/m1/state");
	for (;;)
		pause();
}
