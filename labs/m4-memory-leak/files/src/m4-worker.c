// SPDX-License-Identifier: Apache-2.0
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>

int main(void)
{
	const char *mib = getenv("WORKER_MIB");
	size_t left = (size_t)(mib ? atoi(mib) : 200);

	for (; left > 0; left--) {
		char *p = malloc(1 << 20);

		if (!p) {
			perror("malloc");
			return 1;
		}
		memset(p, 1, 1 << 20);
		usleep(10000);
	}
	for (;;)
		pause();
}
