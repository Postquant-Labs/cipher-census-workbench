# The forge serves its repositories over HTTPS only, at
# https://forge.larkspur.test, with the committed certificate
# (throwaway-keys/forge/forge.larkspur.test.crt), signed by the committed
# workbench CA (throwaway-keys/workbench-ca.crt), which the sweeper trusts.
# So a sweep of a repository grant sees the same certificate on every
# bring-up (ADR-0002), and verifies it. Not a planted problem: the
# workbench's own infrastructure, which a sweep sees.
#
# Plain HTTP is not how anything reaches the forge: it answers on neither
# port 80 nor its old plain-HTTP port, 3000. The repository-token self-checks
# (grant-repo-token, unplanted-*, and the codebase ones) clone over HTTPS.
source "$(dirname "$0")/../lib.sh"

host=${FORGE_URL#https://}
port=443
# The workbench CA, as the sweeper's image installs it in its trust store.
ca_file=/usr/local/share/ca-certificates/workbench-ca.crt
# SHA-256 fingerprints of the committed certificates. Regenerating them
# changes the product's finding IDs, and must change these too.
forge_cert_sha256=7E:3F:95:AB:70:32:C8:A3:A5:73:76:17:43:C3:47:BF:D4:77:60:E9:34:20:28:0F:28:58:C2:2D:69:AF:D6:4D
ca_sha256=CB:B6:70:B6:FF:99:12:FD:30:25:2C:14:D0:08:BC:54:70:7E:60:7F:88:4A:E9:7A:24:F8:D3:1B:8F:18:8F:F1

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
fingerprint() { openssl x509 -noout -fingerprint -sha256 -in "$1" | cut -d= -f2; }

# 1. The forge serves the committed certificate as forge.larkspur.test.
server_cert "$host" "$port" >"$work/served.crt" || fail "$host:$port presented no certificate"
got=$(fingerprint "$work/served.crt")
[ "$got" = "$forge_cert_sha256" ] \
  || fail "$host:$port serves $(openssl x509 -noout -subject -issuer -in "$work/served.crt" | tr '\n' ' '), sha256 $got, not the committed forge.larkspur.test.crt ($forge_cert_sha256)"
say "$host:$port serves the committed certificate, sha256 $got"

# 2. The sweeper trusts the committed workbench CA, and the served
#    certificate verifies for forge.larkspur.test with that CA alone, and
#    with the sweeper's own trust store.
[ -s "$ca_file" ] || fail "the sweeper has no workbench CA at $ca_file"
got=$(fingerprint "$ca_file")
[ "$got" = "$ca_sha256" ] \
  || fail "the sweeper's workbench CA is $(openssl x509 -noout -subject -in "$ca_file"), sha256 $got, not the committed workbench-ca.crt ($ca_sha256)"
verify_with() { # LABEL [OPENSSL-ARGS...]
  local label=$1 out
  shift
  out=$({ openssl s_client -brief -connect "$host:$port" -servername "$host" "$@" \
            -verify_hostname "$host" -verify_return_error </dev/null 2>&1 || true; })
  grep -q '^Verification: OK' <<<"$out" \
    || fail "$host:$port's certificate does not verify for $host with $label: $out"
}
verify_with "the workbench CA alone" -CAfile "$ca_file" -no-CApath -no-CAstore
verify_with "the sweeper's trust store"
say "it verifies for $host with the committed workbench CA (sha256 $got), which the sweeper's trust store holds"

# 3. Over HTTPS, verifying the certificate, the forge answers.
out=$(curl -sS -o /dev/null -w '%{http_code}' "https://$host/api/healthz" 2>&1) \
  || fail "https://$host/api/healthz did not answer, verifying the certificate: $out"
[ "$out" = 200 ] || fail "https://$host/api/healthz answered HTTP $out"
say "https://$host/api/healthz answers 200, the certificate verified"

# 4. Plain HTTP is refused: nothing listens on port 80 or 3000 (curl's exit
#    code 7 is "failed to connect").
for plain in 80 3000; do
  rc=0
  out=$(curl -sS -o /dev/null --max-time 5 "http://$host:$plain/api/healthz" 2>&1) || rc=$?
  [ "$rc" -eq 7 ] || fail "http://$host:$plain did not refuse the connection (curl exit $rc): $out"
done
say "plain HTTP is refused: nothing listens on $host:80 or $host:3000"
