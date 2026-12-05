# T10, the negative control: pq.tidewell.test negotiates hybrid key exchange
# only (X25519MLKEM768), at every stage. ingress-nginx passes it through by
# SNI to pq-edge, an nginx on OpenSSL 3.5, which terminates it.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=pq.tidewell.test
hybrid=X25519MLKEM768
say "tidewell is at $(client_stage tidewell)"

group=$(tls_group "$host" 443)
[ "$group" = "$hybrid" ] || fail "$host agreed on '${group:-nothing}' with OpenSSL's default offer, not $hybrid"
say "offered OpenSSL's defaults, $host agrees on $group"

group=$(tls_group "$host" 443 -groups "$hybrid")
[ "$group" = "$hybrid" ] || fail "$host agreed on '${group:-nothing}' when offered only $hybrid"

# Offered every classical group and nothing else, it refuses.
classical=X25519:X448:P-256:P-384:P-521:ffdhe2048:ffdhe3072:ffdhe4096:ffdhe6144:ffdhe8192
group=$(tls_group "$host" 443 -groups "$classical")
[ -z "$group" ] || fail "$host agreed on the classical group $group"
say "offered only classical groups ($classical), it refuses"

# TLS 1.2 has no hybrid group, so it is refused too.
protocol=$(tls_protocol "$host" 443 -tls1_2)
[ -z "$protocol" ] || fail "$host accepted $protocol"
say "TLS 1.2 is refused: key exchange is hybrid only"

cert=$(server_cert "$host" 443) || fail "$host presented no certificate"
say "$host presents $(openssl x509 -noout -subject <<<"$cert")"
