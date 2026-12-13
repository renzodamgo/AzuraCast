#!/bin/bash
set -e
set -x

export DEBIAN_FRONTEND=noninteractive

apt-get update

# Run service setup for all setup scripts
for f in /bd_build/mariadb/setup/*.sh; do
  bash "$f" -H 
done
