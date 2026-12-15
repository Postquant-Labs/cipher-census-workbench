# H11: the Tomcat connector on hv-app01 (dispatch.harrowvale.test:8443) accepts
# TLS 1.2 handshakes with static-RSA key exchange (TLS_RSA_* suites, which have
# no forward secrecy) at baseline and mid-migration. They outlive H03: TLS 1.0
# and 1.1 go at mid-migration, these suites stay. At migrated they are refused,
# and TLS 1.2 still works, with ECDHE.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=dispatch.harrowvale.test
port=8443
stage=$(client_stage harrow-vale)
say "harrow-vale is at $stage"

# tls12_with CIPHERS: prints openssl s_client's report of a TLS 1.2 handshake
# with the dispatch endpoint offering only CIPHERS (an OpenSSL cipher list).
tls12_with() {
  { openssl s_client -connect "$host:$port" -servername "$host" \
      -tls1_2 -cipher "$1" </dev/null 2>&1 || true; }
}
# negotiated OUT: prints the cipher suite in OUT, or nothing if none was agreed.
negotiated() {
  sed -n 's/^ *Cipher *: *//p' <<<"$1" | head -n1 | grep -v '^0000$' || true
}

# One static-RSA suite, TLS_RSA_WITH_AES_128_GCM_SHA256 (OpenSSL's name for
# it), offered alone: the server can only take it or refuse.
rsa_suite=AES128-GCM-SHA256
out=$(tls12_with "$rsa_suite")
cipher=$(negotiated "$out")

case $stage in
  baseline | mid-migration)
    [ "$cipher" = "$rsa_suite" ] \
      || fail "$host:$port refused TLS 1.2 with only $rsa_suite at $stage: $(grep -iE 'error|alert' <<<"$out" | head -n3)"
    # Static RSA has no ephemeral key: the client encrypts the premaster
    # secret to the certificate's RSA key, so the server sends no temp key.
    # OpenSSL 3.5 calls it "Peer Temp Key"; older versions "Server Temp Key".
    ! grep -qE '^(Peer|Server) Temp Key:' <<<"$out" \
      || fail "$host:$port sent an ephemeral key with $rsa_suite: $(grep -E 'Temp Key:' <<<"$out")"
    say "$host:$port accepts TLS 1.2 with only $rsa_suite: static-RSA key exchange, no ephemeral key"
    ;;
  migrated)
    [ -z "$cipher" ] || fail "$host:$port accepted TLS 1.2 with only $rsa_suite at $stage"
    say "$host:$port refuses TLS 1.2 with only $rsa_suite"
    # The refusal is the suite's, not TLS 1.2's: with ECDHE it is accepted.
    group=$(tls_group "$host" "$port" -tls1_2 -cipher ECDHE)
    [ -n "$group" ] || fail "$host:$port refused TLS 1.2 with ECDHE suites too"
    say "$host:$port accepts TLS 1.2 with ECDHE, on $group"
    ;;
  *) fail "unknown stage for harrow-vale: $stage" ;;
esac
