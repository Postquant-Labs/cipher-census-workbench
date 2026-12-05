# Q02: nginx on qf-web01 accepts TLS 1.0 and 1.1.
# See clients/quillfeather/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=shop.quillfeather.test
port=443

# Each entry is <openssl s_client flag>:<protocol name it reports>.
for entry in -tls1:TLSv1 -tls1_1:TLSv1.1; do
  flag=${entry%%:*}
  want=${entry#*:}
  got=$(tls_protocol "$host" "$port" "$flag")
  [ "$got" = "$want" ] \
    || fail "$host:$port did not accept $want (negotiated: '${got:-nothing}')"
  say "$host:$port accepts $want"
done
