# T12: notify-svc signs the receipt it returns for each delivered webhook with
# round-3 Dilithium (mode 3, "Dilithium3") from Cloudflare's CIRCL, at a
# pinned version, at baseline and mid-migration: post-quantum, but not ML-DSA,
# so it verifies as nothing FIPS 204 names. At migrated, the same function, at
# the same place, signs with ML-DSA-65 from the same CIRCL instead. Proved on
# the codebase as the sweeper sees it: cloned from the forge with Tidewell's
# repository token, at the head the client's stage says. And in the cluster,
# through the grant: the notify-svc Deployment runs an image built from that
# head, ready.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell notify-svc "$work/notify-svc"
cd "$work/notify-svc"

say "notify-svc's go.mod requires CIRCL at a pinned version, and go.sum pins it:"
line_at . go.mod 8 '^[[:space:]]+github\.com/cloudflare/circl v1\.6\.3$'
grep -q '^github\.com/cloudflare/circl v1\.6\.3 h1:' go.sum || fail "go.sum does not pin circl v1.6.3"

file=internal/webhook/receipt.go
say "notify-svc signs each delivery receipt in ReceiptSigner.Sign, with a key NewReceiptSigner makes:"
line_at . "$file" 45 '^func \(s \*ReceiptSigner\) Sign\(r \*Receipt\) error \{$'
# The CIRCL signature packages the codebase imports, wherever they are (xargs
# drops the quotes).
imports=$({ grep -rhoE '"github\.com/cloudflare/circl/sign/[a-z0-9/]+"' --include='*.go' . || true; } | sort -u | xargs)
importers=$({ grep -rlE '"github\.com/cloudflare/circl/' --include='*.go' . || true; } | xargs)
[ "$importers" = "./$file" ] || fail "CIRCL is imported by '$importers', expected ./$file"

case $stage in
  baseline | mid-migration)
    line_at . "$file" 8 '^[[:space:]]+"github\.com/cloudflare/circl/sign/dilithium/mode3"$'
    line_at . "$file" 13 '^const ReceiptScheme = "Dilithium3"$'
    line_at . "$file" 37 'mode3\.GenerateKey\(rand\.Reader\)'
    line_at . "$file" 53 'mode3\.SignTo\(s\.key, msg, sig\)'
    [ "$imports" = github.com/cloudflare/circl/sign/dilithium/mode3 ] \
      || fail "notify-svc imports the CIRCL signature packages $imports, expected only sign/dilithium/mode3"
    say "receipts are signed with round-3 Dilithium (mode 3), the only CIRCL signature notify-svc imports; no ML-DSA"
    ;;
  migrated)
    line_at . "$file" 8 '^[[:space:]]+"github\.com/cloudflare/circl/sign/mldsa/mldsa65"$'
    line_at . "$file" 13 '^const ReceiptScheme = "ML-DSA-65"$'
    line_at . "$file" 37 'mldsa65\.GenerateKey\(rand\.Reader\)'
    line_at . "$file" 53 'mldsa65\.SignTo\(s\.key, msg, nil, true, sig\)'
    [ "$imports" = github.com/cloudflare/circl/sign/mldsa/mldsa65 ] \
      || fail "notify-svc imports the CIRCL signature packages $imports, expected only sign/mldsa/mldsa65"
    say "receipts are signed with ML-DSA-65; round-3 Dilithium is gone"
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac

say "the running workload, through the grant:"
prove_staged_workload tidewell notify notify-svc "$(git rev-parse HEAD)"
