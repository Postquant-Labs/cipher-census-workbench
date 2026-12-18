#!/usr/bin/env bash
# Secret scan (`make lint`), using gitleaks from its pinned Docker image.
#
# 1. Self-test: a committed throwaway key copied outside a throwaway-keys/
#    directory must fail the scan, and the same key inside one must pass. This
#    proves the allowlist is no wider than ADR-0002 allows.
# 2. Refuse a key or keystore file outside throwaway-keys/, anything tracked
#    under census-out/, and a published report that is not a public excerpt
#    (with its own self-test; ADR-0003).
# 3. Scan the working tree.
# 4. Scan git history, when .git is a directory (a normal clone, as in CI; a
#    git worktree's .git is a file pointing elsewhere and cannot be mounted).
set -euo pipefail

IMAGE=zricethezav/gitleaks:v8.21.2
root=$(cd "$(dirname "$0")/.." && pwd)
export LC_ALL=C GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null
unset GIT_DIR GIT_WORK_TREE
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

echo "== published reports: public excerpts only"
# A full report holds the paid guidance (ADR-0003), and a published report is
# permanent, so every published report must be the product's public excerpt.
# A report is recognised by the header the product writes into every report,
# not by its path or name: a full report renamed or moved is still refused.
# Every tracked text file is read, whatever its extension. Progress reports
# have another header (and no excerpt mode), so they pass.
#
# Markdown's header is its first line; HTML's is the cover's doc-kind or the
# <title>, either one. The patterns never match their own source line ([^>]
# and [ ] see to that), so this script is not taken for a report.
md_header='^# Cryptographic inventory assessment: '
html_header='doc-kind[^>]*>[[:space:]]*Cryptographic inventory assessment|<title>Cryptographic[ ]inventory: '
# The excerpt markers the product writes: Markdown's on a line of its own,
# HTML's in <head>.
md_marker='<!-- census-excerpt: public excerpt -->'
html_marker='<meta name="census-excerpt" content="public excerpt">'

# unmarked_reports REPO: print, sorted, each file tracked in REPO that is a
# report without its format's excerpt marker. Fails if git grep does.
unmarked_reports() {
  local f
  git -C "$1" grep -z -I -l -E -e "$md_header" >"$tmp/md-reports" || [ $? -eq 1 ] || return
  git -C "$1" grep -z -I -l -E -e "$html_header" >"$tmp/html-reports" || [ $? -eq 1 ] || return
  {
    while IFS= read -r -d '' f; do
      grep -qxF "$md_marker" "$1/$f" || echo "$f"
    done <"$tmp/md-reports"
    while IFS= read -r -d '' f; do
      sed '/<\/head>/q' "$1/$f" | grep -qF "$html_marker" || echo "$f"
    done <"$tmp/html-reports"
  } | sort -u
}

echo "-- self-test: a report is refused without the excerpt marker, wherever it is"
repo=$tmp/reports
mkdir -p "$repo/reports/sweep-1/example/baseline" "$repo/elsewhere"
git -C "$repo" init -q
here=$repo/reports/sweep-1/example/baseline
# The fixtures are written here, not committed: a committed full report, even a
# made-up one, would fail this very check. Their headers are those the product
# writes into every report and progress report. The markers are spelt out
# again, not taken from the check, so a typo in either is caught.
md_report() { # md_report KIND
  printf '%s %s: Example Client\n\n- Prepared for: Example Client\n' '#' "$1"
}
html_report() { # html_report KIND TITLE [HEAD_EXTRA]
  printf '<!doctype html>\n<html lang="en">\n<head>\n<meta charset="utf-8">\n%s\n<title>%s: Example Client</title>\n</head>\n' "${3-}" "$2"
  printf '<body>\n<header class="cover">\n  <div class="cover-inner">\n    <p class="doc-kind">%s</p>\n    <h1>Example Client</h1>\n</header>\n</body>\n</html>\n' "$1"
}
report='Cryptographic inventory assessment'
report_title='Cryptographic inventory'
progress='Remediation progress'
md_report "$report" >"$here/report.md"
html_report "$report" "$report_title" >"$here/report.html"
# Full reports renamed and moved, one with its doc-kind restyled, one with
# no doc-kind at all (its <title> gives it away).
md_report "$report" >"$repo/elsewhere/notes.txt"
html_report "$report" "$report_title" | sed 's/class="doc-kind"/class="kicker doc-kind"/' >"$repo/elsewhere/page.htm"
html_report "$report" "$report_title" | grep -v doc-kind >"$repo/elsewhere/title-only.htm"
git -C "$repo" add -A
expected="elsewhere/notes.txt
elsewhere/page.htm
elsewhere/title-only.htm
reports/sweep-1/example/baseline/report.html
reports/sweep-1/example/baseline/report.md"
got=$(unmarked_reports "$repo")
if [ "$got" != "$expected" ]; then
  printf 'FAIL: reports without the excerpt marker were not all refused; expected:\n%s\ngot:\n%s\n' "$expected" "$got" >&2
  exit 1
fi
echo "ok: a report without the marker is refused, by content, under any name"

{ md_report "$report"; echo; echo '<!-- census-excerpt: public excerpt -->'; } >"$here/report.md"
html_report "$report" "$report_title" '<meta name="census-excerpt" content="public excerpt">' >"$here/report.html"
rm -r "$repo/elsewhere"
md_report "$progress" >"$repo/reports/sweep-1/example/progress.md"
html_report "$progress" "$progress" >"$repo/reports/sweep-1/example/progress.html"
git -C "$repo" add -A
got=$(unmarked_reports "$repo")
if [ -n "$got" ]; then
  printf 'FAIL: excerpts or progress reports were refused:\n%s\n' "$got" >&2
  exit 1
fi
echo "ok: the same reports with the marker, and progress reports, are allowed"

{ md_report "$report"; echo; echo '<meta name="census-excerpt" content="public excerpt">'; } >"$here/report.md"
html_report "$report" "$report_title" >"$here/report.html"
echo '<!-- <meta name="census-excerpt" content="public excerpt"> -->' >>"$here/report.html"
git -C "$repo" add -A
expected="reports/sweep-1/example/baseline/report.html
reports/sweep-1/example/baseline/report.md"
got=$(unmarked_reports "$repo")
if [ "$got" != "$expected" ]; then
  printf 'FAIL: a marker of the wrong format, or outside <head>, was accepted; expected:\n%s\ngot:\n%s\n' "$expected" "$got" >&2
  exit 1
fi
echo "ok: only each format's own marker counts, and HTML's only in <head>"

unmarked=$(unmarked_reports "$root")
if [ -n "$unmarked" ]; then
  echo "FAIL: published reports without the public excerpt marker (a full report holds the paid guidance, ADR-0003; render the excerpt with --excerpt into its own --out directory):" >&2
  echo "$unmarked" >&2
  exit 1
fi
echo "ok: every published report is a public excerpt"


echo "== working tree"
gitleaks_in "$root" dir

if [ -d "$root/.git" ]; then
  echo "== git history"
  gitleaks_in "$root" git
else
  echo "== git history: skipped (.git is not a directory, e.g. a git worktree)"
fi
