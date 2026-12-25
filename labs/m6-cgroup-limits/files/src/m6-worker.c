// SPDX-License-Identifier: Apache-2.0
// Batch job loop: take JOB_MB MiB, hold it, give it back, count the job.
#define _GNU_SOURCE
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/mman.h>
#include <time.h>
#include <unistd.h>

#define MIB (1024UL * 1024UL)
#define JOBS "/run/m6/jobs"

static unsigned long read_jobs(void)
{
	unsigned long n = 0;
	FILE *f = fopen(JOBS, "r");
	if (f) {
		if (fscanf(f, "jobs=%lu", &n) != 1)
			n = 0;
		fclose(f);
	}
	return n;
}

static void write_jobs(unsigned long n)
{
	FILE *f = fopen(JOBS ".tmp", "w");
	if (!f) {
		perror(JOBS ".tmp");
		exit(1);
	}
	fprintf(f, "jobs=%lu ts=%lld\n", n, (long long)time(NULL));
	if (fclose(f) != 0 || rename(JOBS ".tmp", JOBS) != 0) {
		perror(JOBS);
		exit(1);
	}
}

int main(void)
{
	const char *env = getenv("JOB_MB");
	unsigned long mb = env ? strtoul(env, NULL, 10) : 0;
	if (mb == 0 || mb > 512) {
		fprintf(stderr, "m6-worker: set JOB_MB (1-512)\n");
		return 2;
	}
	unsigned long jobs = read_jobs();
	write_jobs(jobs);
	for (;;) {
		unsigned char *p = mmap(NULL, mb * MIB, PROT_READ | PROT_WRITE, MAP_PRIVATE | MAP_ANONYMOUS, -1, 0);
		if (p == MAP_FAILED) {
			perror("mmap");
			return 1;
		}
		for (unsigned long i = 0; i < mb; i++) {
			memset(p + i * MIB, 1, MIB);
			usleep(10000);
		}
		sleep(1);
		munmap(p, mb * MIB);
		sleep(1);
		write_jobs(++jobs);
	}
}
