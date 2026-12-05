# T03: ingress-nginx's TLS groups are classical only (X25519, P-256) at
# baseline: its ConfigMap's ssl-ecdh-curve, read through the grant. T04 is
# what the endpoint then negotiates. From mid-migration on X25519MLKEM768 is
# added first; those stages are not built yet.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

client=tidewell
stage=$(client_stage tidewell)
say "tidewell is at $stage"

curve=$(grant_kubectl "$client" -n ingress-nginx get configmap ingress-nginx-controller \
          -o jsonpath='{.data.ssl-ecdh-curve}') \
  || fail "the grant cannot read the ConfigMap ingress-nginx/ingress-nginx-controller"
# The controller reads that ConfigMap: it is the one its --configmap names.
args=$(grant_kubectl "$client" -n ingress-nginx get deployment ingress-nginx-controller \
         -o jsonpath='{.spec.template.spec.containers[0].args}')
grep -q -- '--configmap=$(POD_NAMESPACE)/ingress-nginx-controller' <<<"$args" \
  || fail "ingress-nginx's controller does not read ingress-nginx-controller: $args"

case $stage in
  baseline)
    [ "$curve" = X25519:prime256v1 ] \
      || fail "ingress-nginx's ssl-ecdh-curve is '$curve', not X25519:prime256v1"
    say "ingress-nginx/ingress-nginx-controller ssl-ecdh-curve: $curve (classical only)"
    ;;
  mid-migration | migrated)
    fail "tidewell's $stage is not built yet, so T03 has nothing to check at it"
    ;;
  *) fail "unknown stage for tidewell: $stage" ;;
esac
