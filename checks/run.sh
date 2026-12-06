#!/usr/bin/env bash
# Runs the self-checks, from inside the sweeper (`make check`).
#
# Self-checks live at checks/<client>/<manifest-id>-<slug>.sh, one per planted
# problem (plus, for a problem with an access grant, one proving the corrected
# grant is in place). A grant that serves several planted problems, such as a
# repository token, has its own check at checks/<client>/grant-<slug>.sh, and
# an unplanted codebase at checks/<client>/unplanted-<repo>.sh. A certificate
# of the workbench's own infrastructure that a sweep sees, and that must be the
# same on every bring-up, has checks/<client>/stable-<slug>.sh (the forge's,
# which belongs to no client, checks/forge/stable-forge-cert.sh). An address
# the workbench's own infrastructure publishes, which a sweep follows, and
# which the sweeper must reach, has checks/<client>/reachable-<slug>.sh. Pass
# manifest IDs or prefixes (e.g. Q02 H03, grant, unplanted, stable, reachable)
# to run only those.
set -uo pipefail

here=$(cd "$(dirname "$0")" && pwd)
passed=0
failed=0
failures=()

for check in "$here"/*/*.sh; do
  [ -e "$check" ] || continue
  name=$(basename "$check" .sh)
  if [ $# -gt 0 ]; then
    match=no
    for want in "$@"; do [[ $name == "$want"* ]] && match=yes; done
    [ "$match" = yes ] || continue
  fi
  client=$(basename "$(dirname "$check")")
  echo "--- $client/$name"
  if bash "$check"; then
    echo "PASS $client/$name"
    passed=$((passed + 1))
  else
    echo "FAIL $client/$name"
    failed=$((failed + 1))
    failures+=("$client/$name")
  fi
done

echo
echo "$passed passed, $failed failed"
if [ $((passed + failed)) -eq 0 ]; then
  echo "no self-checks matched${*:+: $*}" >&2
  exit 1
fi
for f in "${failures[@]+"${failures[@]}"}"; do echo "  failed: $f"; done
[ "$failed" -eq 0 ]
