# The repository token Quillfeather hands over for its `quillfeather`
# organization on the forge, through which Q04, Q05 and Q06 are swept. It is
# read-only: it clones the shop codebase and lists only Quillfeather's
# repositories, and it is refused a push and the creation of a repository.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_repo_token_grant quillfeather shop
