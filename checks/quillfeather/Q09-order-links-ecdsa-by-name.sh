# Q09: the shop signs the order-status links it emails customers with ECDSA
# P-256 and SHA-256, through the ECDSA class imported by name from the EC
# submodule and called bare: the module never imports or names the ec module
# itself. Present at Quillfeather's one stage, unchanged. Proved on the
# codebase as the sweeper sees it: cloned from the forge with Quillfeather's
# repository token. Then the shop's own code, run with the committed throwaway
# link key, signs a link, and openssl verifies its signature against the
# committed public key.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

# The shop's throwaway link key, mounted read-only (compose.yaml), and the
# SHA-256 fingerprint of its public key (DER), also in
# clients/quillfeather/throwaway-keys/README.md.
keys=/workbench/client-keys/quillfeather/shop
fingerprint=36:6e:e2:aa:28:67:30:dc:8e:ab:d0:33:0f:1e:5f:1f:53:3c:fe:5d:da:e9:ea:de:d1:9f:f1:eb:b1:36:a4:48
order=1042

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clone_codebase quillfeather shop "$work/shop"
cd "$work/shop"

file=src/quillfeather_shop/order_links.py

say "shop signs order-status links with the ECDSA class imported by name, unguarded, and called bare:"
line_at . "$file" 23 '^from cryptography\.hazmat\.primitives\.asymmetric\.ec import ECDSA$'
line_at . "$file" 51 '^    signature = _link_key\(\)\.sign\(payload, ECDSA\(hashes\.SHA256\(\)\)\)$'
line_at . "$file" 65 '^        _link_key\(\)\.public_key\(\)\.verify\(signature, payload, ECDSA\(hashes\.SHA256\(\)\)\)$'

# Nothing in the module names the ec module: no ec. qualifier, and no ec on
# its own (`from ...asymmetric import ec`, in parentheses or not), not even in
# a comment. Only the `.ec` of the import above passes. Only grep's "no match"
# (1) passes; an error (2) fails.
rc=0
grep -nE '\bec\.|(^|[^.[:alnum:]_])ec\b' "$file" || rc=$?
[ "$rc" -eq 1 ] || fail "$file names the ec module, not only the ECDSA class"
say "  grep finds no ec. qualifier in $file, and no ec but the submodule ECDSA is imported from"

# The key is the committed throwaway one, on P-256.
text=$(openssl pkey -pubin -in "$keys/order-links.pub" -noout -text 2>&1) \
  || fail "order-links.pub is not a public key: $text"
grep -q 'NIST CURVE: P-256' <<<"$text" || fail "order-links.pub is not a P-256 key: $text"
got=$(openssl pkey -pubin -in "$keys/order-links.pub" -outform DER | openssl dgst -sha256 -c | sed 's/^.*= *//') \
  || fail "could not fingerprint order-links.pub"
[ "$got" = "$fingerprint" ] || fail "order-links.pub is $got, not the committed throwaway key"

say "the shop's own code signs order $order's link, and openssl verifies it as ECDSA P-256 (public key SHA-256 $got) with SHA-256:"
link=$(ORDER_LINK_KEY=$keys/order-links.key PYTHONPATH=src PYTHONDONTWRITEBYTECODE=1 \
         python3 -m quillfeather_shop.order_links "$order" 2>"$work/err") \
  || fail "the shop could not sign a link for order $order: $(cat "$work/err")"
say "  $link"
token=${link##*/orders/status/}
[ "$token" != "$link" ] || fail "'$link' is not an order-status link"

# b64url TEXT: decodes base64url TEXT, restoring the padding the link drops.
b64url() {
  local s
  s=$(tr -- '-_' '+/' <<<"$1")
  while [ $(( ${#s} % 4 )) -ne 0 ]; do s+='='; done
  base64 -d <<<"$s"
}
b64url "${token%%.*}" >"$work/payload" || fail "the link's payload is not base64url"
b64url "${token#*.}" >"$work/signature" || fail "the link's signature is not base64url"
grep -qE "^$order:[0-9]{4}-[0-9]{2}-[0-9]{2}\$" "$work/payload" \
  || fail "the link's payload is '$(cat "$work/payload")', not order $order and an expiry date"

# verifies DIGEST FILE: the link's signature verifies over FILE with DIGEST
# against the committed public key.
verifies() {
  openssl dgst "-$1" -verify "$keys/order-links.pub" -signature "$work/signature" "$2"
}
out=$(verifies sha256 "$work/payload" 2>&1) \
  || fail "the link's signature does not verify against order-links.pub with SHA-256: $out"
say "  openssl dgst -sha256 -verify order-links.pub: $out (payload $(cat "$work/payload"))"

# And it is that digest and that payload: the same signature does not verify
# with SHA-384, nor over another order's payload.
sed "s/^$order:/$((order + 1)):/" "$work/payload" >"$work/forged"
! verifies sha384 "$work/payload" >/dev/null 2>&1 || fail "the link's signature also verifies with SHA-384"
! verifies sha256 "$work/forged" >/dev/null 2>&1 || fail "the link's signature also verifies for order $((order + 1))"
say "  the same signature does not verify with SHA-384, nor for order $((order + 1))"
