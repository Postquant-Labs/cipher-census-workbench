# H08: the customer portal's client-auth PKCS#12 file is committed
# (certs/client-auth.pfx), with its password in config (appsettings.json), at
# baseline and mid-migration: the password in config opens the file, which
# holds a private key and the client certificate the portal authenticates to
# dispatch with. At migrated both are removed from the portal's head (they stay
# in its history, as removed secrets do). Proved on the codebase as the
# sweeper sees it: cloned from the forge with Harrow & Vale's repository
# token, at the head the client's stage says.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

# The certificate's SHA-256 fingerprint, also in
# clients/harrow-vale/throwaway-keys/README.md: the file on the forge is the
# committed throwaway one.
fingerprint=0F:0F:5C:F3:D9:C3:3F:FF:F2:53:37:9B:E5:6B:B1:24:62:46:17:7F:98:EF:B5:AB:9A:AD:3F:2A:05:A6:A1:2F
pfx=certs/client-auth.pfx

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage harrow-vale)
say "harrow-vale is at $stage"
clone_staged_codebase harrow-vale portal "$work/portal"
cd "$work/portal"

[ -f appsettings.json ] || fail "the portal has no appsettings.json"
# PKCS#12 files the portal's head holds, by name.
committed=$(git ls-files | grep -iE '\.(pfx|p12)$' | xargs || true)
# Any password the config holds, under any key named like one.
passwords=$(jq -r '[.. | objects | to_entries[] | select(.key | test("pass(word)?$"; "i")) | .value] | join(" ")' appsettings.json)

case $stage in
  baseline | mid-migration)
    [ "$committed" = "$pfx" ] || fail "the portal commits PKCS#12 files '$committed', expected '$pfx'"
    path=$(jq -r '.Dispatch.ClientCertificate.Path // empty' appsettings.json)
    password=$(jq -r '.Dispatch.ClientCertificate.Password // empty' appsettings.json)
    [ "$path" = "$pfx" ] || fail "appsettings.json points the client certificate at '$path', not $pfx"
    [ -n "$password" ] || fail "appsettings.json holds no client-certificate password"
    say "appsettings.json: Dispatch:ClientCertificate:Path = $path, Password = (${#password} characters)"

    # The password in config opens the file: its certificate, and its key.
    cert=$(PW=$password openssl pkcs12 -in "$pfx" -passin env:PW -nokeys -clcerts 2>&1) \
      || fail "the password in appsettings.json does not open $pfx: $cert"
    PW=$password openssl pkcs12 -in "$pfx" -passin env:PW -nocerts -nodes 2>/dev/null \
      | grep -q -- '-----BEGIN PRIVATE KEY-----' || fail "$pfx holds no private key"
    got=$(openssl x509 -noout -fingerprint -sha256 <<<"$cert" | sed 's/^.*=//')
    [ "$got" = "$fingerprint" ] || fail "$pfx's certificate is $got, not the committed throwaway one"
    openssl x509 -noout -ext extendedKeyUsage <<<"$cert" | grep -q 'TLS Web Client Authentication' \
      || fail "$pfx's certificate is not for client authentication"
    say "the password in config opens $pfx: a private key and the client-auth certificate"
    say "  $(openssl x509 -noout -subject <<<"$cert"), SHA-256 $got"
    ;;
  migrated)
    [ -z "$committed" ] || fail "the portal still commits PKCS#12 files at $stage: $committed"
    [ -z "$passwords" ] || fail "appsettings.json still holds a password at $stage"
    say "the portal's head commits no PKCS#12 file, and appsettings.json holds no password"
    git log --format='  removed by %h %s' -1 -- "$pfx" | while read -r line; do say "$line"; done
    ;;
  *) fail "unknown stage for harrow-vale: $stage" ;;
esac
