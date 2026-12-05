# H03: the Tomcat connector on hv-app01 (dispatch.harrowvale.test:8443) accepts
# TLS 1.0 and 1.1 at baseline. From mid-migration on it refuses them and still
# serves TLS 1.2 and 1.3.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=dispatch.harrowvale.test
port=8443
stage=$(client_stage harrow-vale)
say "harrow-vale is at $stage"

case $stage in
  baseline) accepted=(-tls1:TLSv1 -tls1_1:TLSv1.1 -tls1_2:TLSv1.2 -tls1_3:TLSv1.3) refused=() ;;
  mid-migration | migrated) accepted=(-tls1_2:TLSv1.2 -tls1_3:TLSv1.3) refused=(-tls1:TLSv1 -tls1_1:TLSv1.1) ;;
  *) fail "unknown stage for harrow-vale: $stage" ;;
esac

# Each entry is <openssl s_client flag>:<protocol name it reports>.
for entry in "${accepted[@]}"; do
  got=$(tls_protocol "$host" "$port" "${entry%%:*}")
  [ "$got" = "${entry#*:}" ] \
    || fail "$host:$port did not accept ${entry#*:} (negotiated: '${got:-nothing}')"
  say "$host:$port accepts ${entry#*:}"
done
for entry in "${refused[@]+"${refused[@]}"}"; do
  got=$(tls_protocol "$host" "$port" "${entry%%:*}")
  [ -z "$got" ] || fail "$host:$port accepted ${entry#*:} at $stage (negotiated: $got)"
  say "$host:$port refuses ${entry#*:}"
done
