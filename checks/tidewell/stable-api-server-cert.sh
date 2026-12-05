# The certificate Tidewell's API server serves as api.tidewell.test, and the
# cluster CA the grant's kubeconfig trusts, are the committed ones
# (clients/tidewell/throwaway-keys/cluster/api.tidewell.test.crt and
# kubernetes-ca.crt), so they are the same on every bring-up and a sweep of
# api.tidewell.test:6443 keeps its finding IDs (ADR-0002). Not a planted
# problem: the workbench's own infrastructure, which a sweep sees.
#
# kubeadm (run by kind inside the node) makes the cluster's PKI. It uses the
# committed CA, mounted where it looks, but issues its default API server
# certificate itself on every bring-up, for the node's address; the API
# server serves the committed certificate to a client that asks for
# api.tidewell.test by SNI, as the sweeper does. See
# clients/tidewell/cluster/kind.yaml and clients/tidewell/throwaway-keys/README.md.
#
# CI also compares the served certificate's fingerprint before and after a
# `make down` / `make up` cycle, and runs this check after it.
source "$(dirname "$0")/../lib.sh"

client=tidewell
host=api.tidewell.test
port=6443
# SHA-256 fingerprints of the committed certificates. Regenerating them
# changes the product's finding IDs, and must change these too.
api_cert_sha256=17:AA:92:AA:4B:52:B4:78:39:B0:6C:65:7B:74:0A:E5:79:99:DB:69:4F:F1:08:8E:F3:6C:30:18:9E:78:5E:88
ca_sha256=46:32:FC:0B:80:B3:DE:C2:50:BC:42:D7:17:FB:43:33:BF:6B:51:A0:ED:1A:7A:F1:0E:87:45:49:F8:7F:E6:16

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fingerprint() { openssl x509 -noout -fingerprint -sha256 -in "$1" | cut -d= -f2; }

# 1. The API server serves the committed certificate as api.tidewell.test.
server_cert "$host" "$port" >"$work/served.crt" || fail "$host:$port presented no certificate"
got=$(fingerprint "$work/served.crt")
[ "$got" = "$api_cert_sha256" ] \
  || fail "$host:$port serves $(openssl x509 -noout -subject -issuer -in "$work/served.crt" | xargs), sha256 $got, not the committed api.tidewell.test.crt ($api_cert_sha256)"
say "$host:$port serves the committed certificate, sha256 $got"

# 2. The grant's kubeconfig trusts the committed cluster CA.
grant_kubectl "$client" config view --raw --minify \
    -o jsonpath='{.clusters[0].cluster.certificate-authority-data}' \
  | base64 -d >"$work/ca.crt" || fail "the kubeconfig holds no cluster CA"
got=$(fingerprint "$work/ca.crt")
[ "$got" = "$ca_sha256" ] \
  || fail "the kubeconfig trusts $(openssl x509 -noout -subject -in "$work/ca.crt"), sha256 $got, not the committed kubernetes-ca.crt ($ca_sha256)"
say "the kubeconfig trusts the committed cluster CA, sha256 $got"

# 3. With that CA, the served certificate verifies for api.tidewell.test, and
#    the kubeconfig reaches the API server, verifying it.
out=$({ openssl s_client -brief -connect "$host:$port" -servername "$host" \
          -CAfile "$work/ca.crt" -verify_hostname "$host" -verify_return_error </dev/null 2>&1 || true; })
grep -q '^Verification: OK' <<<"$out" \
  || fail "$host:$port's certificate does not verify for $host with the kubeconfig's CA: $out"
who=$(grant_kubectl "$client" auth whoami -o jsonpath='{.status.userInfo.username}') \
  || fail "the kubeconfig does not reach the API server at $host:$port, verifying it"
say "it verifies for $host with the kubeconfig's CA, and the kubeconfig reaches the API server as $who"

# 4. kubeadm used the committed CA: the certificate it issued itself, which
#    the API server serves to a client sending no SNI, is signed by it. That
#    one is issued anew on every bring-up, for the node's address.
{ openssl s_client -connect "$host:$port" -noservername </dev/null 2>/dev/null || true; } \
  | openssl x509 -outform PEM >"$work/default.crt" || fail "$host:$port presented no certificate without SNI"
got=$(fingerprint "$work/default.crt")
[ "$got" != "$api_cert_sha256" ] || fail "without SNI, $host:$port serves the committed certificate, not kubeadm's"
openssl verify -CAfile "$work/ca.crt" "$work/default.crt" >/dev/null \
  || fail "kubeadm's API server certificate is not signed by the committed CA: kubeadm made a CA of its own"
say "without SNI it serves kubeadm's certificate for this bring-up ($(openssl x509 -noout -ext subjectAltName -in "$work/default.crt" | grep -o 'IP Address:[0-9.]*' | paste -sd' ' -)), signed by the committed CA, sha256 $got"
