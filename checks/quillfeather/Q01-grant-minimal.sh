# Q01, the corrected grant: grant-minimal, the grant the product asks for in
# place of grant-overprivileged, is in place on qf-web01 and really restricted.
# It can only run its forced command, the product's collector for Quillfeather
# Florist (the stub, unless a real census is mounted; ADR-0006); an arbitrary
# command, port forwarding and a PTY are all refused. Were local forwarding
# allowed, it would reach nginx on qf-web01's port 80.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_minimal_grant quillfeather 'Quillfeather Florist' grant-minimal larkspur@qf-web01 80
