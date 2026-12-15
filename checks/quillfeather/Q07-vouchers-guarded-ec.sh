# Q07: the shop's gift vouchers are signed and checked with ECDSA, and the
# module imports EC only inside a guard that lets it run without the
# cryptography package. Proved on the codebase as the sweeper sees it: cloned
# from the forge with Quillfeather's repository token.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
clone_codebase quillfeather shop "$work/shop"

file=src/quillfeather_shop/vouchers.py
[ -f "$work/shop/$file" ] || fail "shop has no $file"

# The module's top-level try statement: `try:` and its `except` clauses, each
# line prefixed with its line number.
guard=$(awk '
  found && /^[^[:space:]#]/ && !/^except[[:space:]:]/ { exit }
  /^try:$/ { found = 1 }
  found { printf "%d: %s\n", NR, $0 }
' "$work/shop/$file")
[ -n "$guard" ] || fail "$file has no top-level try statement"

# The ec module is imported by name, inside the try...
grep -qE '^[0-9]+:[[:space:]]+from cryptography\.hazmat\.primitives\.asymmetric import .*\bec\b' \
    <<<"$guard" \
  || fail "$file does not import cryptography's ec module inside its try statement"

# ...whose ModuleNotFoundError clause clears the HAVE_CRYPTOGRAPHY flag...
sed -n '/^[0-9]*: except ModuleNotFoundError:/,$p' <<<"$guard" \
    | grep -qE '^[0-9]+:[[:space:]]+HAVE_CRYPTOGRAPHY = False' \
  || fail "$file's try statement does not set HAVE_CRYPTOGRAPHY = False on ModuleNotFoundError"

# ...and nowhere else in the module, at any indentation (as `from ...asymmetric
# import ec` or `import ...asymmetric.ec`).
imports=$(grep -nE '^[[:space:]]*(from cryptography\.hazmat\.primitives\.asymmetric import .*\bec\b|import cryptography\.hazmat\.primitives\.asymmetric\.ec\b)' \
            "$work/shop/$file" | sed 's/:/: /')
[ "$imports" = "$(grep -E 'asymmetric import .*\bec\b|asymmetric\.ec\b' <<<"$guard")" ] \
  || fail "$file also imports the ec module outside its guard"

# issue() signs and read() verifies with ECDSA, each behind the flag.
issue=$(python_function "$work/shop/$file" issue)
[ -n "$issue" ] || fail "$file has no issue()"
{ grep -qE 'if not HAVE_CRYPTOGRAPHY:' <<<"$issue" \
    && grep -qE '\.sign\(.*ec\.ECDSA\(hashes\.SHA256\(\)\)' <<<"$issue"; } \
  || fail "issue() in $file does not sign with ECDSA behind HAVE_CRYPTOGRAPHY"
read_fn=$(python_function "$work/shop/$file" read)
[ -n "$read_fn" ] || fail "$file has no read()"
{ grep -qE 'if HAVE_CRYPTOGRAPHY:' <<<"$read_fn" \
    && grep -qE 'ec\.ECDSA\(hashes\.SHA256\(\)\)' <<<"$read_fn" \
    && grep -qE '\.verify\(' <<<"$read_fn"; } \
  || fail "read() in $file does not verify with ECDSA behind HAVE_CRYPTOGRAPHY"

say "shop $file imports EC inside a guarded import, and signs and verifies vouchers with ECDSA when it can:"
{ grep -E '^[0-9]+: (try:|except ModuleNotFoundError:)|asymmetric import|HAVE_CRYPTOGRAPHY = ' <<<"$guard"
  grep -E 'def issue|HAVE_CRYPTOGRAPHY|ec\.ECDSA' <<<"$issue"
  grep -E 'def read|HAVE_CRYPTOGRAPHY|ec\.ECDSA|\.verify\(' <<<"$read_fn"; } \
  | while read -r line; do say "  $line"; done
