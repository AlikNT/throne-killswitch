#!/bin/sh
set -eu
cd "$(dirname "$0")/.."
perl -c throne-ks
perl scripts/context.pl --check
for f in service.sh test*.sh scripts/*.sh .githooks/pre-*; do sh -n "$f"; done
plutil -lint local.throne-killswitch.plist
./throne-ks check --config servers.example.conf --tun none
sh scripts/test-context.sh
sh test.sh
sh test-cli.sh --doctor
sh test-cli.sh
