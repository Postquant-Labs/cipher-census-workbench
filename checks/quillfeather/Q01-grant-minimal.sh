# Q01, the corrected grant: grant-minimal, the grant the product asks for in
# place of grant-overprivileged, is in place on qf-web01 and really restricted.
# It can only run its forced command (the collector stub); an arbitrary
# command, port forwarding and a PTY are all refused.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

dest=larkspur@qf-web01
stub_output='cipher-census-collector stub on qf-web01'

# ssh_minimal SSH-ARGS... : ssh as grant-minimal, reading the caller's stdin.
# Sets $out (stdout and stderr) and $rc (exit status).
ssh_minimal() {
  rc=0
  out=$(grant_ssh quillfeather grant-minimal "$@" 2>&1) || rc=$?
}

# 1. The key is accepted and runs the forced command.
ssh_minimal -T "$dest" </dev/null
[ "$rc" -eq 0 ] && [ "$out" = "$stub_output" ] \
  || fail "grant-minimal did not run the collector on $dest (exit $rc): $out"
say "grant-minimal runs the forced command: $out"

# 2. An arbitrary command is not run: the forced command runs instead.
nonce="arbitrary-command-$RANDOM$RANDOM"
ssh_minimal -T "$dest" "echo $nonce; id -un" </dev/null
[ "$out" = "$stub_output" ] \
  || fail "grant-minimal ran something other than the forced command (exit $rc): $out"
say "an arbitrary command is refused: 'echo $nonce; id -un' ran the collector"

# 3. Port forwarding is refused, local (here stdio, -W) and remote (-R). Were
# it allowed, -W would reach nginx on qf-web01's port 80.
ssh_minimal -W 127.0.0.1:80 "$dest" < <(printf 'HEAD / HTTP/1.0\r\n\r\n')
[ "$rc" -ne 0 ] && grep -q 'stdio forwarding failed' <<<"$out" && ! grep -q '^HTTP/' <<<"$out" \
  || fail "grant-minimal was allowed local port forwarding (exit $rc): $out"
say "local port forwarding is refused: $out"

ssh_minimal -o ExitOnForwardFailure=yes -R 2222:127.0.0.1:22 "$dest" </dev/null
[ "$rc" -ne 0 ] && grep -q 'remote port forwarding failed' <<<"$out" \
  || fail "grant-minimal was allowed remote port forwarding (exit $rc): $out"
say "remote port forwarding is refused: $out"

# 4. A PTY is refused (-tt forces the request even without a terminal).
ssh_minimal -tt "$dest" </dev/null
grep -q 'PTY allocation request failed' <<<"$out" \
  || fail "grant-minimal was given a PTY (exit $rc): $out"
say "a PTY is refused: $out"
