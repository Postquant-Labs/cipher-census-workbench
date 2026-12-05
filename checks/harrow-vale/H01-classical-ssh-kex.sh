# H01: sshd on hv-app01 and hv-mail01 offers only classical key exchange at
# baseline. From mid-migration on, it offers the hybrid post-quantum
# mlkem768x25519-sha256 first, and a client that supports it agrees on it.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

hybrid=mlkem768x25519-sha256
stage=$(client_stage harrow-vale)
say "harrow-vale is at $stage"

for host in hv-app01 hv-mail01; do
  offered=$(ssh_server_kex "$host")
  [ -n "$offered" ] || fail "$host's sshd sent no key-exchange algorithms"
  say "$host's sshd offers: $(paste -sd, <<<"$offered")"
  # The sweeper's ssh client (OpenSSH 10) prefers mlkem768x25519-sha256 itself.
  negotiated=$(ssh_negotiated_kex "$host")
  say "the sweeper's ssh agrees on: ${negotiated:-nothing}"

  case $stage in
    baseline)
      # Post-quantum key exchange names carry mlkem or sntrup (OpenSSH's two).
      pq=$(grep -E 'mlkem|sntrup' <<<"$offered" || true)
      [ -z "$pq" ] || fail "$host's sshd offers post-quantum key exchange at baseline: $pq"
      [ -n "$negotiated" ] && ! grep -qE 'mlkem|sntrup' <<<"$negotiated" \
        || fail "the key exchange with $host was not classical: '${negotiated:-none}'"
      say "$host's key exchange is classical only"
      ;;
    mid-migration | migrated)
      [ "$(head -n1 <<<"$offered")" = "$hybrid" ] \
        || fail "$host's sshd does not offer $hybrid first at $stage"
      [ "$negotiated" = "$hybrid" ] \
        || fail "the key exchange with $host was '${negotiated:-none}', not $hybrid"
      say "$host offers and agrees on $hybrid"
      ;;
    *) fail "unknown stage for harrow-vale: $stage" ;;
  esac
done
