# H05: Postfix on hv-mail01 uses 1024-bit finite-field DH parameters
# (/etc/postfix/dh1024.pem) at baseline and mid-migration: a client that asks
# for a DHE cipher suite over STARTTLS gets a 1024-bit group. At migrated the
# file is removed, so Postfix falls back to its own built-in group: DHE still
# works, but the group is at least 2048 bits, and DH-1024 is never offered.
#
# Only TLS 1.2 is asked for, with only DHE suites: TLS 1.3 negotiates its
# groups by name (ffdhe2048 and up, or ECDHE) and never uses a parameter file,
# so the file shows only there.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

host=mail.harrowvale.test
port=25
stage=$(client_stage harrow-vale)
say "harrow-vale is at $stage"

# The client allows any group size (@SECLEVEL=0), so the server's choice shows.
out=$({ openssl s_client -connect "$host:$port" -servername "$host" \
          -starttls smtp -tls1_2 -cipher 'DHE:@SECLEVEL=0' </dev/null 2>&1 || true; })
cipher=$(sed -n 's/^ *Cipher *: *//p' <<<"$out" | head -n1)
# OpenSSL 3.5 calls the server's ephemeral key "Peer Temp Key"; older
# versions call it "Server Temp Key".
temp_key=$(sed -n 's/^\(Peer\|Server\) Temp Key: *//p' <<<"$out" | head -n1)
[ -n "$cipher" ] && [ "$cipher" != 0000 ] \
  || fail "no DHE cipher suite was negotiated over STARTTLS with $host:$port: $(grep -iE 'error|alert' <<<"$out" | head -n3)"
say "STARTTLS on $host:$port with TLS 1.2 and only DHE suites: $cipher"
say "the server's ephemeral key: ${temp_key:-none}"

grep -q '^DH, ' <<<"$temp_key" || fail "the key exchange was not finite-field DH: '${temp_key:-none}'"
bits=$(sed -n 's/^DH, \([0-9]*\) bits$/\1/p' <<<"$temp_key")
[ -n "$bits" ] || fail "could not read the DH group size from '$temp_key'"

case $stage in
  baseline | mid-migration)
    [ "$bits" -eq 1024 ] || fail "$host offers a $bits-bit DH group at $stage, not 1024"
    say "$host offers 1024-bit DH parameters"
    ;;
  migrated)
    [ "$bits" -ge 2048 ] || fail "$host still offers a $bits-bit DH group at $stage"
    say "$host no longer offers DH-1024; its DH group is $bits bits"
    ;;
  *) fail "unknown stage for harrow-vale: $stage" ;;
esac
