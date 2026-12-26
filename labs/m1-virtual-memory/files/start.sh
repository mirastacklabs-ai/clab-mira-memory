#!/bin/sh
# SPDX-License-Identifier: Apache-2.0
# M1 deploy-time setup: build the app and start it.
set -eu

mkdir -p /root/results /run/m1 /root/m1-virtual-memory-src
cp /opt/lab/src/* /root/m1-virtual-memory-src/
make -C /root/m1-virtual-memory-src install

pgrep -x m1-mapper >/dev/null || setsid -f m1-mapper </dev/null >>/var/log/m1-mapper.log 2>&1

mkdir -p /run/mira && touch /run/mira/ready
