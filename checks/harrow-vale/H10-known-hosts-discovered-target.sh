# H10: known_hosts on hv-app01 names hv-ftp01, a host that runs on the
# workbench but is in no access grant: a discovered target, which the product
# reports and never touches. At every stage.
#
# The sweeper has no shell on hv-app01 (its grant runs only the collector), so
# the file is proved where it lives and what it names is proved from here:
#
# - On hv-app01: its known_hosts is committed
#   (clients/harrow-vale/hosts/hv-app01/known_hosts) and baked into its image
#   at /root/.ssh/known_hosts. hv-app01's healthcheck runs
#   `ssh-keygen -F hv-ftp01` on that file and requires the entry's key to have
#   the fingerprint below, so hv-app01 is not healthy without it. The sweeper
#   starts only once hv-app01 is healthy, and `make stage` and `make reset`
#   wait until it is healthy again.
# - From the sweeper (this check): hv-ftp01 is reachable and serves the key
#   with that fingerprint, so the entry names a real host, by its real key; and
#   no grant the sweeper holds names it or gets into it.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=hv-ftp01
names='hv-ftp01|ftp\.harrowvale\.test'
# The fingerprint of the key hv-app01's known_hosts holds for hv-ftp01; the
# same value is in clients/harrow-vale/hosts/hv-app01/healthcheck.
known_fp=SHA256:HE8raoH7zn2D0zbz+q1K0eorj0r/6I/+7KBxziLjqLM
say "harrow-vale is at $(client_stage harrow-vale)"

# 1. hv-ftp01 is reachable from the sweeper, and serves the key hv-app01's
#    known_hosts holds for it, and no other.
keys=$(ssh-keyscan -T 5 -t rsa,ecdsa,ed25519 "$host" 2>/dev/null | grep -v '^#' || true)
[ -n "$keys" ] || fail "$host is not reachable from the sweeper: its sshd served no host key"
fps=$(ssh-keygen -l -f - <<<"$keys" | awk '{ print $2 }' | sort -u | xargs)
[ "$fps" = "$known_fp" ] \
  || fail "$host serves host keys '$fps', not the one hv-app01's known_hosts holds ($known_fp)"
say "$host is reachable and serves the key hv-app01's known_hosts names it with:"
say "  $(ssh-keygen -l -f - <<<"$keys")"

# 2. No grant names it: not the SSH grant keys (their comments included), the
#    repository tokens or the kubeconfigs the sweeper holds, for any client.
for dir in "$GRANTS_DIR" "$REPO_TOKENS_DIR" "$KUBECONFIGS_DIR"; do
  [ -n "$(ls -A "$dir" 2>/dev/null)" ] || fail "the sweeper holds no grants in $dir"
done
rc=0
named=$(grep -rlIiE "$names" "$GRANTS_DIR" "$REPO_TOKENS_DIR" "$KUBECONFIGS_DIR") || rc=$?
[ "$rc" -le 1 ] || fail "could not search the grants for $host (grep exit $rc)"
[ -z "$named" ] || fail "a grant names $host: $named"
say "no grant in $GRANTS_DIR, $REPO_TOKENS_DIR or $KUBECONFIGS_DIR names $host"

# 3. And no SSH grant gets into it: hv-ftp01 refuses every grant key, so no
#    authorized_keys on it lists one. (The product itself never connects.)
grants=0
for key in "$GRANTS_DIR"/*/*; do
  case $key in *.pub) continue ;; esac
  client=$(basename "$(dirname "$key")") grant=$(basename "$key")
  rc=0
  out=$(grant_ssh "$client" "$grant" -T "larkspur@$host" true 2>&1 </dev/null) || rc=$?
  [ "$rc" -ne 0 ] && grep -q 'Permission denied (publickey)' <<<"$out" \
    || fail "$client's $grant was not refused by $host (exit $rc): $out"
  grants=$((grants + 1))
done
[ "$grants" -gt 0 ] || fail "the sweeper holds no SSH grant keys in $GRANTS_DIR"
say "$host refuses every SSH grant key the sweeper holds ($grants): it is in no grant"
