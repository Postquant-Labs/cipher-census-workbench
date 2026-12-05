# T05: cert-manager issues Tidewell's certificates with RSA-2048 keys, from the
# tidewell-ca ClusterIssuer, at every stage. Read through the grant, and from
# the certificate app.tidewell.test serves.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell
host=app.tidewell.test
say "tidewell is at $(client_stage tidewell)"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 1. The ClusterIssuer is a CA issuer, and ready.
issuer=$(grant_kubectl "$client" get clusterissuer tidewell-ca -o json) \
  || fail "the grant cannot read the tidewell-ca ClusterIssuer"
ca_secret=$(jq -r '.spec.ca.secretName // empty' <<<"$issuer")
[ -n "$ca_secret" ] || fail "tidewell-ca is not a CA issuer: $(jq -c .spec <<<"$issuer")"
[ "$(jq -r '.status.conditions[]? | select(.type == "Ready") | .status' <<<"$issuer")" = True ] \
  || fail "tidewell-ca is not ready"
say "ClusterIssuer tidewell-ca issues from the CA in cert-manager/$ca_secret, and is ready"

# 2. Every Certificate asks it for an RSA-2048 key, and has one.
certs=$(grant_kubectl "$client" get certificates.cert-manager.io --all-namespaces -o json) \
  || fail "the grant cannot list Certificates"
[ "$(jq '.items | length' <<<"$certs")" -gt 0 ] || fail "there are no Certificates"
wrong=$(jq -c '[.items[] | select(
    .spec.privateKey.algorithm != "RSA" or .spec.privateKey.size != 2048
    or .spec.issuerRef.kind != "ClusterIssuer" or .spec.issuerRef.name != "tidewell-ca"
    or ([.status.conditions[]? | select(.type == "Ready") | .status] != ["True"]))
  | "\(.metadata.namespace)/\(.metadata.name)"]' <<<"$certs")
[ "$wrong" = "[]" ] || fail "Certificates that are not ready RSA-2048 from tidewell-ca: $wrong"
while read -r ns name secret; do
  grant_kubectl "$client" -n "$ns" get secret "$secret" -o jsonpath='{.data.tls\.crt}' \
    | base64 -d >"$work/$ns-$name.crt" || fail "the grant cannot read $ns/$secret"
  text=$(openssl x509 -noout -text -in "$work/$ns-$name.crt")
  grep -q 'Public Key Algorithm: rsaEncryption' <<<"$text" && grep -q 'Public-Key: (2048 bit)' <<<"$text" \
    || fail "$ns/$secret does not hold an RSA-2048 certificate"
  say "Certificate $ns/$name: spec RSA 2048 from ClusterIssuer tidewell-ca, ready; $ns/$secret holds an RSA-2048 certificate"
done < <(jq -r '.items[] | "\(.metadata.namespace) \(.metadata.name) \(.spec.secretName)"' <<<"$certs")

# 3. app.tidewell.test serves booking/app-tls's certificate: RSA-2048, signed
#    by the issuer's CA.
grant_kubectl "$client" -n cert-manager get secret "$ca_secret" -o jsonpath='{.data.tls\.crt}' \
  | base64 -d >"$work/ca.crt" || fail "the grant cannot read cert-manager/$ca_secret"
server_cert "$host" 443 >"$work/served.crt" || fail "$host presented no certificate"
cmp -s <(openssl x509 -outform DER -in "$work/served.crt") <(openssl x509 -outform DER -in "$work/booking-app-tls.crt") \
  || fail "$host does not serve the certificate in booking/app-tls"
openssl verify -CAfile "$work/ca.crt" "$work/served.crt" >/dev/null \
  || fail "$host's certificate is not signed by tidewell-ca's CA"
text=$(openssl x509 -noout -text -in "$work/served.crt")
grep -q 'Public-Key: (2048 bit)' <<<"$text" && grep -q rsaEncryption <<<"$text" \
  || fail "$host's certificate is not RSA-2048"
say "$host serves booking/app-tls's RSA-2048 certificate, signed by $(openssl x509 -noout -subject -in "$work/ca.crt")"
say "sha256 $(openssl x509 -noout -fingerprint -sha256 -in "$work/served.crt" | cut -d= -f2)"
