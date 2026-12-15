# The forced-command SSH grant Harrow & Vale hands over, grant-collector,
# through which its hosts' planted problems are swept. The manifest names one
# forced-command key for hv-app01, hv-mail01 and hv-customs01, so the same key
# is in place on each, and really restricted on each: it runs only the
# product's collector for Harrow & Vale Logistics (the stub, unless a real
# census is mounted; ADR-0006), and an
# arbitrary command, port forwarding and a PTY are all refused. Were local
# forwarding allowed, it would reach Tomcat on hv-app01's port 8443, Postfix
# on hv-mail01's port 25 and nginx on hv-customs01's port 443.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

prove_minimal_grant harrow-vale 'Harrow & Vale Logistics' grant-collector larkspur@hv-app01 8443
prove_minimal_grant harrow-vale 'Harrow & Vale Logistics' grant-collector larkspur@hv-mail01 25
prove_minimal_grant harrow-vale 'Harrow & Vale Logistics' grant-collector larkspur@hv-customs01 443
