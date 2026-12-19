# Tidewell's access grant: the larkspur-sweep service account, which can only
# get and list, across every namespace. The sweeper holds it as a kubeconfig
# (/workbench/kubeconfigs/tidewell), and every other Tidewell cluster check
# reads the cluster through it. Proved with the API's own answer, a
# SelfSubjectRulesReview in each namespace: creating one asks the API server
# what this account may do, and changes nothing in the cluster (every
# authenticated account may create one, by Kubernetes' default
# system:basic-user role).
# See clients/tidewell/MANIFEST.md and clients/tidewell/cluster/base/grant.yaml.
source "$(dirname "$0")/../lib.sh"

client=tidewell
account=system:serviceaccount:larkspur:larkspur-sweep

# 1. The kubeconfig reaches the API server at api.tidewell.test, verifying its
#    certificate, and authenticates as the service account.
server=$(grant_kubectl "$client" config view --minify -o jsonpath='{.clusters[0].cluster.server}')
[ "$server" = https://api.tidewell.test:6443 ] || fail "the kubeconfig names the API server '$server'"
insecure=$(grant_kubectl "$client" config view --minify -o jsonpath='{.clusters[0].cluster.insecure-skip-tls-verify}')
[ -z "$insecure" ] || fail "the kubeconfig skips verifying the API server's certificate"
who=$(grant_kubectl "$client" auth whoami -o jsonpath='{.status.userInfo.username}') \
  || fail "the kubeconfig does not authenticate at $server"
[ "$who" = "$account" ] || fail "the kubeconfig authenticates as '$who', not $account"
say "the kubeconfig authenticates at $server as $who"

# 2. In every namespace, the API says the account may only get and list.
#    Allowed besides: `create` on the self-review resources (asking what one
#    may do, not a write), which every authenticated account has, and `get`
#    on non-resource URLs (discovery, /healthz). Anything else fails: another
#    verb (a write, escalate, bind, impersonate, "*"), any resource or API
#    group "*" (which would include subresources), and any subresource
#    (pods/exec, pods/attach, pods/portforward, nodes/proxy, services/proxy,
#    pods/log), since exec and attach upgrade a GET to a websocket.
namespaces=$(grant_kubectl "$client" get namespaces -o jsonpath='{.items[*].metadata.name}') \
  || fail "the grant cannot list namespaces"
for ns in $namespaces; do
  review=$(printf '{"apiVersion":"authorization.k8s.io/v1","kind":"SelfSubjectRulesReview","spec":{"namespace":"%s"}}' "$ns" \
             | grant_kubectl "$client" create -f - -o json) \
    || fail "could not review the grant's rules in $ns"
  [ "$(jq -r '.status.incomplete' <<<"$review")" = false ] \
    || fail "the API could not list every rule of the grant in $ns: $(jq -c '.status.evaluationError' <<<"$review")"
  bad=$(jq -c '
    def self_review:
      .verbs == ["create"]
      and (.apiGroups - ["authorization.k8s.io", "authentication.k8s.io"]) == []
      and (.resources - ["selfsubjectaccessreviews", "selfsubjectrulesreviews", "selfsubjectreviews"]) == [];
    def read_only:
      (.verbs - ["get", "list"]) == []
      and all(.apiGroups[]; . != "*")
      and all(.resources[]; . != "*" and (contains("/") | not));
    [.status.resourceRules[] | select((self_review or read_only) | not)]
    + [.status.nonResourceRules[] | select((.verbs - ["get"]) != [])]' <<<"$review")
  [ "$bad" = "[]" ] || fail "in $ns the grant allows more than get and list: $bad"
  verbs=$(jq -r '[.status.resourceRules[] | select(.verbs != ["create"]) | .verbs[]] | unique | join(",")' <<<"$review")
  [ "$verbs" = get,list ] || fail "in $ns the grant's verbs are '$verbs', not get,list"
done
say "SelfSubjectRulesReview in each namespace ($(wc -w <<<"$namespaces" | xargs)): get and list only; no write verb, subresource, exec or escalate"

# 3. The grant reads across the namespaces what a sweep needs.
for what in "list secrets" "list configmaps" "list ingresses.networking.k8s.io" \
            "list certificates.cert-manager.io" "list clusterissuers.cert-manager.io" "get nodes" \
            "list peerauthentications.security.istio.io" "get peerauthentications.security.istio.io"; do
  [ "$(grant_kubectl "$client" auth can-i $what --all-namespaces)" = yes ] \
    || fail "the grant cannot $what across the namespaces"
done
# And the API serves it the mesh's PeerAuthentications (none, at baseline).
grant_kubectl "$client" get peerauthentications.security.istio.io --all-namespaces -o name >/dev/null \
  || fail "the grant cannot list the mesh's PeerAuthentications"
say "it can list secrets, configmaps, ingresses, certificates, issuers and the mesh's PeerAuthentications in every namespace"

# 4. And the API refuses it each write, exec and escalation, asked one by one.
#    Each is "VERB RESOURCE [SUBRESOURCE]" (kubectl reads pods/exec as the pod
#    named exec, so a subresource is asked for with --subresource).
while read -r verb resource sub; do
  args=("$verb" "$resource")
  [ -z "$sub" ] || args+=(--subresource="$sub")
  answer=$(grant_kubectl "$client" auth can-i "${args[@]}" --all-namespaces 2>/dev/null || true)
  [ "$answer" = no ] || fail "the grant may $verb $resource${sub:+/$sub} (can-i: '$answer')"
done <<'EOF'
create pods
delete secrets
patch deployments.apps
update configmaps
create pods exec
get pods exec
get pods attach
get pods portforward
get pods log
get nodes proxy
get services proxy
create serviceaccounts token
escalate clusterroles.rbac.authorization.k8s.io
bind clusterroles.rbac.authorization.k8s.io
impersonate serviceaccounts
create certificaterequests.cert-manager.io
create peerauthentications.security.istio.io
patch peerauthentications.security.istio.io
delete peerauthentications.security.istio.io
EOF
say "it may not create, delete, patch or update, exec, attach, port-forward, proxy, mint tokens, escalate, bind or impersonate, nor change the mesh's PeerAuthentications"

# 5. Tried for real: exec into a running pod, and a write, are refused.
rc=0
out=$(grant_kubectl "$client" -n booking exec deployment/booking-api -- true 2>&1) || rc=$?
[ "$rc" -ne 0 ] && grep -qi forbidden <<<"$out" || fail "exec into booking-api was not refused (exit $rc): $out"
say "exec into booking-api is refused: $(grep -m1 -io 'forbidden.*' <<<"$out" | cut -c1-100)"
probe=grant-probe-$RANDOM$RANDOM
rc=0
out=$(grant_kubectl "$client" -n booking create configmap "$probe" --from-literal=probe=1 2>&1) || rc=$?
[ "$rc" -ne 0 ] && grep -qi forbidden <<<"$out" || fail "creating a ConfigMap was not refused (exit $rc): $out"
say "creating a ConfigMap is refused: $(grep -m1 -io 'forbidden.*' <<<"$out" | cut -c1-100)"

# 6. Reading Secrets is part of the grant (T06), so no Secret may hold a token
#    for any other service account: none does, so reading them reaches no
#    further than this account's own rights.
tokens=$(grant_kubectl "$client" get secrets --all-namespaces \
           --field-selector type=kubernetes.io/service-account-token \
           -o jsonpath='{range .items[*]}{.metadata.namespace}/{.metadata.name}{"\n"}{end}')
[ "$tokens" = larkspur/larkspur-sweep-token ] \
  || fail "Secrets holding service-account tokens: '$(xargs <<<"$tokens")', not only the grant's own"
say "the only service-account token in a Secret is the grant's own: $tokens"
