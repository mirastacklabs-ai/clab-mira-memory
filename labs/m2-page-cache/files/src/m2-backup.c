// SPDX-License-Identifier: Apache-2.0
// The backup: read the archive from start to end. "--once": one pass at up to 64 MiB/s.
// Without it: a pass every 120 s at up to 16 MiB/s.
#include <fcntl.h>
#include <stdio.h>
#include <string.h>
#include <time.h>
#include <unistd.h>

#define ARCHIVE "/var/lib/m2/archive.dat"
#define CHUNK (64 * 1024)

static double now(void)
{
	struct timespec t;
	clock_gettime(CLOCK_MONOTONIC, &t);
	return t.tv_sec + t.tv_nsec / 1e9;
}

static int pass(double mib_per_s)
{
	static char buf[CHUNK];
	int fd = open(ARCHIVE, O_RDONLY);
	if (fd < 0) {
		perror(ARCHIVE);
		return 1;
	}
	double start = now(), done = 0;
	ssize_t n;
	while ((n = read(fd, buf, sizeof buf)) > 0) {
		done += n;
		double ahead = done / (mib_per_s * 1024 * 1024) - (now() - start);
		if (ahead > 0)
			usleep((useconds_t)(ahead * 1e6));
	}
	if (n < 0)
		perror(ARCHIVE);
	close(fd);
	return n < 0;
}

int main(int argc, char **argv)
{
	if (argc > 1 && strcmp(argv[1], "--once") == 0)
		return pass(64);
	for (;;) {
		sleep(120);
		pass(16);
	}
}
