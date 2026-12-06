# T11: booking-api's image is built on Node 22.19.0, whose bundled OpenSSL
# 3.0 has no ML-KEM (OpenSSL added it in 3.5), so the service's own TLS
# cannot negotiate hybrid key exchange; at baseline and mid-migration. At
# migrated the image is built on Node 24.11.1, whose OpenSSL 3.5 has it (a
# resolved finding). Nothing in the repository says so, at any stage: its
# package.json's engines allows ">=22", and it holds no Dockerfile.
#
# Proved on what runs: the grant shows the booking-api Deployment running an
# image built from the stage's codebase, and the running booking-api reports
# its Node and OpenSSL versions, and the commit it was built from, at
# https://app.tidewell.test/version (verified with Tidewell's CA, read through
# the grant from the app-tls Secret).
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell booking-api "$work/booking-api"
head=$(git -C "$work/booking-api" rev-parse HEAD)

say "the repository does not say which Node release runs it:"
engines=$(jq -r '.engines.node // empty' "$work/booking-api/package.json")
[ "$engines" = '>=22' ] || fail "booking-api's package.json engines.node is '$engines', not >=22"
say "  package.json engines.node: $engines"
found=$(cd "$work/booking-api" && find . -path ./.git -prune -o \
          \( -iname 'Dockerfile*' -o -iname 'Containerfile*' -o -name .nvmrc -o -name .node-version \) -print)
[ -z "$found" ] || fail "booking-api's repository names its runtime after all: $found"
say "  no Dockerfile, Containerfile, .nvmrc or .node-version"

prove_staged_workload tidewell booking booking-api "$head"

ca=$work/tidewell-ca.crt
grant_kubectl tidewell -n booking get secret app-tls -o jsonpath='{.data.ca\.crt}' | base64 -d >"$ca" \
  || fail "the grant cannot read booking/app-tls's CA"
version=$(curl -sS --fail --max-time 10 --cacert "$ca" https://app.tidewell.test/version) \
  || fail "https://app.tidewell.test/version did not answer"
say "the running booking-api reports: $version"
revision=$(jq -r '.revision // empty' <<<"$version")
node=$(jq -r '.node // empty' <<<"$version")
openssl=$(jq -r '.openssl // empty' <<<"$version")
[ "$revision" = "$head" ] \
  || fail "the running booking-api was built from '$revision', not tidewell/booking-api's $stage head $head"

# OpenSSL's version, as MAJOR.MINOR.PATCH and any suffix (3.0.17, 3.0.15+quic).
[[ $openssl =~ ^([0-9]+)\.([0-9]+)\.[0-9]+ ]] || fail "booking-api reports no OpenSSL version: '$openssl'"
major=${BASH_REMATCH[1]} minor=${BASH_REMATCH[2]}
if [ "$major" -gt 3 ] || { [ "$major" -eq 3 ] && [ "$minor" -ge 5 ]; }; then mlkem=yes; else mlkem=no; fi

case $stage in
  baseline | mid-migration)
    [ "$node" = 22.19.0 ] || fail "booking-api runs on Node $node, not 22.19.0"
    [ "$mlkem" = no ] || fail "booking-api's OpenSSL $openssl has ML-KEM already at $stage"
    say "booking-api runs Node $node with OpenSSL $openssl: no ML-KEM (OpenSSL 3.5 added it), so no hybrid key exchange"
    ;;
  migrated)
    [ "$node" = 24.11.1 ] || fail "booking-api runs on Node $node, not 24.11.1"
    [ "$mlkem" = yes ] || fail "booking-api's OpenSSL $openssl has no ML-KEM at migrated"
    say "booking-api runs Node $node with OpenSSL $openssl, which has ML-KEM (X25519MLKEM768)"
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac
