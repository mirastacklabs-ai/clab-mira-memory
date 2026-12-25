// SPDX-License-Identifier: Apache-2.0
// Read a size in MiB on stdin, allocate and touch it, create the file argv[1], hold the memory for at most 60 s.
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)

int main(int argc, char **argv)
{
	unsigned long mib = 0;
	if (argc < 2 || scanf("%lu", &mib) != 1 || mib == 0) {
		fprintf(stderr, "usage: echo MIB | m2-hog DONEFILE\n");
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
	FILE *done = fopen(argv[1], "w");
	if (!done || fclose(done) != 0) {
		perror(argv[1]);
		return 1;
	}
	pause();
	return 0;
}
