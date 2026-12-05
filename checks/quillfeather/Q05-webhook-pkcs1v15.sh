# Q05: the shop verifies payment-provider webhooks with RSA PKCS#1 v1.5
# signatures. Proved on the codebase as the sweeper sees it: cloned from the
# forge with Quillfeather's repository token.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clone_codebase quillfeather shop "$work/shop"

file=src/quillfeather_shop/webhooks.py
[ -f "$work/shop/$file" ] || fail "shop has no $file"

# The provider's webhook key is RSA...
key=$(python_function "$work/shop/$file" provider_public_key)
[ -n "$key" ] || fail "$file has no provider_public_key()"
grep -qE 'isinstance\(.*rsa\.RSAPublicKey\)' <<<"$key" \
  || fail "provider_public_key() in $file does not load an RSA public key"

# ...and verify_webhook() checks signatures with PKCS#1 v1.5 padding.
fn=$(python_function "$work/shop/$file" verify_webhook)
[ -n "$fn" ] || fail "$file has no verify_webhook()"
{ grep -qE 'provider_public_key\(\)' <<<"$fn" && grep -qE '\.verify\(' <<<"$fn" \
    && grep -qE 'padding\.PKCS1v15\(\)' <<<"$fn"; } \
  || fail "verify_webhook() in $file does not verify with RSA PKCS#1 v1.5"

say "shop $file verifies webhooks with RSA PKCS#1 v1.5:"
{ grep -E 'rsa\.RSAPublicKey' <<<"$key"
  grep -E 'def verify_webhook|\.verify\(|padding\.PKCS1v15' <<<"$fn"; } \
  | while read -r line; do say "  $line"; done
