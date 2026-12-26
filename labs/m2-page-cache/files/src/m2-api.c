// SPDX-License-Identifier: Apache-2.0
// The service: allocate and touch argv[1] MiB, then wait.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)

int main(int argc, char **argv)
{
	size_t mib = argc > 1 ? strtoul(argv[1], NULL, 10) : 0;
	if (mib == 0) {
		fprintf(stderr, "usage: m2-api MIB\n");
		return 2;
	}
	unsigned char *p = malloc(mib * MIB);
	if (!p) {
		perror("malloc");
		return 1;
	}
	for (size_t i = 0; i < mib; i++) {
		memset(p + i * MIB, 1, MIB);
		usleep(10000);
	}
	for (;;)
		pause();
}
