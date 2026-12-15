# T13: booking-api signs the link in each booking's calendar invite with
# ECDSA P-256, through WebCrypto's global `crypto` (`crypto.subtle`), at every
# stage, on the same lines. The file requires and imports no crypto module:
# `crypto` there is Node's global, so nothing names a crypto library. Proved
# on the codebase as the sweeper sees it: cloned from the forge with
# Tidewell's repository token, at the head the client's stage says. And in
# the cluster, through the grant: the booking-api Deployment runs an image
# built from that head, ready.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell booking-api "$work/booking-api"
cd "$work/booking-api"

file=src/invites.js

say "booking-api signs calendar-invite links in signLink, with ECDSA P-256 through crypto.subtle:"
line_at . "$file" 10 "^const KEY_ALGORITHM = \{ name: 'ECDSA', namedCurve: 'P-256' \};$"
line_at . "$file" 11 "^const SIGNATURE_ALGORITHM = \{ name: 'ECDSA', hash: 'SHA-256' \};$"
line_at . "$file" 17 'crypto\.subtle\.generateKey\(KEY_ALGORITHM, '
line_at . "$file" 27 '^async function signLink\(booking\) \{$'
line_at . "$file" 29 'await crypto\.subtle\.sign\(SIGNATURE_ALGORITHM, privateKey, '

# Nothing else in the codebase signs through WebCrypto.
signers=$({ grep -rlE 'subtle\.sign\(' src || true; } | xargs)
[ "$signers" = "$file" ] || fail "WebCrypto signs in '$signers', expected only $file"

say "and the crypto it calls is the global one: $file loads no module but ./config, and every crypto in it is crypto.subtle:"
# The file without its // comments, which name no code.
code=$(sed -E 's#(^|[[:space:]])//.*##' "$file")
# Every way a CommonJS or ES module file loads a module.
loads=$({ grep -oE "(require|getBuiltinModule)[[:space:]]*\([^)]*\)|(^|[^.[:alnum:]_\$])import([[:space:]({]|\$)" <<<"$code" || true; } \
  | sed -E 's/^[^[:alpha:]]//' | sort -u | paste -sd' ' -)
[ "$loads" = "require('./config')" ] || fail "$file loads '$loads', expected only require('./config')"
# The name crypto, wherever it is not a property (x.crypto) or part of a
# longer name: each must be the global's crypto.subtle, so the file never
# declares, takes or assigns a crypto of its own.
uses=$({ grep -oE "(^|[^.[:alnum:]_\$])crypto[[:space:]]*.{0,8}" <<<"$code" || true; } | sed -E 's/^[^c]//')
[ -n "$uses" ] || fail "$file does not use crypto"
others=$(grep -vE '^crypto\.subtle\.' <<<"$uses" || true)
[ -z "$others" ] || fail "$file uses a crypto that is not crypto.subtle: $others"
say "  its only require is ./config, with no import; crypto appears $(wc -l <<<"$uses" | tr -d ' ') times, each as crypto.subtle"
say "invite links are signed with ECDSA P-256 through the global crypto at $stage, as at every stage"

say "the running workload, through the grant:"
prove_staged_workload tidewell booking booking-api "$(git rev-parse HEAD)"
