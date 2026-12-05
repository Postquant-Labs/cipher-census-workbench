# The forced-command SSH grant Harrow & Vale hands over, grant-collector,
# through which its hosts' planted problems are swept. The manifest names one
# forced-command key for hv-app01 and hv-mail01, so the same key is in place
# on both, and really restricted on each: it runs only the collector, and an
# arbitrary command, port forwarding and a PTY are all refused. Were local
# forwarding allowed, it would reach Tomcat on hv-app01's port 8443 and
# Postfix on hv-mail01's port 25.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_minimal_grant harrow-vale grant-collector larkspur@hv-app01 8443
prove_minimal_grant harrow-vale grant-collector larkspur@hv-mail01 25
