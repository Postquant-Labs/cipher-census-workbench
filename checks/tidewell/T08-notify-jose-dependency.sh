# T08: a JOSE library, go-jose, is in notify-svc's dependency manifest
# (go.mod), at every stage, on the same line. Proved on the codebase as the
# sweeper sees it: cloned from the forge with Tidewell's repository token, at
# the head the client's stage says.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
say "tidewell is at $(client_stage tidewell)"
clone_staged_codebase tidewell notify-svc "$work/notify-svc"
cd "$work/notify-svc"

say "notify-svc's go.mod requires go-jose, and go.sum pins it:"
line_at . go.mod 5 '^require github\.com/go-jose/go-jose/v4 v4\.1\.3$'
grep -q '^github\.com/go-jose/go-jose/v4 v4\.1\.3 h1:' go.sum || fail "go.sum does not pin go-jose v4.1.3"

# It is a direct dependency: Go code imports it (verifying booking-api's
# session tokens).
importers=$({ grep -rlE '"github\.com/go-jose/go-jose/v4(/jwt)?"' --include='*.go' . || true; } | xargs)
[ "$importers" = ./internal/auth/auth.go ] \
  || fail "go-jose is imported by '$importers', expected ./internal/auth/auth.go"
line_at . internal/auth/auth.go 16 '"github\.com/go-jose/go-jose/v4"'
say "imported directly, by internal/auth/auth.go"
