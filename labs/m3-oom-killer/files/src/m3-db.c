// SPDX-License-Identifier: Apache-2.0
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)
#define PAGE 4096UL
#define STATS "/run/m3/db.stats"

int main(void)
{
	const char *env = getenv("DB_MB");
	size_t mb = env ? strtoul(env, NULL, 10) : 0;
	if (mb == 0)
		mb = 1;
	unlink(STATS);
	unsigned char *p = mmap(NULL, mb * MIB, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	if (p == MAP_FAILED) {
		perror("mmap");
		return 1;
	}
	for (size_t off = 0; off < mb * MIB; off += PAGE) {
		p[off] = 1;
		if (off % MIB == 0)
			usleep(10000);
	}
	for (unsigned long ops = 1;; ops++) {
		p[(ops * PAGE) % (mb * MIB)]++;
		FILE *f = fopen(STATS ".tmp", "w");
		if (f) {
			fprintf(f, "ops=%lu ts=%ld\n", ops, (long)time(NULL));
			if (fclose(f) == 0)
				rename(STATS ".tmp", STATS);
		}
		sleep(1);
	}
}
