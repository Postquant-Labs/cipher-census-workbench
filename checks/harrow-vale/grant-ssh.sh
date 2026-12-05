# The forced-command SSH grant Harrow & Vale hands over, grant-collector,
# through which its hosts' planted problems are swept. It is in place on
# hv-app01 and really restricted: it runs only the collector, and an arbitrary
# command, port forwarding and a PTY are all refused. Were local forwarding
# allowed, it would reach Tomcat on hv-app01's port 8443.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_minimal_grant harrow-vale grant-collector larkspur@hv-app01 8443
