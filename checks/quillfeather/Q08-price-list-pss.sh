# Q08: the shop verifies its wholesaler's daily price list with an RSA-PSS
# signature, through the loaded public key's own verify() method only: the
# module never imports or names RSA, and never generates a key. Proved on the
# codebase as the sweeper sees it: cloned from the forge with Quillfeather's
# repository token.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clone_codebase quillfeather shop "$work/shop"

file=src/quillfeather_shop/wholesale.py
[ -f "$work/shop/$file" ] || fail "shop has no $file"

# padding is imported by name from the asymmetric package, the detected form...
import=$(grep -nE '^from cryptography\.hazmat\.primitives\.asymmetric import padding$' \
           "$work/shop/$file") \
  || fail "$file does not import padding from cryptography's asymmetric package"
grep -qE '^from cryptography\.hazmat\.primitives import hashes, serialization$' \
    "$work/shop/$file" \
  || fail "$file does not import hashes and serialization from cryptography's primitives"

# ...and nothing in the module names RSA or generates a key: no rsa module or
# submodule, no RSA type, not even in a comment. Only grep's "no match" (1)
# passes; an error (2) fails.
rc=0
grep -qiE '\brsa|_rsa|generate_private_key' "$work/shop/$file" || rc=$?
[ "$rc" -eq 1 ] \
  || fail "$file names RSA or generates a key, so RSA is not reached only through the loaded key"

# The wholesaler's key is loaded from PEM...
key=$(python_function "$work/shop/$file" wholesaler_public_key)
[ -n "$key" ] || fail "$file has no wholesaler_public_key()"
grep -qE 'serialization\.load_pem_public_key\(' <<<"$key" \
  || fail "wholesaler_public_key() in $file does not load a PEM public key"

# ...and verify_price_list() checks the signature through that key's verify()
# method, with PSS padding and SHA-256, however the call is laid out: matched on
# the function joined onto one line, line numbers dropped.
fn=$(python_function "$work/shop/$file" verify_price_list)
[ -n "$fn" ] || fail "$file has no verify_price_list()"
call=$(sed -E 's/^[0-9]+: //' <<<"$fn" | tr '\n' ' ' | tr -s '[:space:]' ' ')
grep -qE 'wholesaler_public_key\(\)\.verify\( ?signature, ?data, ?padding\.PSS\( ?mgf=padding\.MGF1\(hashes\.SHA256\(\)\), ?salt_length=[^()]*\)[ ,]*hashes\.SHA256\(\)[ ,]*\)' \
    <<<"$call" \
  || fail "verify_price_list() in $file does not verify with the loaded key, PSS padding and SHA-256"

say "shop $file verifies the wholesaler's price list with PSS through a loaded key, naming no RSA:"
{ printf '%s\n' "$import"
  grep -E 'def wholesaler_public_key|load_pem_public_key' <<<"$key"
  grep -E 'def verify_price_list|\.verify\(|padding\.|hashes\.SHA256\(\),?$' <<<"$fn"; } \
  | while read -r line; do say "  $line"; done
