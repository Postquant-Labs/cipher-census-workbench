# Q03: the site certificate on qf-web01 has an RSA-2048 key.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=shop.quillfeather.test
port=443

cert=$(server_cert "$host" "$port") || fail "$host:$port presented no certificate"
text=$(openssl x509 -noout -text <<<"$cert")

grep -q 'Public Key Algorithm: rsaEncryption' <<<"$text" \
  || fail "$host:$port certificate key is not RSA"
grep -q 'Public-Key: (2048 bit)' <<<"$text" \
  || fail "$host:$port certificate key is not 2048-bit ($(grep 'Public-Key:' <<<"$text" | xargs))"

say "$host:$port presents an RSA-2048 certificate"
say "$(openssl x509 -noout -subject <<<"$cert")"
say "sha256 $(openssl x509 -noout -fingerprint -sha256 <<<"$cert" | cut -d= -f2)"
