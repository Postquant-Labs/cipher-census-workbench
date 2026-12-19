# T16: Tidewell's service mesh accepts plaintext beside its mTLS. Istio's
# default peer authentication is PERMISSIVE: a meshed workload's sidecar
# takes the mesh's mTLS, and passes on plaintext from anything outside the
# mesh as well. Tidewell sets no PeerAuthentication at baseline, so both
# booking-api's and notify-svc's sidecars take plaintext. From
# mid-migration, a STRICT PeerAuthentication for the notify namespace makes
# notify-svc's refuse it. booking stays PERMISSIVE at every stage: its
# ingress, ingress-nginx, is outside the mesh and reaches booking-api in
# plaintext, so STRICT would cut app.tidewell.test off from it. make reset,
# back to baseline, removes the STRICT policy again (scripts/cluster,
# prune_peer_authentications), which this check, at baseline, sees.
#
#   baseline       no PeerAuthentication; plaintext reaches both.
#   mid-migration  notify/default, STRICT; plaintext reaches booking-api only.
#   migrated       as at mid-migration.
#
# Proved on what runs:
# 1. Through the grant: the PeerAuthentications in the cluster are exactly
#    the stage's: none at baseline, then notify/default alone, STRICT for the
#    whole namespace (no selector, no port overrides).
# 2. Through the grant: the workbench's plaintext probe,
#    workbench-probe/plaintext-probe (clients/tidewell/cluster/base/
#    self-check.yaml), is one ready Pod outside the mesh: no sidecar, never
#    injected, in a namespace not labelled for the mesh.
# 3. As the workbench's self-check account, which may exec into the probe and
#    the sidecars (the grant may not exec: checks/lib.sh, self_check_kubectl),
#    curl in the probe sends a plaintext HTTP request to each service by its
#    Service name, as a client outside the mesh would. Every connection into
#    a meshed Pod is redirected to its sidecar (istio-init's iptables), so the
#    sidecar decides. What was observed on the running mesh (booking-api's
#    acceptance on Istio 1.31.5 and 1.32.1; notify-svc's acceptance on 1.31.5,
#    the only release it is PERMISSIVE on, and its refusal on both), and what
#    each observation proves:
#    booking-api  GET http://booking-api.booking.svc/healthz: 200, with the
#                 header `server: istio-envoy`, which booking-api (Express)
#                 does not send: its sidecar took the plaintext request and
#                 passed it on. Accepted, at every stage.
#    notify-svc   GET http://notify-svc.notify.svc:443/. notify-svc speaks TLS
#                 itself on that port (its own mTLS, T06), and its Service
#                 names the port https, so its sidecar, under PERMISSIVE,
#                 passes a plaintext connection through as TCP, byte for
#                 byte. Accepted: notify-svc's own answer to HTTP on a TLS
#                 port (Go's "400 Bad Request ... Client sent an HTTP request
#                 to an HTTPS server"), and the sidecar's own count of
#                 connections it accepted that were not mTLS grows
#                 (istio_tcp_connections_opened_total, reporter destination,
#                 connection_security_policy none, from Istio's telemetry;
#                 booking-api's calls count under mutual_tls). Refused: the
#                 sidecar resets the connection before a byte comes back
#                 (curl: exit 56, "Connection reset by peer"; an empty reply,
#                 52, would do too), and that count does not grow, while
#                 notify-svc is ready, answering booking-api over the mesh's
#                 mTLS (T14).
# 4. https://app.tidewell.test, through ingress-nginx, outside the mesh,
#    still reaches booking-api: /healthz answers 200, verified with
#    Tidewell's CA.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell
stage=$(client_stage "$client")
say "tidewell is at $stage"
case $stage in
  baseline) want_policies="" notify_takes=plaintext ;;
  mid-migration | migrated) want_policies="notify/default STRICT" notify_takes=mtls-only ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac

# 1. The PeerAuthentications, through the grant.
policies=$(grant_kubectl "$client" get peerauthentications.security.istio.io --all-namespaces -o json) \
  || fail "the grant cannot list the mesh's PeerAuthentications"
got=$(jq -r '[.items[] | "\(.metadata.namespace)/\(.metadata.name) \(.spec.mtls.mode // "UNSET")"
              + (if .spec.selector then " selector" else "" end)
              + (if .spec.portLevelMtls then " ports" else "" end)] | sort | join(", ")' <<<"$policies")
[ "$got" = "$want_policies" ] \
  || fail "the mesh's PeerAuthentications are '${got:-none}', not '${want_policies:-none}'"
if [ -z "$want_policies" ]; then
  say "no PeerAuthentication in the cluster: every meshed workload is PERMISSIVE, Istio's default"
else
  say "the only PeerAuthentication is $want_policies, for the whole namespace; booking has none, so is PERMISSIVE"
fi

# 2. The probe, and notify-svc's Pod, through the grant.
# ready_pod VAR NS APP: sets VAR to the name of APP's one ready Pod in NS
# (empty if it has not exactly one), with NS's Pods' JSON in $work/NS.json.
# Not called in a command substitution, so that fail ends the check.
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
ready_pod() {
  grant_kubectl "$client" -n "$2" get pods -l "app=$3" -o json >"$work/$2.json" \
    || fail "the grant cannot list $2's Pods"
  printf -v "$1" %s "$(jq -r '[.items[] | select(.metadata.deletionTimestamp == null)
          | select([.status.conditions[]? | select(.type == "Ready") | .status] == ["True"])
          | .metadata.name] | if length == 1 then .[0] else empty end' "$work/$2.json")"
}
labels=$(grant_kubectl "$client" get namespace workbench-probe -o json \
           | jq -c '.metadata.labels // {} | with_entries(select(.key | test("istio")))') \
  || fail "the grant cannot read the namespace workbench-probe"
[ "$labels" = "{}" ] || fail "workbench-probe is labelled for the mesh: $labels"
ready_pod probe workbench-probe plaintext-probe
[ -n "$probe" ] || fail "workbench-probe/plaintext-probe has not exactly one ready Pod"
meshed=$(jq -r --arg p "$probe" '.items[] | select(.metadata.name == $p)
           | [(.spec.containers[], .spec.initContainers[]?) | .name | select(startswith("istio-"))]
             + [.metadata.annotations // {} | keys[] | select(startswith("sidecar.istio.io/"))] | join(" ")' \
           "$work/workbench-probe.json")
[ -z "$meshed" ] || fail "workbench-probe/$probe is in the mesh: $meshed"
say "workbench-probe/$probe is ready, outside the mesh: no sidecar, never injected"
ready_pod notify_pod notify notify-svc
[ -n "$notify_pod" ] || fail "notify/notify-svc has not exactly one ready Pod"

# 3. Plaintext from the probe, as the self-check account.
# plaintext URL: runs curl for URL in the probe, setting rc to curl's exit
# status, code to the HTTP status (000 for none), server to the answer's
# Server header and body to the answer; curl's own complaint is in
# $work/curl.err. kubectl exec exits with curl's status, so a failure without
# curl's complaint is the exec's own.
plaintext() {
  local out last
  rc=0
  out=$(self_check_kubectl "$client" -n workbench-probe exec "$probe" -c probe -- \
          curl -sS --max-time 10 -w '\n%{http_code} %header{server}' "$1" 2>"$work/curl.err") || rc=$?
  [ "$rc" -eq 0 ] || grep -q '^curl: (' "$work/curl.err" \
    || fail "could not exec into workbench-probe/$probe as the self-check account: $(cat "$work/curl.err")"
  last=$(tail -n1 <<<"$out")
  code=${last%% *} server=${last#* }
  body=$(sed '$d' <<<"$out")
}
# not_mtls VAR: sets VAR to how many connections notify-svc's sidecar has
# accepted that were not the mesh's mTLS, by Istio's own telemetry.
not_mtls() {
  self_check_kubectl "$client" -n notify exec "$notify_pod" -c istio-proxy -- pilot-agent request GET stats \
    >"$work/stats" 2>"$work/stats.err" \
    || fail "could not read notify/$notify_pod's sidecar's statistics as the self-check account: $(grep -v GOMEMLIMIT "$work/stats.err")"
  printf -v "$1" %s "$(awk '
    /^istiocustom\.istio_tcp_connections_opened_total\.reporter\.destination\./ && /\.connection_security_policy\.none:/ { n += $2 }
    END { print n + 0 }' "$work/stats")"
}

plaintext http://booking-api.booking.svc/healthz
[ "$rc" = 0 ] && [ "$code" = 200 ] && [ "$server" = istio-envoy ] \
  || fail "plaintext to booking-api was not accepted by its sidecar (curl exit $rc, HTTP $code, server '$server'): $body $(cat "$work/curl.err")"
say "plaintext from outside the mesh reaches booking-api: HTTP $code, passed on by its sidecar (server: $server); PERMISSIVE"

not_mtls before
plaintext http://notify-svc.notify.svc:443/
not_mtls after
case $notify_takes in
  plaintext)
    [ "$rc" = 0 ] && [ "$code" = 400 ] && grep -q 'Client sent an HTTP request to an HTTPS server' <<<"$body" \
      || fail "plaintext to notify-svc did not reach it (curl exit $rc, HTTP $code): $body $(cat "$work/curl.err")"
    [ "$after" -gt "$before" ] \
      || fail "notify-svc answered, but its sidecar's count of connections that were not mTLS did not grow ($before, then $after)"
    say "plaintext from outside the mesh reaches notify-svc: it answers HTTP $code, '$(head -n1 <<<"$body")'; its sidecar's connections that were not mTLS: $before, then $after; PERMISSIVE"
    ;;
  mtls-only)
    case $rc in
      52 | 56) ;;
      *) fail "plaintext to notify-svc was not refused (curl exit $rc, HTTP $code): $body $(cat "$work/curl.err")" ;;
    esac
    [ "$after" -eq "$before" ] \
      || fail "notify-svc's sidecar accepted a connection that was not mTLS ($before, then $after)"
    say "plaintext from outside the mesh is refused by notify-svc's sidecar: $(sed 's/^curl: //' "$work/curl.err" | head -n1); its connections that were not mTLS stay $after; STRICT"
    ;;
esac

# 4. app.tidewell.test, through ingress-nginx, outside the mesh.
grant_kubectl "$client" -n booking get secret app-tls -o jsonpath='{.data.ca\.crt}' | base64 -d >"$work/tidewell-ca.crt" \
  || fail "the grant cannot read booking/app-tls's CA"
code=$(curl -sS --max-time 10 --cacert "$work/tidewell-ca.crt" -o /dev/null -w '%{http_code}' https://app.tidewell.test/healthz) \
  || fail "https://app.tidewell.test/healthz did not answer"
[ "$code" = 200 ] || fail "https://app.tidewell.test/healthz answered HTTP $code"
say "https://app.tidewell.test still reaches booking-api, from ingress-nginx outside the mesh: /healthz answers $code"
