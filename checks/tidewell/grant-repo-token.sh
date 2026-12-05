# The repository token Tidewell Scheduling hands over for its `tidewell`
# organization on the forge, through which T01, T02, T07 and T08 are swept.
# It is read-only: it clones the booking-api and notify-svc codebases and dex
# (an unplanted codebase) and lists only Tidewell's repositories, and it is
# refused a push and the creation of a repository. See
# clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_repo_token_grant tidewell booking-api notify-svc dex
