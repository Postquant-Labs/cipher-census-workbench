# Every Ingress in Tidewell's cluster publishes, as its load-balancer status,
# an address the sweeper reaches on 443, serving that Ingress's hosts: not
# kind's `localhost`, which a sweep through the grant would probe from the
# sweeper and report as unreachable, noise no real cluster makes. Not a
# planted problem: the workbench's own infrastructure, which a sweep follows.
#
# ingress-nginx publishes app.tidewell.test, the name the node has on the
# workbench network, as every Ingress's status (--publish-status-address,
# scripts/cluster addons): a name, not the node's Docker-assigned address, so
# a cluster made anew by make down / make up publishes the same one.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell

ingresses=$(grant_kubectl "$client" get ingresses.networking.k8s.io --all-namespaces -o json) \
  || fail "the grant cannot list Ingresses"
[ "$(jq '.items | length' <<<"$ingresses")" -gt 0 ] || fail "the grant sees no Ingress"

# One line per Ingress: namespace/name, its published addresses (comma-
# separated, an IP or a hostname each), and the hosts its rules route.
while read -r ingress addresses hosts; do
  [ "$addresses" != - ] || fail "$ingress publishes no load-balancer address"
  for address in ${addresses//,/ }; do
    case $address in
      localhost | localhost.* | 127.* | ::1) fail "$ingress publishes $address as its load-balancer address" ;;
    esac
    getent hosts "$address" >/dev/null \
      || fail "$ingress's load-balancer address $address does not resolve from the sweeper"
    # Reached on 443 at that address, it serves each of the Ingress's hosts
    # (by SNI) their own certificate.
    [ -n "$hosts" ] || fail "$ingress routes no host, so nothing proves $address serves it on 443"
    for host in ${hosts//,/ }; do
      names=$({ openssl s_client -connect "$address:443" -servername "$host" </dev/null 2>/dev/null || true; } \
                | openssl x509 -noout -ext subjectAltName 2>/dev/null) || names=
      tr ',' '\n' <<<"$names" | tr -d ' ' | grep -qxF "DNS:$host" \
        || fail "$ingress's load-balancer address $address does not serve $host on 443"
    done
    say "$ingress publishes $address, which the sweeper reaches on 443 serving ${hosts//,/ and }"
  done
done < <(jq -r '.items[] | [
    "\(.metadata.namespace)/\(.metadata.name)",
    ([.status.loadBalancer.ingress[]? | .ip // .hostname] | if length == 0 then "-" else join(",") end),
    ([.spec.rules[]?.host // empty] | join(","))
  ] | join(" ")' <<<"$ingresses")
