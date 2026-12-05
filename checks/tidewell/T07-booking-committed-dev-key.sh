# T07: booking-api commits a development RSA-2048 private key,
# config/dev-jwt.pem, at baseline, and signs session tokens with it unless
# told otherwise. At mid-migration it is deleted from the head (it stays in
# history, as removed secrets do) and the key is read only from
# JWT_PRIVATE_KEY_FILE. Proved on the codebase as the sweeper sees it: cloned
# from the forge with Tidewell's repository token, at the head the client's
# stage says.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

# The SHA-256 fingerprint of the key's public half (DER), also in
# clients/tidewell/throwaway-keys/README.md: the key on the forge is the
# committed throwaway one.
fingerprint=b0:ed:2f:68:c7:68:4b:ea:14:26:5b:bf:11:63:4d:48:da:4e:e4:95:a3:f2:4d:e0:04:77:6e:73:53:c3:87:ba
key=config/dev-jwt.pem

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell booking-api "$work/booking-api"
cd "$work/booking-api"

# prove_dev_key REV: proves $key at REV is the throwaway RSA-2048 private key.
prove_dev_key() {
  local pem text bits got
  pem=$(git show "$1:$key") || fail "there is no $key at $1"
  text=$(openssl pkey -noout -text <<<"$pem" 2>&1) || fail "$key at $1 is not a private key: $text"
  grep -q '^publicExponent:' <<<"$text" || fail "$key is not an RSA private key"
  bits=$(sed -n 's/^Private-Key: (\([0-9]*\) bit.*/\1/p' <<<"$text")
  [ "$bits" = 2048 ] || fail "$key is a ${bits:-?}-bit key, not 2048"
  got=$(openssl pkey -pubout -outform DER <<<"$pem" | openssl dgst -sha256 -c | sed 's/^.*= *//') \
    || fail "could not fingerprint $key's public key"
  [ "$got" = "$fingerprint" ] || fail "$key's public key is $got, not the committed throwaway one"
  say "$key is an RSA-2048 private key, public key SHA-256 $got"
}

# Files in the head that hold a private key, by content.
holders=$({ git grep -lE -- '-----BEGIN ([A-Z]+ )?PRIVATE KEY-----' HEAD -- . || true; } | sed 's/^HEAD://' | xargs)

case $stage in
  baseline)
    [ "$holders" = "$key" ] || fail "the files holding a private key are '$holders', expected '$key'"
    prove_dev_key HEAD
    say "and booking-api signs with it unless JWT_PRIVATE_KEY_FILE says otherwise:"
    line_at . src/config.js 13 "process\.env\.JWT_PRIVATE_KEY_FILE \|\| path\.join\(__dirname, '\.\.', 'config', 'dev-jwt\.pem'\)"
    ;;
  mid-migration | migrated)
    [ -z "$holders" ] || fail "booking-api's head still holds a private key at $stage: $holders"
    ! grep -rn 'dev-jwt' src >/dev/null || fail "booking-api still refers to dev-jwt: $(grep -rn 'dev-jwt' src)"
    removed=$(git log -n1 --diff-filter=D --format='%h %s' -- "$key")
    [ -n "$removed" ] || fail "no commit removes $key"
    say "booking-api's head holds no private key; $key was removed by $removed"
    # The removed key is still in history, as a removed secret is.
    prove_dev_key "$(git log -n1 --diff-filter=D --format=%H -- "$key")^"
    say "and the signing key now comes only from JWT_PRIVATE_KEY_FILE:"
    line_at . src/config.js 11 '^const privateKeyFile = process\.env\.JWT_PRIVATE_KEY_FILE;$'
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac
