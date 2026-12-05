# H02: the SSH host keys on hv-app01 and hv-mail01 are RSA, at every stage.
# On each it is the only host key sshd serves, so every client that connects
# authenticates the host with RSA.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

say "harrow-vale is at $(client_stage harrow-vale)"

for host in hv-app01 hv-mail01; do
  # Ask for every host-key type OpenSSH knows; sshd answers each it has.
  keys=$(ssh-keyscan -T 5 -t rsa,ecdsa,ed25519 "$host" 2>/dev/null | grep -v '^#' || true)
  [ -n "$keys" ] || fail "$host's sshd served no host key"

  types=$(awk '{ print $2 }' <<<"$keys" | sort -u | xargs)
  [ "$types" = ssh-rsa ] || fail "$host's host keys are '$types', expected only ssh-rsa"

  say "$host's only host key is RSA:"
  say "  $(ssh-keygen -l -f - <<<"$keys")"
done
