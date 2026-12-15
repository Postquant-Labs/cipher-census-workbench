# Q06: the shop's partner-key check imports the RSA public-key type by name from
# the RSA submodule, and uses that name to insist a partner florist's key is
# RSA. Proved on the codebase as the sweeper sees it: cloned from the forge
# with Quillfeather's repository token.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clone_codebase quillfeather shop "$work/shop"

file=src/quillfeather_shop/partners.py
[ -f "$work/shop/$file" ] || fail "shop has no $file"

# The type is imported by name from the RSA submodule...
import=$(grep -nE '^from cryptography\.hazmat\.primitives\.asymmetric\.rsa import .*\bRSAPublicKey\b' \
           "$work/shop/$file") \
  || fail "$file does not import RSAPublicKey by name from cryptography's rsa submodule"

# ...and the rsa module itself is neither imported (as `from ...asymmetric
# import rsa` or `import ...asymmetric.rsa`) nor used (`rsa.<name>`).
! grep -nE '^[[:space:]]*(from cryptography\.hazmat\.primitives\.asymmetric import .*\brsa\b|import cryptography\.hazmat\.primitives\.asymmetric\.rsa\b)|\brsa\.[A-Za-z_]' \
    "$work/shop/$file" \
  || fail "$file also imports or uses the rsa module, not only the RSAPublicKey name"

# load_partner_key() uses that name to require an RSA key.
fn=$(python_function "$work/shop/$file" load_partner_key)
[ -n "$fn" ] || fail "$file has no load_partner_key()"
{ grep -qE 'load_pem_public_key\(' <<<"$fn" \
    && grep -qE 'isinstance\(key, RSAPublicKey\)' <<<"$fn"; } \
  || fail "load_partner_key() in $file does not require the partner's key to be an RSAPublicKey"

say "shop $file imports the RSA key type by name and requires partners' keys to be RSA:"
{ printf '%s\n' "$import"
  grep -E 'def load_partner_key|load_pem_public_key|isinstance\(key, RSAPublicKey\)' <<<"$fn"; } \
  | while read -r line; do say "  $line"; done
