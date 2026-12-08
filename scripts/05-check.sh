#!/usr/bin/env bash
# Full integrity check (reads ALL data: slow and may cost egress).
source "$(dirname "$0")/lib.sh"
restic check --read-data
