# The repository token Quillfeather hands over for its `quillfeather`
# organization on the forge, through which Q04 and Q05 are swept. It is
# read-only: it clones the shop codebase and lists only Quillfeather's
# repositories, and it is refused a push and the creation of a repository.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=quillfeather
repo=$client/shop
url=$FORGE_URL/$repo.git
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

# 1. Without a token the forge refuses, so what follows is the token's doing.
# It must be refused for want of credentials (git, unable to prompt, cannot
# answer the forge's 401), not for some other reason such as the forge being down.
rc=0
out=$(GIT_TERMINAL_PROMPT=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
        git -c credential.helper= ls-remote "$url" 2>&1) || rc=$?
[ "$rc" -ne 0 ] || fail "$repo can be read without a token"
grep -q 'could not read Username' <<<"$out" \
  || fail "reading $repo without a token failed, but not by asking for credentials: $out"
say "without a token, reading $repo is refused: $(tail -n1 <<<"$out")"

# 2. The token clones the codebase.
clone_codebase "$client" shop "$work/shop"
say "the token clones $repo: $(git -C "$work/shop" log --oneline -1)"

# 3. The token lists Quillfeather's repositories, and only those.
resp=$(grant_api "$client" GET "/orgs/$client/repos")
status=$(tail -n1 <<<"$resp")
[ "$status" = 200 ] || fail "the token cannot list $client's repositories (HTTP $status): $resp"
names=$(sed '$d' <<<"$resp" | jq -r '.[].full_name' | sort | xargs)
[ "$names" = "$repo" ] || fail "the token lists $client's repositories as '$names', expected '$repo'"
say "the token lists $client's repositories: $names"

# 4. A push is refused, and the pushed branch does not reach the forge.
branch=push-probe-$RANDOM$RANDOM
git -C "$work/shop" -c user.name=sweeper -c user.email=sweeper@larkspur.test \
  commit --quiet --allow-empty -m "push probe"
rc=0
out=$(grant_git "$client" -C "$work/shop" push origin "HEAD:refs/heads/$branch" 2>&1) || rc=$?
[ "$rc" -ne 0 ] || fail "the token was allowed to push $branch to $repo: $out"
heads=$(grant_git "$client" ls-remote --heads "$url" 2>&1) || fail "listing $repo's branches failed: $heads"
! grep -q "refs/heads/$branch" <<<"$heads" \
  || fail "the push of $branch failed but the branch is on the forge"
say "a push is refused: $(grep -m1 -iE 'denied|forbidden|403' <<<"$out" || tail -n1 <<<"$out")"

# 5. Creating a repository is refused, in the organization and as the user.
for path in "/orgs/$client/repos" /user/repos; do
  resp=$(grant_api "$client" POST "$path" --data '{"name":"create-probe"}')
  status=$(tail -n1 <<<"$resp")
  [ "$status" = 403 ] \
    || fail "creating a repository at $path was not refused with 403 (HTTP $status): $resp"
  say "creating a repository at $path is refused: HTTP $status"
done
