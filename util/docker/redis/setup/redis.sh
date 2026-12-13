#!/bin/bash
set -e
set -x

apt-get install -y --no-install-recommends valkey-server valkey-tools

mkdir -p /run/redis
chown valkey:valkey /run/redis
