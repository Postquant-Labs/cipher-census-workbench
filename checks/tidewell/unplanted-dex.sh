# Tidewell's SSO, dexidp/dex: an unplanted codebase, on the forge as
# tidewell/dex, unmodified at the commit clients/unplanted-codebases pins. Its
# findings are real, and nobody staged them, so this proves only that the
# forge holds that commit, with dex's own Apache-2.0 license.
source "$(dirname "$0")/../lib.sh"

prove_unplanted_codebase tidewell dex
