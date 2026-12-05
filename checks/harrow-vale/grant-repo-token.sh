# The repository token Harrow & Vale hands over for its `harrow-vale`
# organization on the forge, through which H06, H07, H08 and H09 are swept.
# It is read-only: it clones the dispatch and portal codebases and
# node-oidc-provider (an unplanted codebase) and lists only Harrow & Vale's
# repositories, and it is refused a push and the creation of a repository. See
# clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_repo_token_grant harrow-vale dispatch portal node-oidc-provider
