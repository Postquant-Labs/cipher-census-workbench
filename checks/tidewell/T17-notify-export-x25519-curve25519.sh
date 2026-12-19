# T17: notify-svc seals its delivery-log exports to the operations team's
# X25519 public key, through golang.org/x/crypto's curve25519 package, not
# the standard library's crypto/ecdh: curve25519.X25519 makes the one-time
# public key and agrees the secret, HKDF-SHA256 derives a key from it, and
# ChaCha20-Poly1305 seals the export. X25519 is quantum-vulnerable. The same
# at every stage: the migration never reached it.
#
# Proved on the codebase as the sweeper sees it (cloned from the forge with
# Tidewell's repository token, at the head the client's stage says): the
# calls, at the same lines at every stage, in the only file that imports
# curve25519, which imports no crypto/ecdh; x/crypto pinned in go.mod and
# go.sum; the recipient the committed throwaway key's public half. Then on
# what runs: through the grant, notify-svc runs the image built from that
# head; as the workbench's self-check account (which may exec into notify's
# Pods; the grant may not), the running service's own binary exports its
# delivery log for a ticket this check makes up (`notify-svc
# export-deliveries TICKET`, in its container), and openssl opens the export
# with the committed private key: `pkeyutl -derive` for the X25519 secret,
# `kdf HKDF`, `mac POLY1305` for the tag (RFC 8439's construction) and `enc
# -chacha20` for the text, which names that ticket, that Pod, and now. A
# fresh X25519 key does not open it.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

# The operations team's throwaway export key, mounted read-only
# (compose.yaml), and the SHA-256 fingerprint of its public key (DER), also in
# clients/tidewell/throwaway-keys/README.md.
keys=/workbench/client-keys/tidewell/ops
fingerprint=44:b7:0a:d8:ff:5e:0a:13:fe:77:7d:6f:1e:17:ab:b1:41:37:8f:b3:08:2d:3d:6a:fe:b0:59:a1:b1:6c:b2:fe
scheme='X25519+HKDF-SHA256+ChaCha20-Poly1305'

client=tidewell
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage "$client")
say "tidewell is at $stage"
clone_staged_codebase "$client" notify-svc "$work/notify-svc"
cd "$work/notify-svc"

# 1. The codebase.
say "notify-svc's go.mod requires golang.org/x/crypto at a pinned version, and go.sum pins it:"
line_at . go.mod 9 '^[[:space:]]+golang\.org/x/crypto v0\.62\.0$'
grep -q '^golang\.org/x/crypto v0\.62\.0 h1:' go.sum || fail "go.sum does not pin x/crypto v0.62.0"

file=internal/export/seal.go
say "notify-svc seals each export in export.Seal, with x/crypto's curve25519:"
line_at . "$file" 17 '^[[:space:]]+"golang\.org/x/crypto/curve25519"$'
line_at . "$file" 26 "^const OpsRecipient = \"[A-Za-z0-9+/]{43}=\"\$"
line_at . "$file" 41 '^func Seal\(recipient, plaintext \[\]byte\) \(\*Sealed, error\) \{$'
line_at . "$file" 46 'curve25519\.X25519\(scalar, curve25519\.Basepoint\)'
line_at . "$file" 50 'curve25519\.X25519\(scalar, recipient\)'
line_at . "$file" 55 'hkdf\.Key\(sha256\.New, secret, salt, Scheme,'
line_at . "$file" 59 'chacha20poly1305\.New\(key\)'
grep -qxF "const Scheme = \"$scheme\"" "$file" || fail "$file's Scheme is not $scheme"
importers=$({ grep -rlE '"golang\.org/x/crypto/curve25519"' --include='*.go' . || true; } | xargs)
[ "$importers" = "./$file" ] || fail "curve25519 is imported by '$importers', expected ./$file"
! grep -qE '"crypto/ecdh"|ecdh\.' "$file" || fail "$file uses crypto/ecdh"
say "  the only file that imports curve25519; it never names crypto/ecdh"

# The key it seals to is the committed throwaway key's public half.
text=$(openssl pkey -in "$keys/delivery-export.key" -noout -text 2>&1) \
  || fail "delivery-export.key is not a private key: $text"
grep -q '^X25519 Private-Key' <<<"$text" || fail "delivery-export.key is not an X25519 key"
got=$(openssl pkey -in "$keys/delivery-export.key" -pubout -outform DER | openssl dgst -sha256 -c | sed 's/^.*= *//') \
  || fail "could not fingerprint delivery-export.key"
[ "$got" = "$fingerprint" ] || fail "delivery-export.key's public key is $got, not the committed throwaway key's"
committed=$(openssl pkey -in "$keys/delivery-export.key" -pubout -outform DER | tail -c 32 | base64 -w0) \
  || fail "could not read delivery-export.key's public key"
recipient=$(sed -n 's/^const OpsRecipient = "\(.*\)"$/\1/p' "$file")
[ "$recipient" = "$committed" ] \
  || fail "OpsRecipient is $recipient, not the committed delivery-export.key's public key $committed"
say "  OpsRecipient is the public half of the committed delivery-export.key (public key SHA-256 $got)"

say "the running workload, through the grant:"
prove_staged_workload "$client" notify notify-svc "$(git rev-parse HEAD)"

# 2. An export from the running service, as the self-check account.
pod=$(grant_kubectl "$client" -n notify get pods -l app=notify-svc -o json \
        | jq -r '[.items[] | select(.metadata.deletionTimestamp == null)
                  | select([.status.conditions[]? | select(.type == "Ready") | .status] == ["True"])
                  | .metadata.name] | if length == 1 then .[0] else empty end') \
  || fail "the grant cannot list notify's Pods"
[ -n "$pod" ] || fail "notify/notify-svc has not exactly one ready Pod"
ticket=T17-$(openssl rand -hex 8)
self_check_kubectl "$client" -n notify exec "$pod" -c notify-svc -- /notify-svc export-deliveries "$ticket" \
  >"$work/sealed.json" 2>"$work/exec.err" \
  || fail "notify/$pod could not export its delivery log as the self-check account: $(cat "$work/exec.err")"
now=$(date +%s)
jq -e --arg s "$scheme" --arg r "$committed" '.scheme == $s and .recipient == $r' "$work/sealed.json" >/dev/null \
  || fail "notify/$pod's export is not sealed with $scheme to the committed key: $(head -c 400 "$work/sealed.json")"
say "notify/$pod exported its delivery log for ticket $ticket, sealed ($scheme) to the operations team's key"

# 3. openssl opens it with the committed private key.
hex() { od -An -tx1 -v | tr -d ' \n'; }
unhex() { local h; h=$(cat); printf '%b' "$(sed 's/../\\x&/g' <<<"$h")"; }
field() { jq -r --arg f "$1" '.[$f]' "$work/sealed.json" | base64 -d; }
# le64 N: N as eight little-endian bytes.
le64() { printf '%016x' "$1" | sed 's/../& /g' | awk '{ for (i = NF; i > 0; i--) printf "%s", $i }' | unhex; }
# pad N: zeros to the next multiple of 16 after N bytes.
pad() { local r=$(($1 % 16)); [ "$r" -eq 0 ] || head -c $((16 - r)) /dev/zero; }
ephemeral=$(field ephemeral | hex) || fail "the export's one-time key is not base64"
recipient_hex=$(field recipient | hex) || fail "the export's recipient is not base64"
nonce=$(field nonce | hex) || fail "the export's nonce is not base64"
[ ${#ephemeral} = 64 ] && [ ${#recipient_hex} = 64 ] && [ ${#nonce} = 24 ] \
  || fail "the export's one-time key, recipient or nonce is the wrong size"
field ciphertext >"$work/sealed" || fail "the export's ciphertext is not base64"
n=$(($(wc -c <"$work/sealed") - 16))
[ "$n" -gt 0 ] || fail "the export's ciphertext is shorter than its tag"
head -c "$n" "$work/sealed" >"$work/ct"
tag=$(tail -c 16 "$work/sealed" | hex)
# The one-time public key, as the SubjectPublicKeyInfo openssl reads.
printf '302a300506032b656e032100%s' "$ephemeral" | unhex >"$work/ephemeral.der"
openssl pkey -pubin -inform DER -in "$work/ephemeral.der" -out "$work/ephemeral.pem" \
  || fail "the export's one-time key is not an X25519 public key"

# open_with KEY OUT: opens the export with the X25519 private KEY into OUT; fails
# (non-zero) if the tag does not verify.
open_with() {
  local secret key polykey
  secret=$(openssl pkeyutl -derive -inkey "$1" -peerkey "$work/ephemeral.pem" | hex) || return 1
  key=$(openssl kdf -keylen 32 -kdfopt digest:SHA256 -kdfopt hexkey:"$secret" \
          -kdfopt hexsalt:"$ephemeral$recipient_hex" -kdfopt info:"$scheme" -binary HKDF | hex) || return 1
  # ChaCha20's block 0 is the Poly1305 key; the text starts at block 1.
  # openssl's 16-byte IV is the block counter (little-endian) and the nonce.
  polykey=$(head -c 32 /dev/zero | openssl enc -chacha20 -K "$key" -iv "00000000$nonce" | hex) || return 1
  { printf %s "$scheme"; pad ${#scheme}; cat "$work/ct"; pad "$n"; le64 ${#scheme}; le64 "$n"; } >"$work/mac-data"
  [ "$(openssl mac -macopt hexkey:"$polykey" -in "$work/mac-data" POLY1305 | tr 'A-F' 'a-f')" = "$tag" ] || return 1
  openssl enc -d -chacha20 -K "$key" -iv "01000000$nonce" -in "$work/ct" -out "$2"
}
open_with "$keys/delivery-export.key" "$work/export.json" \
  || fail "the export does not open with the committed delivery-export.key: its Poly1305 tag does not verify"
jq -e --arg t "$ticket" --arg p "$pod" --argjson now "$now" '
    .service == "notify-svc" and .ticket == $t and .host == $p
    and (.exported_at | sub("\\.[0-9]+"; "") | fromdateiso8601 | . > $now - 300 and . <= $now + 60)
    and (.entries | type == "array")' "$work/export.json" >/dev/null \
  || fail "the opened export is not notify/$pod's, for $ticket, now: $(head -c 400 "$work/export.json")"
say "  openssl opens it with the committed delivery-export.key (pkeyutl -derive, kdf HKDF, mac POLY1305, enc -chacha20): $(jq -c '{service, host, ticket, exported_at, entries: (.entries | length)}' "$work/export.json")"

openssl genpkey -algorithm X25519 -out "$work/other.key" 2>/dev/null || fail "could not make an X25519 key"
! open_with "$work/other.key" "$work/other.json" 2>/dev/null || fail "the export also opens with a fresh X25519 key"
say "  a fresh X25519 key does not open it"
