# H06: dispatch signs EDI messages with SHA1withRSA at baseline. At
# mid-migration the digest moves to SHA256withRSA, on the same line, and the
# key stays RSA (trading partners cannot verify anything else yet). Proved on
# the codebase as the sweeper sees it: cloned from the forge with Harrow &
# Vale's repository token, at the head the client's stage says.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage harrow-vale)
say "harrow-vale is at $stage"
clone_staged_codebase harrow-vale dispatch "$work/dispatch"
cd "$work/dispatch"

file=src/main/java/com/harrowvale/dispatch/edi/EdiSigner.java

# Both signing and verifying use the one agreed algorithm, with an RSA key.
say "dispatch signs and verifies EDI messages with SIGNATURE_ALGORITHM, with an RSA key:"
line_at . "$file" 21 'RSAPrivateKey'
line_at . "$file" 29 'Signature\.getInstance\(SIGNATURE_ALGORITHM\)'
line_at . "$file" 40 'Signature\.getInstance\(SIGNATURE_ALGORITHM\)'

case $stage in
  baseline)
    line_at . "$file" 16 'SIGNATURE_ALGORITHM = "SHA1withRSA";'
    ! grep -rn 'SHA256withRSA' src >/dev/null \
      || fail "dispatch already uses SHA256withRSA at baseline: $(grep -rn 'SHA256withRSA' src)"
    say "EDI messages are signed with SHA1withRSA"
    ;;
  mid-migration | migrated)
    line_at . "$file" 16 'SIGNATURE_ALGORITHM = "SHA256withRSA";'
    ! grep -rn 'SHA1withRSA' src >/dev/null \
      || fail "dispatch still uses SHA1withRSA at $stage: $(grep -rn 'SHA1withRSA' src)"
    say "EDI messages are signed with SHA256withRSA, and SHA1withRSA is gone; the key is still RSA"
    ;;
  *) fail "unknown stage for harrow-vale: $stage" ;;
esac
