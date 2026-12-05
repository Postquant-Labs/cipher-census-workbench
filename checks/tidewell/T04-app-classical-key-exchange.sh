# T04: app.tidewell.test negotiates only classical key exchange at baseline:
# ingress-nginx terminates it with the groups X25519 and P-256 (T03), though
# its OpenSSL 3.5 could offer X25519MLKEM768. From mid-migration on it
# negotiates hybrid (X25519MLKEM768) with a client that offers it, and still
# classical with one that does not.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=app.tidewell.test
stage=$(client_stage tidewell)
say "tidewell is at $stage"

case $stage in
  baseline)
    # The sweeper's OpenSSL 3.5 offers X25519MLKEM768 first; the endpoint
    # picks a classical group instead.
    group=$(tls_group "$host" 443)
    [ "$group" = X25519 ] || fail "$host agreed on '${group:-nothing}' with OpenSSL's default offer, not X25519"
    say "offered OpenSSL's defaults (X25519MLKEM768 first), $host agrees on $group"
    # Offered nothing but a hybrid group, it refuses the handshake.
    for hybrid in X25519MLKEM768 SecP256r1MLKEM768 SecP384r1MLKEM1024; do
      group=$(tls_group "$host" 443 -groups "$hybrid")
      [ -z "$group" ] || fail "$host agreed on $group when offered only $hybrid"
    done
    say "offered only a hybrid group (X25519MLKEM768, SecP256r1MLKEM768, SecP384r1MLKEM1024), it refuses"
    group=$(tls_group "$host" 443 -groups P-256)
    [ "$group" = prime256v1 ] || fail "$host agreed on '${group:-nothing}' when offered only P-256"
    say "offered only P-256, it agrees on $group: its groups are classical"
    ;;
  mid-migration | migrated)
    group=$(tls_group "$host" 443)
    [ "$group" = X25519MLKEM768 ] || fail "$host agreed on '${group:-nothing}' with OpenSSL's default offer, not X25519MLKEM768"
    say "offered OpenSSL's defaults (X25519MLKEM768 first), $host agrees on $group"
    # X25519MLKEM768 is its one hybrid group.
    group=$(tls_group "$host" 443 -groups X25519MLKEM768)
    [ "$group" = X25519MLKEM768 ] || fail "$host agreed on '${group:-nothing}' when offered only X25519MLKEM768"
    for hybrid in SecP256r1MLKEM768 SecP384r1MLKEM1024; do
      group=$(tls_group "$host" 443 -groups "$hybrid")
      [ -z "$group" ] || fail "$host agreed on $group when offered only $hybrid"
    done
    say "offered only X25519MLKEM768 it agrees; offered only SecP256r1MLKEM768 or SecP384r1MLKEM1024, it refuses"
    # Classical clients are still served.
    group=$(tls_group "$host" 443 -groups P-256)
    [ "$group" = prime256v1 ] || fail "$host agreed on '${group:-nothing}' when offered only P-256"
    say "offered only P-256, it still agrees on $group, for clients without hybrid"
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac
