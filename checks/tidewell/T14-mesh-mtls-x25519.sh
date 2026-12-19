# T14: booking-api's calls to notify-svc go over Tidewell's service mesh,
# Istio in sidecar mode, whose mTLS key exchange is set by the mesh's
# version (its Envoy), not by the services. Tidewell upgrades the mesh from
# Istio 1.31.5 to 1.32.1 by canary revision, as Istio recommends:
#   baseline       one control plane, istiod revision 1-31-5, and 1.31.5
#                  sidecars (Envoy 1.39): X25519, classical.
#   mid-migration  istiod 1-32-1 installed beside 1-31-5, but booking and
#                  notify still labelled for 1-31-5, so their sidecars are
#                  still 1.31.5: X25519. The control plane was upgraded, the
#                  data plane was not.
#   migrated       booking and notify relabelled for 1-32-1, their Pods
#                  restarted onto 1.32.1 sidecars (Envoy 1.40, whose default
#                  groups put X25519MLKEM768 first), and 1-31-5 removed:
#                  X25519MLKEM768, hybrid.
#
# Proved on what runs:
# 1. Through the grant: the istiod Deployments in istio-system are exactly
#    the stage's revisions, each running its Istio release's pilot image,
#    pinned by digest, ready, with its sidecar injector, and no other
#    injector; Istio's default validating webhook is served by the stage's
#    default revision; only the booking and notify namespaces are labelled
#    for injection, for the stage's sidecar revision; the mesh's root there
#    is the CA loaded into istio-system/istio-ca-secret; and every Pod with
#    a sidecar is one of theirs, and every one of theirs has that revision's
#    sidecar (Istio's proxyv2 image, by digest), injected by it, ready.
# 2. As the workbench's self-check account (not the grant, which may not
#    exec: checks/lib.sh, self_check_kubectl): booking-api's sidecar's Envoy
#    version, and that the workload certificate it holds was issued by that
#    same CA (whichever revision issued it), then the sidecars' own Envoy
#    statistics, from
#    `pilot-agent request GET stats` in each sidecar, before and after this
#    check makes a booking at https://app.tidewell.test (signed in as T15
#    is), which makes booking-api call notify-svc. Each connection's TLS
#    handshake counts one on its negotiated group, ssl.curves.<group>, in the
#    scope of the connection's side:
#      booking-api's sidecar, the client:
#        cluster.outbound|443||notify-svc.notify.svc.cluster.local;.ssl.curves.<group>
#        (the outbound cluster for notify-svc's port 443; Istio names its
#        clusters' statistics with the trailing ';')
#      notify-svc's sidecar, the server:
#        listener.0.0.0.0_15006.ssl.curves.<group>
#        (the sidecar's inbound listener, port 15006, which every meshed
#        connection to the Pod arrives on)
#    These names were read off the running mesh, after a call from
#    booking-api to notify-svc: on Istio 1.31.5 (Envoy 1.39.7), with the
#    group X25519, and on Istio 1.32.1 (Envoy 1.40), with X25519MLKEM768.
#    Envoy keeps them only because the mesh's proxyStatsMatcher includes
#    .ssl. statistics (clients/tidewell/cluster/mesh/render): Istio's
#    default inclusion list leaves them out. The booking must add a
#    handshake on the stage's group on both sides, and neither side may ever
#    have negotiated any other group.
# booking-api's own call to notify-svc then fails, inside the mesh's mTLS
# (booking-api does not trust Tidewell's CA, and presents no client
# certificate), as it did before the mesh: the mesh's handshake is made
# when the connection is, before booking-api's own.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell
stage=$(client_stage "$client")
say "tidewell is at $stage"

# release REVISION: sets pilot, proxy and envoy_want to the Istio release
# REVISION runs: its images, by digest (as clients/tidewell/cluster/mesh/render
# pins them), and its Envoy's minor version.
release() {
  case $1 in
    1-31-5)
      pilot=docker.io/istio/pilot:1.31.5@sha256:003dcc55825e30df4a77160a6398eee3abfb435ecb30ea13b10210f966d12094
      proxy=docker.io/istio/proxyv2:1.31.5@sha256:3a859d99ee5716a74a858769ea458c8324fa4f4b284ed34dacb4ea57393edeef
      envoy_want=1.39 ;;
    1-32-1)
      pilot=docker.io/istio/pilot:1.32.1@sha256:7ab71cdb23ece0dfb2af6a517e370f1d78499c28325248131e72dbd009cc636f
      proxy=docker.io/istio/proxyv2:1.32.1@sha256:1fff279f1949f8739496a194dd7ea73745303f6d20d0abff5d7fdb7ce5411384
      envoy_want=1.40 ;;
    *) fail "no pinned Istio release for revision $1" ;;
  esac
}

# The stage's control-plane revisions (every istiod running), the one
# serving Istio's default validating webhook, the one booking and notify are
# labelled for (their sidecars' revision), and the group their mTLS
# negotiates.
case $stage in
  baseline) revisions="1-31-5" default_rev=1-31-5 rev=1-31-5 want=X25519 ;;
  mid-migration) revisions="1-31-5 1-32-1" default_rev=1-31-5 rev=1-31-5 want=X25519 ;;
  migrated) revisions="1-32-1" default_rev=1-32-1 rev=1-32-1 want=X25519MLKEM768 ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac
client_scope="cluster.outbound|443||notify-svc.notify.svc.cluster.local;"
server_scope=listener.0.0.0.0_15006

# 1. The control plane, through the grant.
running=$(grant_kubectl "$client" -n istio-system get deployments -l app=istiod -o json) \
  || fail "the grant cannot list the Deployments in istio-system"
got=$(jq -r '[.items[].metadata.name] | sort | join(" ")' <<<"$running")
expected=$(for r in $revisions; do echo "istiod-$r"; done | sort | xargs)
[ "$got" = "$expected" ] || fail "the istiod Deployments are '$got', not $expected"
for r in $revisions; do
  release "$r"
  deploy=$(jq --arg name "istiod-$r" '.items[] | select(.metadata.name == $name)' <<<"$running")
  image=$(jq -r '[.spec.template.spec.containers[].image] | join(" ")' <<<"$deploy")
  [ "$image" = "$pilot" ] || fail "istiod-$r runs '$image', not $pilot"
  jq -e '.spec.replicas > 0 and .status.readyReplicas == .spec.replicas' <<<"$deploy" >/dev/null \
    || fail "istiod-$r is not ready: $(jq -c .status <<<"$deploy")"
  say "istio-system/istiod-$r runs $pilot, ready"
done
# From here on, the release of the revision booking and notify are on.
release "$rev"
proxy_digest=${proxy#*@}
injectors=$(grant_kubectl "$client" get mutatingwebhookconfigurations -o json \
              | jq -r '[.items[].metadata.name | select(startswith("istio-"))] | sort | join(" ")') \
  || fail "the grant cannot list the mutating webhooks"
expected=$(for r in $revisions; do echo "istio-sidecar-injector-$r"; done | sort | xargs)
[ "$injectors" = "$expected" ] || fail "Istio's sidecar injectors are '$injectors', not $expected"
say "the sidecar injectors are exactly $expected"
served_by=$(grant_kubectl "$client" get validatingwebhookconfiguration istiod-default-validator \
              -o jsonpath='{.webhooks[*].clientConfig.service.name}') \
  || fail "the grant cannot read Istio's default validating webhook, istiod-default-validator"
[ "$served_by" = "istiod-$default_rev" ] \
  || fail "Istio's default validating webhook is served by '$served_by', not istiod-$default_rev"
say "Istio's default validating webhook is served by the default revision, istiod-$default_rev"

labelled=$(grant_kubectl "$client" get namespaces -l istio.io/rev -o json \
             | jq -r '[.items[] | "\(.metadata.name)=\(.metadata.labels["istio.io/rev"])"] | sort | join(" ")') \
  || fail "the grant cannot list namespaces"
[ "$labelled" = "booking=$rev notify=$rev" ] \
  || fail "the namespaces labelled istio.io/rev are '$labelled', not booking and notify for $rev"
legacy=$(grant_kubectl "$client" get namespaces -l istio-injection -o name) \
  || fail "the grant cannot list namespaces labelled istio-injection"
[ -z "$legacy" ] || fail "namespaces are labelled istio-injection too: $legacy"
say "only booking and notify are labelled for injection, istio.io/rev=$rev"

# Every revision issues under the CA loaded into istio-system/istio-ca-secret
# (scripts/cluster, mesh), not one it made itself: the root the running
# control plane hands booking and notify is that Secret's certificate.
ca=$(grant_kubectl "$client" -n istio-system get secret istio-ca-secret -o jsonpath='{.data.ca-cert\.pem}' | base64 -d) \
  || fail "the grant cannot read istio-system/istio-ca-secret"
[ -n "$ca" ] || fail "istio-system/istio-ca-secret holds no ca-cert.pem"
for ns in booking notify; do
  root=$(grant_kubectl "$client" -n "$ns" get configmap istio-ca-root-cert -o jsonpath='{.data.root-cert\.pem}') \
    || fail "the grant cannot read $ns/istio-ca-root-cert"
  [ "$root" = "$ca" ] || fail "$ns/istio-ca-root-cert is not the CA in istio-system/istio-ca-secret: istiod made its own"
done
say "the mesh's root in booking and notify is the CA loaded into istio-system/istio-ca-secret"

# Every Pod with a sidecar, and every Pod in booking and notify.
pods=$(grant_kubectl "$client" get pods --all-namespaces -o json \
         | jq '[.items[] | select(.metadata.deletionTimestamp == null)
                | {ns: .metadata.namespace, name: .metadata.name, app: .metadata.labels.app,
                   status: (.metadata.annotations["sidecar.istio.io/status"] // ""),
                   ready: ([.status.conditions[]? | select(.type == "Ready") | .status] == ["True"]),
                   sidecar: ([.spec.containers[], .spec.initContainers[]? | select(.name == "istio-proxy") | .image] | first),
                   sidecar_id: ([.status.containerStatuses[]?, .status.initContainerStatuses[]?
                                 | select(.name == "istio-proxy") | .imageID] | first)}]') \
  || fail "the grant cannot list the cluster's Pods"
meshed=$(jq -r '[.[] | select(.sidecar != null) | "\(.ns)/\(.name)"] | sort | join(" ")' <<<"$pods")
theirs=$(jq -r '[.[] | select(.ns == "booking" or .ns == "notify") | "\(.ns)/\(.name)"] | sort | join(" ")' <<<"$pods")
[ -n "$theirs" ] || fail "booking and notify have no Pods"
[ "$meshed" = "$theirs" ] \
  || fail "the Pods with a sidecar are '$meshed', not booking's and notify's, '$theirs'"
bad=$(jq -r --arg proxy "$proxy" --arg digest "$proxy_digest" --arg rev "$rev" '.[]
        | select(.ns == "booking" or .ns == "notify")
        | select(.sidecar != $proxy or (.sidecar_id | tostring | endswith("@" + $digest) | not)
                 or (.status | contains("\"revision\":\"" + $rev + "\"") | not) or (.ready | not))
        | "\(.ns)/\(.name): \(.sidecar) (\(.sidecar_id)), ready \(.ready), \(.status)"' <<<"$pods")
[ -z "$bad" ] || fail "Pods not on revision $rev's sidecar, $proxy, ready: $bad"
say "the Pods with a sidecar are exactly booking's and notify's ($meshed), each $proxy, injected by $rev, ready; nothing else is injected"

# 2. The sidecars' statistics, as the self-check account.
# pod NS APP: the name of APP's one ready Pod in NS.
pod() {
  jq -r --arg ns "$1" --arg app "$2" '[.[] | select(.ns == $ns and .app == $app and .ready) | .name] | if length == 1 then .[0] else empty end' <<<"$pods"
}
booking_pod=$(pod booking booking-api)
[ -n "$booking_pod" ] || fail "booking/booking-api has not exactly one ready Pod"
notify_pod=$(pod notify notify-svc)
[ -n "$notify_pod" ] || fail "notify/notify-svc has not exactly one ready Pod"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
# envoy NS POD PATH FILE: GETs PATH from POD's sidecar's Envoy admin
# interface into FILE.
envoy() {
  self_check_kubectl "$client" -n "$1" exec "$2" -c istio-proxy -- pilot-agent request GET "$3" \
    >"$4" 2>"$work/envoy.err" \
    || fail "could not read $3 from $1/$2's sidecar as the self-check account: $(grep -v GOMEMLIMIT "$work/envoy.err")"
}
# curves FILE SCOPE: prints "<group> <count>" for each ssl.curves counter in
# SCOPE.
curves() {
  awk -v p="$2.ssl.curves." 'index($1, p) == 1 { g = substr($1, length(p) + 1); sub(/:$/, "", g); print g, $2 }' "$1"
}
# count CURVES GROUP: GROUP's count in CURVES, 0 if it has none.
count() { awk -v g="$2" '$1 == g { n = $2 } END { print n + 0 }' <<<"$1"; }

envoy booking "$booking_pod" server_info "$work/server_info"
envoy_version=$(jq -r .version "$work/server_info")
grep -qF "/$envoy_want." <<<"$envoy_version" \
  || fail "booking-api's sidecar runs Envoy '$envoy_version', not $envoy_want"
say "booking/$booking_pod's sidecar runs Envoy $envoy_version"

# The CA that issued the workload certificate booking-api's sidecar holds is
# the one in istio-system/istio-ca-secret: the revision that injected it
# issues under the committed root, not one it made itself.
envoy booking "$booking_pod" certs "$work/certs"
ca_serial=$(openssl x509 -noout -serial <<<"$ca" | sed 's/^serial=//; s/^0*//' | tr '[:upper:]' '[:lower:]')
held=$(jq -r '[.certificates[].ca_cert[]?.serial_number] | map(sub("^0+"; "") | ascii_downcase) | unique | join(" ")' "$work/certs")
[ -n "$ca_serial" ] && [ "$held" = "$ca_serial" ] \
  || fail "booking-api's sidecar trusts the CAs with serials '$held', not istio-ca-secret's, $ca_serial"
say "its workload certificate chains to istio-ca-secret's CA (serial $ca_serial), issued by revision $rev"

envoy booking "$booking_pod" stats "$work/client.before"
envoy notify "$notify_pod" stats "$work/server.before"
before_client=$(curves "$work/client.before" "$client_scope")
before_server=$(curves "$work/server.before" "$server_scope")

# booking-api calls notify-svc for every booking it makes.
booking_session_key "$work"
token=$(booking_session_token "$work/booking-jwt.key" t14-self-check "T14 self-check") \
  || fail "could not sign a session token with booking/booking-jwt's key"
booking=$(curl -sS --fail --max-time 20 --cacert "$work/tidewell-ca.crt" -H "authorization: Bearer $token" \
  -H 'content-type: application/json' -d '{"serviceId":"haircut","startsAt":"2027-01-15T10:00:00Z"}' \
  https://app.tidewell.test/bookings) \
  || fail "POST https://app.tidewell.test/bookings was refused"
id=$(jq -r '.id // empty' <<<"$booking")
[ -n "$id" ] || fail "POST https://app.tidewell.test/bookings answered no booking: $booking"
say "made booking $id at https://app.tidewell.test, so booking-api called notify-svc"

envoy booking "$booking_pod" stats "$work/client.after"
envoy notify "$notify_pod" stats "$work/server.after"
after_client=$(curves "$work/client.after" "$client_scope")
after_server=$(curves "$work/server.after" "$server_scope")

for side in client server; do
  before=before_$side after=after_$side scope=${side}_scope
  b=$(count "${!before}" "$want") a=$(count "${!after}" "$want")
  [ "$a" -gt "$b" ] \
    || fail "the $side side's $want handshakes did not grow with the booking ($b, then $a): ${!scope}.ssl.curves: $(xargs <<<"${!after}")"
  others=$(awk -v g="$want" '$1 != g && $2 > 0' <<<"${!after}" | xargs)
  [ -z "$others" ] || fail "the $side side has negotiated groups besides $want: $others"
  say "  ${!scope}.ssl.curves.$want: $b, then $a; no other group"
done
case $want in
  X25519) kind="classical only" ;;
  *) kind="hybrid, every handshake" ;;
esac
say "booking-api to notify-svc goes over the mesh's mTLS, negotiating $want, $kind, at $stage"
