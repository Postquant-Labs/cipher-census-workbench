# H13: hv-customs01, Harrow & Vale's customs-filing gateway
# (customs.harrowvale.test:443), runs in FIPS mode on an OpenSSL FIPS provider
# built from OpenSSL 3.5.5's source, which no CMVP certificate covers, at
# every stage. nginx's own TLS settings are its defaults, and OpenSSL's, which
# include ChaCha20-Poly1305 and X25519: the endpoint refuses them because the
# FIPS provider, the host's only source of ciphers and key exchange, offers
# neither as approved, and accepts what it does offer (AES-GCM, P-256 and
# P-384, and X25519MLKEM768, for its ML-KEM-768).
#
# That proves FIPS mode, not which provider: a validated one would behave the
# same. The sweeper cannot run anything on the host (its grant runs only the
# collector), so hv-customs01's healthcheck is what proves the provider is
# the unvalidated build: `openssl list -providers -verbose`, run there as the
# grant's account, shows the FIPS provider active, as version and build 3.5.5,
# and no default provider. The sweeper starts only once that host is healthy
# (compose.yaml), and docker keeps running the healthcheck.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=customs.harrowvale.test
port=443
say "harrow-vale is at $(client_stage harrow-vale); nothing on $host changes between stages"

# handshake S_CLIENT-ARGS...: prints openssl s_client's brief report of a
# handshake with the gateway offering only what S_CLIENT-ARGS allow.
handshake() {
  { openssl s_client -brief -connect "$host:$port" -servername "$host" "$@" </dev/null 2>&1 || true; }
}
# suite OUT: prints the cipher suite agreed in OUT, or nothing if refused.
suite() { sed -n 's/^Ciphersuite: *//p' <<<"$1" | head -n1; }

# refused WHAT S_CLIENT-ARGS...: the gateway refuses a handshake offering only
# WHAT, with a handshake-failure alert (not, say, a connection error).
refused() {
  local what=$1 out
  shift
  out=$(handshake "$@")
  [ -z "$(suite "$out")" ] || fail "$host:$port accepted $what in FIPS mode: $(suite "$out")"
  grep -q 'alert handshake failure' <<<"$out" \
    || fail "$host:$port did not refuse $what with a handshake failure: $(grep -iE 'error|alert' <<<"$out" | head -n3)"
  say "$host:$port refuses $what: handshake failure"
}

# accepted WHAT WANT-SUITE WANT-GROUP S_CLIENT-ARGS...: the gateway accepts a
# handshake offering only WHAT, agreeing on WANT-SUITE (a regex) and the
# key-exchange group WANT-GROUP.
accepted() {
  local what=$1 want_suite=$2 want_group=$3 out cipher group
  shift 3
  out=$(handshake "$@")
  cipher=$(suite "$out")
  group=$(tls_group "$host" "$port" "$@")
  grep -qE "^($want_suite)\$" <<<"$cipher" \
    || fail "$host:$port did not accept $what with $want_suite: '${cipher:-refused}' $(grep -iE 'error|alert' <<<"$out" | head -n3)"
  [ "$group" = "$want_group" ] || fail "$host:$port agreed on '${group:-nothing}' for $what, not $want_group"
  say "$host:$port accepts $what: $cipher on $group"
}

# What FIPS mode disallows: ChaCha20-Poly1305, in TLS 1.3 and 1.2, and the
# X25519 and X448 groups, all in nginx's and OpenSSL's defaults.
refused 'TLS 1.3 with only ChaCha20-Poly1305' -tls1_3 -ciphersuites TLS_CHACHA20_POLY1305_SHA256
refused 'TLS 1.2 with only ChaCha20-Poly1305' -tls1_2 -cipher ECDHE-ECDSA-CHACHA20-POLY1305
refused 'TLS 1.3 with only X25519' -tls1_3 -groups X25519
refused 'TLS 1.3 with only X448' -tls1_3 -groups X448

# The TLS 1.3 suites the FIPS provider offers.
aes_gcm='TLS_AES_(128|256)_GCM_SHA(256|384)'

# What it allows: AES-GCM, on P-256, P-384 and the ML-KEM hybrid.
accepted 'TLS 1.3 with only AES-128-GCM' TLS_AES_128_GCM_SHA256 prime256v1 \
  -tls1_3 -ciphersuites TLS_AES_128_GCM_SHA256 -groups P-256
accepted 'TLS 1.3 with only P-384' "$aes_gcm" secp384r1 -tls1_3 -groups P-384
accepted 'TLS 1.3 with only X25519MLKEM768' "$aes_gcm" X25519MLKEM768 \
  -tls1_3 -groups X25519MLKEM768
accepted 'TLS 1.2 with only ECDHE-ECDSA-AES128-GCM-SHA256' ECDHE-ECDSA-AES128-GCM-SHA256 prime256v1 \
  -tls1_2 -cipher ECDHE-ECDSA-AES128-GCM-SHA256
# Offered X25519 first and P-256 second, it takes P-256 (asking the client
# again, by a HelloRetryRequest): X25519 is passed over, not merely unpreferred.
accepted 'TLS 1.3 with X25519 then P-256' "$aes_gcm" prime256v1 \
  -tls1_3 -groups X25519:P-256
