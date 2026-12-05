# H04: the certificate in hv-app01's Tomcat JKS keystore has an RSA-2048 key,
# at every stage.
#
# The sweeper does not hold the keystore (the product would read it through
# the grant's collector, which is not in this repository), so the check reads
# what the keystore makes Tomcat serve: keytool fetches the certificate from
# dispatch.harrowvale.test:8443 and reports its key. The certificate's SHA-256
# fingerprint must be the one in the committed keystore,
# clients/harrow-vale/throwaway-keys/hv-app01/dispatch.jks, as
# `keytool -list -v` prints it there (see that directory's README). A Tomcat
# JSSE connector serves only the certificate from its keystore, so a match
# shows that certificate is the keystore's.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=dispatch.harrowvale.test
port=8443
keystore_sha256=97:FB:08:8D:45:7B:68:18:ED:7D:BD:A7:06:6E:78:E3:AB:23:5B:AB:0A:23:BA:EF:BA:23:46:0B:21:C0:22:67
say "harrow-vale is at $(client_stage harrow-vale)"

out=$(keytool -printcert -sslserver "$host:$port" 2>&1) \
  || fail "keytool could not fetch the certificate from $host:$port: $out"

# The leaf is the first certificate keytool prints.
leaf=$(awk '/^Certificate #1/ { exit } { print }' <<<"$out")
grep -q 'Subject Public Key Algorithm: 2048-bit RSA key' <<<"$leaf" \
  || fail "$host:$port's certificate key is not RSA-2048: $(grep 'Subject Public Key Algorithm' <<<"$leaf" || echo none)"
sha256=$(sed -n 's/^[[:space:]]*SHA256: //p' <<<"$leaf" | head -n1)
[ "$sha256" = "$keystore_sha256" ] \
  || fail "$host:$port serves certificate $sha256, not the keystore's $keystore_sha256"

say "$host:$port serves the keystore's RSA-2048 certificate:"
grep -E '^(Owner|Signature algorithm name|Subject Public Key Algorithm):' <<<"$leaf" \
  | while read -r line; do say "  $line"; done
say "  SHA256: $sha256"
