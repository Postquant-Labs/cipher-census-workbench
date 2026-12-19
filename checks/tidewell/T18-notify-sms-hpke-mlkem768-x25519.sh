# T18, a negative control: notify-svc seals each SMS job for Tidewell's SMS
# sender worker with HPKE (RFC 9180, base mode), through the standard
# library's crypto/hpke and its ready-made hybrid KEM, MLKEM768X25519()
# (ML-KEM-768 + X25519, "X-Wing", KEM 0x647a in draft-ietf-hpke-pq), then
# HKDF-SHA256 and ChaCha20-Poly1305. It is already post-quantum. The same at
# every stage.
#
# Proved on the codebase as the sweeper sees it (cloned from the forge with
# Tidewell's repository token, at the head the client's stage says): the
# calls, at the same lines at every stage, in the only file outside its tests
# that imports crypto/hpke; no HPKE module in go.mod (it is the standard
# library's, Go 1.26); the recipient the committed throwaway key's public
# half. Then on what runs: through the grant, notify-svc runs the image built
# from that head; as the workbench's self-check account (which may exec into
# notify's Pods; the grant may not), the running service's own binary seals a
# job with a text this check makes up (`notify-svc sms-job TO TEXT`, in its
# container), and openssl opens it with the committed private key.
#
# openssl has no HPKE command, so this check does HPKE's open itself, from
# openssl's primitives, never with Go or notify-svc's code:
# - the private key is X-Wing's 32-byte seed; `dgst -shake256` expands it to
#   ML-KEM-768's seed (d || z) and X25519's private key, and `genpkey
#   -pkeyopt hexseed:` and `pkey` make the two keys; their public halves are
#   the committed public key, so the expansion is the one Go's crypto/hpke
#   makes;
# - the encapsulated key must be 1120 bytes: ML-KEM-768's ciphertext (1088,
#   FIPS 203), which `pkeyutl -decap` takes, then X25519's one-time public
#   key (32), which `pkeyutl -derive` takes; nothing else is so long;
# - the KEM's shared secret is X-Wing's combiner, `dgst -sha3-256` of the
#   ML-KEM secret, the X25519 secret, the one-time public key, the
#   recipient's X25519 public key and the label \.//^\ ;
# - RFC 9180's key schedule, LabeledExtract and LabeledExpand with suite
#   HPKE || 0x647a || 0x0001 || 0x0003, is `kdf HKDF` (EXTRACT_ONLY,
#   EXPAND_ONLY);
# - ChaCha20-Poly1305 (RFC 8439) is `mac POLY1305` for the tag and `enc
#   -chacha20` for the text, as T17's check does.
# The text it opens names that text, that Pod, and now. A fresh key does not
# open it.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

# The SMS sender worker's throwaway key, mounted read-only (compose.yaml), and
# the SHA-256 fingerprint of its raw public key, also in
# clients/tidewell/throwaway-keys/README.md.
keys=/workbench/client-keys/tidewell/sms-sender
fingerprint=66:ad:ba:cb:a4:ca:e5:ab:7d:a1:e7:e8:cb:aa:e5:2d:8c:37:bd:c9:b9:6c:2c:fd:3d:80:58:31:1f:46:53:1c
suite='HPKE MLKEM768-X25519 HKDF-SHA256 ChaCha20Poly1305'
info='tidewell sms job v1'

client=tidewell
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage "$client")
say "tidewell is at $stage"
clone_staged_codebase "$client" notify-svc "$work/notify-svc"
cd "$work/notify-svc"

hex() { od -An -tx1 -v | tr -d ' \n'; }
unhex() { local h; h=$(cat); printf '%b' "$(sed 's/../\\x&/g' <<<"$h")"; }

# 1. The codebase.
say "notify-svc is Go 1.26, whose standard library has crypto/hpke, and requires no HPKE module:"
line_at . go.mod 3 '^go 1\.26\.0$'
! grep -qiE 'hpke' go.mod go.sum || fail "go.mod or go.sum names an HPKE module"

file=internal/sms/seal.go
say "notify-svc seals each SMS job in sms.Seal, with crypto/hpke's MLKEM768X25519:"
line_at . "$file" 9 '^[[:space:]]+"crypto/hpke"$'
# (Pinned without line_at, which would print all 1,624 characters.)
sed -n 25p "$file" | grep -qE '^const SenderWorker = "[A-Za-z0-9+/]{1622}=="$' \
  || fail "$file:25 is not SenderWorker, a 1216-byte public key in base64"
say "  $file:25: const SenderWorker = \"...\" (1216 bytes, base64)"
line_at . "$file" 38 '^func Seal\(recipient, plaintext \[\]byte\) \(\*Sealed, error\) \{$'
line_at . "$file" 39 'hpke\.MLKEM768X25519\(\)\.NewPublicKey\(recipient\)'
line_at . "$file" 43 'hpke\.NewSender\(pk, hpke\.HKDFSHA256\(\), hpke\.ChaCha20Poly1305\(\), \[\]byte\(Info\)\)'
grep -qxF "const Suite = \"$suite\"" "$file" || fail "$file's Suite is not $suite"
grep -qxF "const Info = \"$info\"" "$file" || fail "$file's Info is not $info"
importers=$({ grep -rlE '"crypto/hpke"' --include='*.go' --exclude='*_test.go' . || true; } | xargs)
[ "$importers" = "./$file" ] || fail "crypto/hpke is imported by '$importers', expected ./$file"
grep -qF 'sms.SealJob(' main.go || fail "main.go does not seal SMS jobs with sms.SealJob"
say "  the only file outside its tests that imports crypto/hpke; main.go seals with it (notify-svc sms-job)"

# The key it seals to is the committed throwaway key's public half: the seed
# expanded as X-Wing does, into an ML-KEM-768 and an X25519 key.
seed=$(base64 -d <"$keys/sms-jobs.key" | hex) || fail "sms-jobs.key is not base64"
[ ${#seed} = 64 ] || fail "sms-jobs.key is not a 32-byte seed"
x=$(unhex <<<"$seed" | openssl dgst -shake256 -xoflen 96 -binary | hex) || fail "openssl cannot SHAKE256"
openssl genpkey -algorithm ML-KEM-768 -pkeyopt hexseed:"${x:0:128}" -out "$work/mlkem.pem" 2>"$work/err" \
  || fail "openssl cannot make an ML-KEM-768 key from a seed: $(cat "$work/err")"
printf '302e020100300506032b656e04220420%s' "${x:128:64}" | unhex \
  | openssl pkey -inform DER -out "$work/x25519.pem" 2>"$work/err" \
  || fail "openssl cannot read the X25519 key: $(cat "$work/err")"
{ openssl pkey -in "$work/mlkem.pem" -pubout -outform DER | tail -c 1184
  openssl pkey -in "$work/x25519.pem" -pubout -outform DER | tail -c 32; } >"$work/public" \
  || fail "could not read the keys' public halves"
[ "$(wc -c <"$work/public")" = 1216 ] || fail "the public key is not ML-KEM-768's (1184 bytes) and X25519's (32)"
cmp -s "$work/public" <(base64 -d <"$keys/sms-jobs.pub") \
  || fail "sms-jobs.pub is not the public half of sms-jobs.key"
got=$(openssl dgst -sha256 -c <"$work/public" | sed 's/^.*= *//')
[ "$got" = "$fingerprint" ] || fail "sms-jobs.key's public key is $got, not the committed throwaway key's"
committed=$(base64 -w0 <"$work/public")
recipient=$(sed -n 's/^const SenderWorker = "\(.*\)"$/\1/p' "$file")
[ "$recipient" = "$committed" ] || fail "SenderWorker is not the committed sms-jobs.key's public key"
say "  SenderWorker is the public half of the committed sms-jobs.key (SHA-256 $got)"

say "the running workload, through the grant:"
prove_staged_workload "$client" notify notify-svc "$(git rev-parse HEAD)"

# 2. A job from the running service, as the self-check account.
pod=$(grant_kubectl "$client" -n notify get pods -l app=notify-svc -o json \
        | jq -r '[.items[] | select(.metadata.deletionTimestamp == null)
                  | select([.status.conditions[]? | select(.type == "Ready") | .status] == ["True"])
                  | .metadata.name] | if length == 1 then .[0] else empty end') \
  || fail "the grant cannot list notify's Pods"
[ -n "$pod" ] || fail "notify/notify-svc has not exactly one ready Pod"
to=+15555550118
text="T18 $(openssl rand -hex 8): your booking is tomorrow at 10:00"
self_check_kubectl "$client" -n notify exec "$pod" -c notify-svc -- /notify-svc sms-job "$to" "$text" \
  >"$work/sealed.json" 2>"$work/exec.err" \
  || fail "notify/$pod could not seal an SMS job as the self-check account: $(cat "$work/exec.err")"
now=$(date +%s)
jq -e --arg s "$suite" --arg r "$committed" '.suite == $s and .recipient == $r' "$work/sealed.json" >/dev/null \
  || fail "notify/$pod's job is not sealed with $suite to the committed key: $(head -c 400 "$work/sealed.json")"
say "notify/$pod sealed an SMS job ($suite) to the sender worker's key"

# 3. Its encapsulated key is an MLKEM768-X25519 one, and openssl opens it.
field() { jq -r --arg f "$1" '.[$f]' "$work/sealed.json" | base64 -d; }
# le64 N: N as eight little-endian bytes.
le64() { printf '%016x' "$1" | sed 's/../& /g' | awk '{ for (i = NF; i > 0; i--) printf "%s", $i }' | unhex; }
# pad N: zeros to the next multiple of 16 after N bytes.
pad() { local r=$(($1 % 16)); [ "$r" -eq 0 ] || head -c $((16 - r)) /dev/zero; }
field enc >"$work/enc" || fail "the job's encapsulated key is not base64"
size=$(wc -c <"$work/enc")
[ "$size" = 1120 ] \
  || fail "the job's encapsulated key is $size bytes, not ML-KEM-768's ciphertext (1088) and X25519's (32): 1120"
say "  its encapsulated key is 1120 bytes: ML-KEM-768's ciphertext (1088), then X25519's one-time public key (32)"
head -c 1088 "$work/enc" >"$work/enc-mlkem"
ephemeral=$(tail -c 32 "$work/enc" | hex)
field ciphertext >"$work/sealed" || fail "the job's ciphertext is not base64"
n=$(($(wc -c <"$work/sealed") - 16))
[ "$n" -gt 0 ] || fail "the job's ciphertext is shorter than its tag"
head -c "$n" "$work/sealed" >"$work/ct"
tag=$(tail -c 16 "$work/sealed" | hex)
printf '302a300506032b656e032100%s' "$ephemeral" | unhex >"$work/ephemeral.der"
openssl pkey -pubin -inform DER -in "$work/ephemeral.der" -out "$work/ephemeral.pem" \
  || fail "the job's one-time key is not an X25519 public key"

# RFC 9180's suite_id for KEM 0x647a, KDF 0x0001 (HKDF-SHA256), AEAD 0x0003
# (ChaCha20Poly1305), and its LabeledExtract and LabeledExpand. An empty salt
# is HashLen zeros (RFC 5869).
sid=$(printf HPKE | hex)647a00010003
v1=$(printf HPKE-v1 | hex)
extract() { # SALT LABEL IKM, all hex
  openssl kdf -keylen 32 -kdfopt digest:SHA256 -kdfopt mode:EXTRACT_ONLY \
    -kdfopt hexsalt:"${1:-$(printf '%064d' 0)}" -kdfopt hexkey:"$v1$sid$(printf %s "$2" | hex)$3" \
    -binary HKDF | hex
}
expand() { # PRK LABEL INFO LENGTH, all but LENGTH hex
  openssl kdf -keylen "$4" -kdfopt digest:SHA256 -kdfopt mode:EXPAND_ONLY -kdfopt hexkey:"$1" \
    -kdfopt hexinfo:"$(printf '%04x' "$4")$v1$sid$(printf %s "$2" | hex)$3" -binary HKDF | hex
}

# open_with MLKEM X25519 OUT: opens the job with the ML-KEM-768 and X25519
# private keys into OUT; fails (non-zero) if the tag does not verify.
open_with() {
  local ss_mlkem ss_x25519 recipient_x25519 ss ctx secret key nonce polykey
  ss_mlkem=$(openssl pkeyutl -decap -inkey "$1" -in "$work/enc-mlkem" | hex) || return 1
  ss_x25519=$(openssl pkeyutl -derive -inkey "$2" -peerkey "$work/ephemeral.pem" | hex) || return 1
  recipient_x25519=$(openssl pkey -in "$2" -pubout -outform DER | tail -c 32 | hex) || return 1
  # X-Wing's combiner; the label is \.//^\ .
  ss=$(printf '%s%s%s%s5c2e2f2f5e5c' "$ss_mlkem" "$ss_x25519" "$ephemeral" "$recipient_x25519" \
         | unhex | openssl dgst -sha3-256 -binary | hex) || return 1
  # Base mode: no PSK.
  ctx=00$(extract "" psk_id_hash "")$(extract "" info_hash "$(printf %s "$info" | hex)") || return 1
  secret=$(extract "$ss" secret "") || return 1
  key=$(expand "$secret" key "$ctx" 32) || return 1
  # The first message's nonce is the base nonce (sequence number 0).
  nonce=$(expand "$secret" base_nonce "$ctx" 12) || return 1
  # ChaCha20's block 0 is the Poly1305 key; the text starts at block 1.
  # openssl's 16-byte IV is the block counter (little-endian) and the nonce.
  # No additional data.
  polykey=$(head -c 32 /dev/zero | openssl enc -chacha20 -K "$key" -iv "00000000$nonce" | hex) || return 1
  { cat "$work/ct"; pad "$n"; le64 0; le64 "$n"; } >"$work/mac-data"
  [ "$(openssl mac -macopt hexkey:"$polykey" -in "$work/mac-data" POLY1305 | tr 'A-F' 'a-f')" = "$tag" ] || return 1
  openssl enc -d -chacha20 -K "$key" -iv "01000000$nonce" -in "$work/ct" -out "$3"
}
open_with "$work/mlkem.pem" "$work/x25519.pem" "$work/job.json" \
  || fail "the job does not open with the committed sms-jobs.key: its Poly1305 tag does not verify"
jq -e --arg to "$to" --arg t "$text" --arg p "$pod" --argjson now "$now" '
    .to == $to and .text == $t and .from == $p
    and (.queued_at | sub("\\.[0-9]+"; "") | fromdateiso8601 | . > $now - 300 and . <= $now + 60)' \
    "$work/job.json" >/dev/null \
  || fail "the opened job is not notify/$pod's, with this check's text, now: $(head -c 400 "$work/job.json")"
say "  openssl opens it with the committed sms-jobs.key (pkeyutl -decap and -derive, dgst -sha3-256, kdf HKDF, mac POLY1305, enc -chacha20): $(jq -c . "$work/job.json")"

openssl genpkey -algorithm ML-KEM-768 -out "$work/other-mlkem.pem" 2>/dev/null || fail "could not make an ML-KEM-768 key"
openssl genpkey -algorithm X25519 -out "$work/other-x25519.pem" 2>/dev/null || fail "could not make an X25519 key"
! open_with "$work/other-mlkem.pem" "$work/other-x25519.pem" "$work/other.json" 2>/dev/null \
  || fail "the job also opens with a fresh key"
say "  a fresh key does not open it"
