#!/bin/sh
# Starts sshd alongside nginx. The nginx image's entrypoint runs the scripts in
# /docker-entrypoint.d/ and then execs nginx as PID 1; sshd detaches and keeps
# running. It logs to PID 1's stderr, the container's output (`make logs`):
# its per-connection children are re-executed, so /dev/stderr would not do.
set -eu
mkdir -p /run/sshd
/usr/sbin/sshd -t
/usr/sbin/sshd -E /proc/1/fd/2
echo "$0: sshd started"
