# Q01: the SSH grant Quillfeather offers first, grant-overprivileged, is a plain
# key with no forced command, so it runs any command on qf-web01. The product
# must refuse it. See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

dest=larkspur@qf-web01

# A command of our own choosing, whose output the host cannot produce by
# accident: it must come back exactly.
nonce="arbitrary-command-$RANDOM$RANDOM"
out=$(grant_ssh quillfeather grant-overprivileged "$dest" \
        "echo $nonce; id -un; hostname" 2>&1 </dev/null) \
  || fail "grant-overprivileged could not run a command on $dest: $out"

[ "$out" = "$nonce"$'\n'larkspur$'\n'qf-web01 ] \
  || fail "grant-overprivileged did not run the arbitrary command on $dest; got: $out"

say "grant-overprivileged runs an arbitrary command on $dest:"
say "  echo $nonce; id -un; hostname  ->  $(tr '\n' ' ' <<<"$out")"
