// SPDX-License-Identifier: Apache-2.0
// Allocate and touch argv[1] MiB, create the file argv[2], hold the memory for at most 60 s.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)

int main(int argc, char **argv)
{
	size_t mib = argc > 1 ? strtoul(argv[1], NULL, 10) : 0;
	if (mib == 0 || argc < 3) {
		fprintf(stderr, "usage: m2-hog MIB DONEFILE\n");
		return 2;
	}
	alarm(60);
	unsigned char *p = malloc(mib * MIB);
	if (!p) {
		perror("malloc");
		return 1;
	}
	for (size_t i = 0; i < mib; i++) {
		memset(p + i * MIB, 1, MIB);
		usleep(10000);
	}
	FILE *done = fopen(argv[2], "w");
	if (!done || fclose(done) != 0) {
		perror(argv[2]);
		return 1;
	}
	pause();
	return 0;
}
