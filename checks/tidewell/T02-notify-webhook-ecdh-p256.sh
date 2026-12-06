# T02: notify-svc encrypts webhook payloads with a key agreed by ECDH on
# P-256 (webhook.Seal), at baseline and mid-migration. At migrated, the same
# function, at the same place, agrees with a hybrid X25519 + ML-KEM-768 KEM
# instead. Proved on the codebase as the sweeper sees it: cloned from the
# forge with Tidewell's repository token, at the head the client's stage says.
# And in the cluster, through the grant: the notify-svc Deployment runs an
# image built from that head, ready.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell notify-svc "$work/notify-svc"
cd "$work/notify-svc"

file=internal/webhook/seal.go
say "notify-svc seals each webhook payload in webhook.Seal, with a one-time key pair:"
line_at . "$file" 37 '^func Seal\(to RecipientKey, payload \[\]byte\) \(\*Envelope, error\) \{$'
# The curves the codebase names, and whether it uses ML-KEM at all.
curves=$({ grep -rhoE 'ecdh\.(P256|P384|P521|X25519)\(\)' --include='*.go' . || true; } | sort -u | xargs)
mlkem=$({ grep -rlE '"crypto/mlkem"|mlkem\.' --include='*.go' . || true; } | xargs)

case $stage in
  baseline | mid-migration)
    line_at . "$file" 38 'ecdh\.P256\(\)\.GenerateKey\(rand\.Reader\)'
    line_at . "$file" 42 'ephemeral\.ECDH\(to\.ECDH\)'
    line_at . "$file" 47 'hkdf\.Key\(sha256\.New, secret,'
    [ "$curves" = 'ecdh.P256()' ] || fail "notify-svc names the curves '$curves', expected only ecdh.P256()"
    [ -z "$mlkem" ] || fail "notify-svc already uses ML-KEM at $stage: $mlkem"
    say "the payload key is agreed by ECDH on P-256 alone, the only curve notify-svc names; no ML-KEM"
    ;;
  migrated)
    line_at . "$file" 38 'ecdh\.X25519\(\)\.GenerateKey\(rand\.Reader\)'
    line_at . "$file" 42 'classical, err := ephemeral\.ECDH\(to\.X25519\)'
    line_at . "$file" 46 'pq, kemCiphertext := to\.MLKEM\.Encapsulate\(\)'
    line_at . "$file" 53 'secret := append\(pq, classical\.\.\.\)'
    line_at . "$file" 55 'hkdf\.Key\(sha256\.New, secret,'
    grep -qE '^[[:space:]]+"crypto/mlkem"$' "$file" || fail "$file does not import crypto/mlkem"
    grep -qE '^[[:space:]]+MLKEM[[:space:]]+\*mlkem\.EncapsulationKey768$' "$file" \
      || fail "a RecipientKey holds no ML-KEM-768 encapsulation key"
    [ "$curves" = 'ecdh.X25519()' ] || fail "notify-svc names the curves '$curves', expected only ecdh.X25519()"
    [ "$mlkem" = "./$file" ] || fail "ML-KEM is used in '$mlkem', expected ./$file"
    say "the payload key is derived from X25519 and ML-KEM-768 secrets together; P-256 is gone"
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac

say "the running workload, through the grant:"
prove_staged_workload tidewell notify notify-svc "$(git rev-parse HEAD)"
