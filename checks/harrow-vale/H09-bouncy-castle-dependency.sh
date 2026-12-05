# H09: Bouncy Castle is in dispatch's dependency manifest (pom.xml), at every
# stage, on the same lines. Proved on the codebase as the sweeper sees it:
# cloned from the forge with Harrow & Vale's repository token, at the head the
# client's stage says.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
say "harrow-vale is at $(client_stage harrow-vale)"
clone_staged_codebase harrow-vale dispatch "$work/dispatch"
cd "$work/dispatch"

say "dispatch's pom.xml depends on Bouncy Castle:"
line_at . pom.xml 16 '<bouncycastle\.version>1\.78\.1</bouncycastle\.version>'
line_at . pom.xml 22 '<groupId>org\.bouncycastle</groupId>'
line_at . pom.xml 23 '<artifactId>bcprov-jdk18on</artifactId>'
line_at . pom.xml 27 '<groupId>org\.bouncycastle</groupId>'
line_at . pom.xml 28 '<artifactId>bcpkix-jdk18on</artifactId>'

# They are direct dependencies, in <dependencies>, and not commented out
# (comments are dropped before matching; no Maven here, only text tools).
deps=$(sed -n '/<dependencies>/,/<\/dependencies>/p' pom.xml | tr -d ' \n' \
  | sed 's/<!--\([^-]\|-[^-]\)*-->//g' \
  | { grep -oE '<dependency><groupId>org\.bouncycastle</groupId><artifactId>[^<]*</artifactId>' || true; } \
  | sed 's/.*<artifactId>\(.*\)<\/artifactId>/\1/' | xargs)
[ "$deps" = "bcprov-jdk18on bcpkix-jdk18on" ] \
  || fail "dispatch's Bouncy Castle dependencies are '$deps', expected 'bcprov-jdk18on bcpkix-jdk18on'"
say "direct Bouncy Castle dependencies: $deps"
