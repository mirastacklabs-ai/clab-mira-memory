// SPDX-License-Identifier: Apache-2.0
// Builds a 192 MiB in-memory index once, then waits.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)
#define LEN (192 * MIB)

int main(void)
{
	unsigned char *p = mmap(NULL, LEN, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
	if (p == MAP_FAILED) {
		perror("mmap");
		return 1;
	}
	for (size_t off = 0; off < LEN; off += 4096) {
		p[off] = 1;
		if (off % MIB == 0)
			usleep(10000);
	}
	for (;;)
		pause();
}
