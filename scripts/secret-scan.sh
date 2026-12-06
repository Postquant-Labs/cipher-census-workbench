#!/usr/bin/env bash
# Secret scan (`make lint`), using gitleaks from its pinned Docker image.
#
# 1. Self-test: a committed throwaway key copied outside a throwaway-keys/
#    directory must fail the scan, and the same key inside one must pass. This
#    proves the allowlist is no wider than ADR-0002 allows.
# 2. Scan the working tree.
# 3. Scan git history, when .git is a directory (a normal clone, as in CI; a
#    git worktree's .git is a file pointing elsewhere and cannot be mounted).
set -euo pipefail

IMAGE=zricethezav/gitleaks:v8.21.2
root=$(cd "$(dirname "$0")/.." && pwd)
sample_key=$root/clients/quillfeather/throwaway-keys/qf-web01/shop.quillfeather.test.key

# Exit code gitleaks uses when it finds a leak, distinct from other failures.
LEAKS_FOUND=42

# gitleaks_in DIR MODE: scan DIR (mounted read-only) with the repo's config.
# Runs as the calling user so that, on Linux, git inside the container sees the
# repository as owned by itself rather than refusing it as "dubious ownership".
gitleaks_in() {
  docker run --rm --user "$(id -u):$(id -g)" \
    -v "$1:/scan:ro" -v "$root/.gitleaks.toml:/gitleaks.toml:ro" \
    "$IMAGE" "$2" /scan --config /gitleaks.toml --no-banner --redact \
    --exit-code "$LEAKS_FOUND"
}

echo "== self-test: allowlist covers throwaway-keys/ and nothing else"
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/outside/stray" "$tmp/inside/clients/example/throwaway-keys"
cp "$sample_key" "$tmp/outside/stray/leaked.key"
cp "$sample_key" "$tmp/inside/clients/example/throwaway-keys/leaked.key"

rc=0
gitleaks_in "$tmp/outside" dir >"$tmp/outside.log" 2>&1 || rc=$?
if [ "$rc" -ne "$LEAKS_FOUND" ]; then
  cat "$tmp/outside.log" >&2
  echo "FAIL: a private key outside throwaway-keys/ was not reported (exit $rc)" >&2
  exit 1
fi
echo "ok: a key outside throwaway-keys/ is reported"
rc=0
gitleaks_in "$tmp/inside" dir || rc=$?
if [ "$rc" -eq "$LEAKS_FOUND" ]; then
  echo "FAIL: a key inside throwaway-keys/ was reported" >&2
  exit 1
elif [ "$rc" -ne 0 ]; then
  echo "FAIL: gitleaks did not run (exit $rc)" >&2
  exit 1
fi
echo "ok: a key inside throwaway-keys/ is allowed"

echo "== key and keystore files: only under throwaway-keys/"
# gitleaks reads text: it cannot see a key in a binary keystore (PKCS#12,
# JKS). So every committed file named like a key, certificate or keystore must
# be under a throwaway-keys/ directory, or be a symbolic link to one there (a
# codebase that must hold a key at a path of its own, such as Harrow & Vale's
# portal/certs/client-auth.pfx, links to it; forge-seed commits the file).
key_files='\.(pfx|p12|jks|keystore|key|pem|crt)$'
misplaced=""
while IFS=$'\t' read -r meta path; do
  [[ $path =~ $key_files ]] || continue
  [[ $path =~ (^|/)throwaway-keys/ ]] && continue
  if [ "${meta%% *}" = 120000 ]; then
    link=$(readlink "$root/$path")
    # The link's target directory, resolved; empty if it does not exist.
    target=$(cd "$root/$(dirname "$path")" && cd -P "$(dirname "$link")" 2>/dev/null && pwd || true)
    if [ -n "$target" ] && [ -f "$target/$(basename "$link")" ] \
        && [[ ${target#"$(cd -P "$root" && pwd)"}/ =~ /throwaway-keys/ ]]; then
      continue
    fi
  fi
  misplaced="$misplaced $path"
done < <(git -C "$root" ls-files --stage)
if [ -n "$misplaced" ]; then
  echo "FAIL: key or keystore files outside throwaway-keys/:$misplaced" >&2
  exit 1
fi
echo "ok: every key, certificate and keystore file is under throwaway-keys/"

echo "== make sweep's output: never tracked"
# .gitleaks.toml allowlists any census-out/ (make sweep's reports quote what
# the product found, redacted), so nothing in one may be committed.
tracked=$(git -C "$root" ls-files | grep -E '(^|/)census-out/' || true)
if [ -n "$tracked" ]; then
  echo "FAIL: files under census-out/ are tracked (reports and the ledger stay out of the repository):" >&2
  echo "$tracked" >&2
  exit 1
fi
echo "ok: nothing under census-out/ is tracked"

echo "== working tree"
gitleaks_in "$root" dir

if [ -d "$root/.git" ]; then
  echo "== git history"
  gitleaks_in "$root" git
else
  echo "== git history: skipped (.git is not a directory, e.g. a git worktree)"
fi
