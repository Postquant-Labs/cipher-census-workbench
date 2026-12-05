# T06: notify-svc's internal mTLS uses an ECDSA P-256 key, in the TLS Secret
# notify/notify-mtls, at every stage (from mid-migration the presenter marks
# it accepted risk; the key does not change). Read through the grant, which
# may get Secrets.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell
say "tidewell is at $(client_stage tidewell)"

secret=$(grant_kubectl "$client" -n notify get secret notify-mtls -o json) \
  || fail "the grant cannot read the Secret notify/notify-mtls"
[ "$(jq -r .type <<<"$secret")" = kubernetes.io/tls ] \
  || fail "notify/notify-mtls is a $(jq -r .type <<<"$secret") Secret, not kubernetes.io/tls"
crt=$(jq -r '.data["tls.crt"]' <<<"$secret" | base64 -d)
key=$(jq -r '.data["tls.key"]' <<<"$secret" | base64 -d)

text=$(openssl x509 -noout -text <<<"$crt")
grep -q 'Public Key Algorithm: id-ecPublicKey' <<<"$text" && grep -q 'ASN1 OID: prime256v1' <<<"$text" \
  || fail "notify/notify-mtls's certificate is not ECDSA P-256"
grep -q 'ASN1 OID: prime256v1' <<<"$(openssl pkey -noout -text <<<"$key")" \
  || fail "notify/notify-mtls's key is not an EC P-256 key"
[ "$(openssl pkey -pubout <<<"$key")" = "$(openssl x509 -noout -pubkey <<<"$crt")" ] \
  || fail "notify/notify-mtls's key does not match its certificate"
say "notify/notify-mtls holds an ECDSA P-256 key and its certificate, $(openssl x509 -noout -subject <<<"$crt")"

# notify-svc uses it.
mounted=$(grant_kubectl "$client" -n notify get deployment notify-svc \
            -o jsonpath='{.spec.template.spec.volumes[*].secret.secretName}')
grep -qw notify-mtls <<<"$mounted" || fail "notify-svc does not mount notify-mtls (it mounts: '$mounted')"
say "notify-svc mounts it"
