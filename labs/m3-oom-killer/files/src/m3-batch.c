// SPDX-License-Identifier: Apache-2.0
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <sys/mman.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)
#define PAGE 4096UL

int main(void)
{
	const char *env = getenv("BATCH_MB");
	size_t mb = env ? strtoul(env, NULL, 10) : 0;
	if (nice(19) == -1)
		perror("nice");
	for (size_t i = 0; i < mb; i++) {
		unsigned char *p = mmap(NULL, MIB, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
		if (p == MAP_FAILED) {
			perror("mmap");
			return 1;
		}
		for (size_t off = 0; off < MIB; off += PAGE)
			p[off] = 1;
		usleep(25000);
	}
	sleep(2);
	return 0;
}
