# The login for Harrow & Vale's customer portal, panva/node-oidc-provider: an
# unplanted codebase, on the forge as harrow-vale/node-oidc-provider,
# unmodified at the commit clients/unplanted-codebases pins. Its findings are
# real, and nobody staged them, so this proves only that the forge holds that
# commit, with node-oidc-provider's own MIT license.
source "$(dirname "$0")/../lib.sh"

prove_unplanted_codebase harrow-vale node-oidc-provider
