# SPDX-License-Identifier: Apache-2.0
# Course-wide template: every lab copies this file byte for byte (make lint checks).
CC ?= cc
CFLAGS = -O1 -g -fno-omit-frame-pointer -Wall -Wextra -pthread
LDLIBS = -lm
PREFIX ?= /usr/local/bin
BINS := $(patsubst %.c,%,$(wildcard *.c))

.PHONY: all install clean
all: $(BINS)

%: %.c
	$(CC) $(CFLAGS) $< $(LDLIBS) -o $@

install: all
	install -m 755 $(BINS) $(PREFIX)/

clean:
	rm -f $(BINS)
