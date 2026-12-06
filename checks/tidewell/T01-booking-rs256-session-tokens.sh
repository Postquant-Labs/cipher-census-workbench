# T01: booking-api signs its session tokens with RS256 (jsonwebtoken), at
# every stage, on the same lines: no release of the library offers a
# post-quantum algorithm, so the fix is blocked. The interim action is the
# tokens' lifetime, 24h at baseline and 1h from mid-migration on, on the same
# line. Proved on the codebase as the sweeper sees it: cloned from the forge
# with Tidewell's repository token, at the head the client's stage says. And
# in the cluster, through the grant: the booking-api Deployment runs an image
# built from that head, ready, and signs with the RSA-2048 key in the
# booking-jwt Secret.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell booking-api "$work/booking-api"
cd "$work/booking-api"

file=src/auth/tokens.js

say "booking-api depends on jsonwebtoken:"
line_at . package.json 16 '"jsonwebtoken": "9\.0\.2"'
dep=$(jq -r '.dependencies.jsonwebtoken // empty' package.json)
[ "$dep" = 9.0.2 ] || fail "package.json's dependencies name jsonwebtoken '$dep', not 9.0.2"

say "and signs and verifies session tokens with it, with ALGORITHM, RS256:"
line_at . "$file" 7 "require\('jsonwebtoken'\)"
line_at . "$file" 13 "^const ALGORITHM = 'RS256';"
line_at . "$file" 19 'jwt\.sign\('
line_at . "$file" 20 'algorithm: ALGORITHM,'
line_at . "$file" 28 'jwt\.verify\('
line_at . "$file" 29 'algorithms: \[ALGORITHM\]'

# Nothing else in the codebase signs a token, or names another algorithm.
signers=$({ grep -rlE 'jwt\.sign\(' src || true; } | xargs)
[ "$signers" = "$file" ] || fail "tokens are signed in '$signers', expected only $file"
algs=$({ grep -rhoE "['\"\`]((HS|RS|ES|PS)(256|384|512)|EdDSA|ML-DSA[^'\"\`]*)['\"\`]" src || true; } \
  | tr -d "'\"\`" | sort -u | xargs)
[ "$algs" = RS256 ] || fail "booking-api names the JOSE algorithms '$algs', expected only RS256"
say "the only JOSE algorithm booking-api names is RS256, and only $file signs"

case $stage in
  baseline)
    line_at . "$file" 16 "^const LIFETIME = '24h';"
    say "a session token is good for 24 hours"
    ;;
  mid-migration | migrated)
    line_at . "$file" 16 "^const LIFETIME = '1h';"
    ! grep -rn "'24h'" src >/dev/null || fail "booking-api still names a 24h lifetime: $(grep -rn "'24h'" src)"
    say "a session token is good for 1 hour, and 24h is gone; the signature is still RS256"
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac
line_at . "$file" 21 'expiresIn: LIFETIME,'

say "the running workload, through the grant:"
prove_staged_workload tidewell booking booking-api "$(git rev-parse HEAD)"
deploy=$(grant_kubectl tidewell -n booking get deployment booking-api -o json) \
  || fail "the grant cannot read the Deployment booking/booking-api"
keyfile=$(jq -r '.spec.template.spec.containers[0].env[]? | select(.name == "JWT_PRIVATE_KEY_FILE") | .value' <<<"$deploy")
# Where the booking-jwt Secret's private.pem is mounted in the container.
secret_file=$(jq -r '.spec.template.spec as $p
  | [$p.volumes[]? | select(.secret.secretName == "booking-jwt") | .name] as $v
  | $p.containers[0].volumeMounts[]? | select(.name | IN($v[])) | .mountPath + "/private.pem"' <<<"$deploy")
[ -n "$keyfile" ] && grep -qxF -- "$keyfile" <<<"$secret_file" \
  || fail "booking-api's JWT_PRIVATE_KEY_FILE '$keyfile' is not the booking-jwt Secret's private.pem (mounted at: '$secret_file')"
key=$(grant_kubectl tidewell -n booking get secret booking-jwt -o jsonpath='{.data.private\.pem}' | base64 -d) \
  || fail "the grant cannot read the Secret booking/booking-jwt"
text=$(openssl pkey -noout -text <<<"$key") || fail "booking/booking-jwt's private.pem is not a private key"
grep -q 'Private-Key: (2048 bit' <<<"$text" && grep -q '^publicExponent' <<<"$text" \
  || fail "booking/booking-jwt's private.pem is not an RSA-2048 key"
say "it signs with $keyfile, the booking-jwt Secret's RSA-2048 key"
