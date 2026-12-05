# H07: the customer portal agrees its session keys with ECDH on P-384, at every
# stage, on the same line. Proved on the codebase as the sweeper sees it:
# cloned from the forge with Harrow & Vale's repository token, at the head the
# client's stage says.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
say "harrow-vale is at $(client_stage harrow-vale)"
clone_staged_codebase harrow-vale portal "$work/portal"
cd "$work/portal"

file=Sessions/SessionKeyAgreement.cs
say "portal agrees each session's key with ECDH P-384:"
line_at . "$file" 22 'ECDiffieHellman\.Create\(ECCurve\.NamedCurves\.nistP384\)'
line_at . "$file" 26 'ecdh\.DeriveKeyFromHash\('

# And with no other curve: P-384 is the only one named anywhere in the portal.
curves=$({ grep -rhoE 'NamedCurves\.[A-Za-z0-9]+' --include='*.cs' . || true; } | sort -u | xargs)
[ "$curves" = NamedCurves.nistP384 ] || fail "the portal names curves '$curves', expected only nistP384"
say "the only curve the portal names is P-384"
