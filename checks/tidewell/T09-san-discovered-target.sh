# T09: the ingress certificate's SAN names legacy-billing.tidewell.test, a host
# that runs on the workbench (tw-billing01) but is in no grant: a discovered
# target, which the product reports and never touches. At every stage.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell
host=app.tidewell.test
target=legacy-billing.tidewell.test
names='legacy-billing|tw-billing01'
say "tidewell is at $(client_stage tidewell)"

# 1. The certificate app.tidewell.test serves names it.
cert=$(server_cert "$host" 443) || fail "$host presented no certificate"
san=$(openssl x509 -noout -ext subjectAltName <<<"$cert" | tail -n +2 | xargs)
grep -q "DNS:$target" <<<"$san" || fail "$host's certificate SAN does not name $target: $san"
say "$host's certificate SAN: $san"

# 2. It runs on the workbench: the sweeper reaches it, serving its own
#    certificate, at an address that is not the cluster's.
target_cert=$(server_cert "$target" 443) || fail "$target is not reachable from the sweeper"
openssl x509 -noout -ext subjectAltName <<<"$target_cert" | grep -q "DNS:$target" \
  || fail "$target serves a certificate that does not name it"
target_ip=$(getent hosts "$target" | awk '{ print $1 }')
cluster_ips=$(getent hosts "$host" api.tidewell.test | awk '{ print $1 }' | sort -u | xargs)
[ -n "$target_ip" ] && ! grep -qw "$target_ip" <<<"$cluster_ips" \
  || fail "$target ($target_ip) is at the cluster's address ($cluster_ips)"
say "$target is reachable at $target_ip, not the cluster's address ($cluster_ips), serving $(openssl x509 -noout -subject <<<"$target_cert")"

# 3. No grant names it: not the SSH grant keys, the repository tokens or the
#    kubeconfigs the sweeper holds, for any client.
for dir in "$GRANTS_DIR" "$REPO_TOKENS_DIR" "$KUBECONFIGS_DIR"; do
  [ -n "$(ls -A "$dir" 2>/dev/null)" ] || fail "the sweeper holds no grants in $dir"
done
rc=0
named=$(grep -rlIiE "$names" "$GRANTS_DIR" "$REPO_TOKENS_DIR" "$KUBECONFIGS_DIR") || rc=$?
[ "$rc" -le 1 ] || fail "could not search the grants for $target (grep exit $rc)"
[ -z "$named" ] || fail "a grant names $target: $named"
say "no grant in $GRANTS_DIR, $REPO_TOKENS_DIR or $KUBECONFIGS_DIR names $target"

# 4. And the cluster grant does not reach it: no Ingress routes it, and no
#    Service, Endpoints or EndpointSlice in the cluster names it or its
#    address. Only the Certificate's dnsNames and the certificate itself do,
#    which is the planted problem.
for kind in ingresses.networking.k8s.io services endpoints endpointslices.discovery.k8s.io; do
  objects=$(grant_kubectl "$client" get "$kind" --all-namespaces -o json) || fail "the grant cannot list $kind"
  hits=$(jq -r --arg ip "$target_ip" --arg re "$names" '
    .items[] | select(
      ([.. | strings | select(test($re; "i") or . == $ip)] | length) > 0)
    | "\(.metadata.namespace)/\(.metadata.name)"' <<<"$objects")
  [ -z "$hits" ] || fail "$kind in the cluster name $target: $(xargs <<<"$hits")"
done
say "no Ingress, Service, Endpoints or EndpointSlice in the cluster names $target or $target_ip"
