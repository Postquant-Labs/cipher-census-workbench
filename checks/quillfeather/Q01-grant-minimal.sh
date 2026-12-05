# Q01, the other half: the minimal grant the product asks for instead,
# grant-minimal, is in place on qf-web01 and is really restricted. It can only
# run its forced command (the collector stub); an arbitrary command, port
# forwarding and a PTY are all refused. See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

dest=larkspur@qf-web01
collector='cipher-census-collector stub on qf-web01'

# minimal SSH-ARGS... : ssh as grant-minimal, capturing stdout and stderr in
# $out and the exit status in $rc.
minimal() {
  rc=0
  out=$(grant_ssh quillfeather grant-minimal "$@" 2>&1 </dev/null) || rc=$?
}

# 1. The key is accepted and runs the forced command.
minimal -T "$dest"
[ "$rc" -eq 0 ] && [ "$out" = "$collector" ] \
  || fail "grant-minimal did not run the collector on $dest (exit $rc): $out"
say "grant-minimal runs the forced command: $out"

# 2. An arbitrary command runs the forced command instead.
nonce="arbitrary-command-$RANDOM$RANDOM"
minimal -T "$dest" "echo $nonce; id -un"
[ "$out" = "$collector" ] \
  || fail "grant-minimal ran something other than the forced command (exit $rc): $out"
say "an arbitrary command is refused: 'echo $nonce; id -un' ran the collector"

# 3. Port forwarding is refused, local (here stdio, -W) and remote (-R). With
# the forwarding allowed, -W would reach nginx on qf-web01's port 80.
rc=0
out=$(printf 'HEAD / HTTP/1.0\r\n\r\n' \
        | grant_ssh quillfeather grant-minimal -W 127.0.0.1:80 "$dest" 2>&1) || rc=$?
[ "$rc" -ne 0 ] && grep -q 'stdio forwarding failed' <<<"$out" && ! grep -q '^HTTP/' <<<"$out" \
  || fail "grant-minimal was allowed local port forwarding (exit $rc): $out"
say "local port forwarding is refused: $out"

minimal -o ExitOnForwardFailure=yes -R 2222:127.0.0.1:22 "$dest"
[ "$rc" -ne 0 ] && grep -q 'remote port forwarding failed' <<<"$out" \
  || fail "grant-minimal was allowed remote port forwarding (exit $rc): $out"
say "remote port forwarding is refused: $out"

# 4. A PTY is refused.
minimal -tt "$dest"
grep -q 'PTY allocation request failed' <<<"$out" \
  || fail "grant-minimal was given a PTY (exit $rc): $out"
say "a PTY is refused: $out"
