# T15, a negative control: booking-api hashes each booking's calendar invite
# with MD5 for its ETag, at every stage, unchanged. Calendar apps poll an
# invite's URL; the ETag only lets one that has the invite already get 304 Not
# Modified. Nothing depends on MD5's collision resistance, so no finding
# should be reported above info.
#
# Proved on what runs, with curl and openssl: signed in with a session token
# this check signs with booking-api's own key (RS256, the RSA key in the
# booking-jwt Secret, read through the grant: the committed
# throwaway-keys/cluster/booking-jwt.key), it makes a booking at
# https://app.tidewell.test (verified with Tidewell's CA from the app-tls
# Secret), and GET /bookings/:id/invite.ics answers with an ETag that is the
# MD5 of the body it served, then 304 when sent that ETag in If-None-Match.
# And on the codebase as the sweeper sees it (cloned from the forge with
# Tidewell's repository token, at the head the client's stage says): the MD5
# is in src/etag.js alone, and only the invite route uses it. The
# booking-api Deployment runs an image built from that head, ready.
# See clients/tidewell/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
stage=$(client_stage tidewell)
say "tidewell is at $stage"
clone_staged_codebase tidewell booking-api "$work/booking-api"
head=$(git -C "$work/booking-api" rev-parse HEAD)

say "booking-api's only MD5 is the invite's ETag:"
md5s=$(cd "$work/booking-api" && { grep -rlE "createHash\([[:space:]]*['\"]md5['\"]" src || true; } | xargs)
[ "$md5s" = src/etag.js ] || fail "MD5 is hashed in '$md5s', expected only src/etag.js"
users=$(cd "$work/booking-api" && { grep -rlE "require\([[:space:]]*['\"]\./etag['\"]" src || true; } | xargs)
[ "$users" = src/server.js ] || fail "src/etag.js is required by '$users', expected only src/server.js"
uses=$(grep -cE '(^|[^.[:alnum:]_])etag\(' "$work/booking-api/src/server.js" || true)
[ "$uses" = 1 ] || fail "src/server.js calls etag() $uses times, expected once (the invite route)"
say "  createHash('md5') only in src/etag.js, called once, from src/server.js"

prove_staged_workload tidewell booking booking-api "$head"

# Tidewell's CA, to verify app.tidewell.test with; and booking-api's signing
# key, to sign a session with.
ca=$work/tidewell-ca.crt key=$work/booking-jwt.key
grant_kubectl tidewell -n booking get secret app-tls -o jsonpath='{.data.ca\.crt}' | base64 -d >"$ca" \
  || fail "the grant cannot read booking/app-tls's CA"
grant_kubectl tidewell -n booking get secret booking-jwt -o jsonpath='{.data.private\.pem}' | base64 -d >"$key" \
  || fail "the grant cannot read booking/booking-jwt's key"
openssl pkey -in "$key" -noout 2>/dev/null || fail "booking/booking-jwt holds no private key"

# A session token as booking-api issues one (src/auth/tokens.js): RS256, its
# issuer, a subject, five minutes' life.
b64url() { base64 -w0 | tr '+/' '-_' | tr -d '='; }
now=$(date +%s)
header=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url)
claims=$(jq -cn --argjson now "$now" \
  '{sub: "t15-self-check", name: "T15 self-check", roles: ["customer"],
    iss: "https://app.tidewell.test", iat: $now, exp: ($now + 300)}' | b64url)
signature=$(printf '%s.%s' "$header" "$claims" | openssl dgst -sha256 -sign "$key" -binary | b64url)
token=$header.$claims.$signature

app=https://app.tidewell.test
api() { curl -sS --max-time 10 --cacert "$ca" -H "authorization: Bearer $token" "$@"; }

booking=$(api --fail -H 'content-type: application/json' \
  -d '{"serviceId":"haircut","startsAt":"2027-01-15T10:00:00Z"}' "$app/bookings") \
  || fail "POST $app/bookings with a session signed by booking-jwt was refused"
id=$(jq -r '.id // empty' <<<"$booking")
[ -n "$id" ] || fail "POST $app/bookings answered no booking: $booking"
url=$app/bookings/$id/invite.ics
say "signed in with a session token signed by booking-jwt, made booking $id"

# get NAME [CURL ARGS]: GETs the invite into $work/NAME.body and
# $work/NAME.headers; prints the HTTP status.
get() {
  local name=$1
  shift
  api -o "$work/$name.body" -D "$work/$name.headers" -w '%{http_code}' "$@" "$url" \
    || fail "GET $url did not answer"
}
# header NAME FIELD: the value of FIELD in the response NAME.
header() { tr -d '\r' <"$work/$1.headers" | awk -v f="$(tr '[:upper:]' '[:lower:]' <<<"$2"):" 'tolower($1) == f { $1 = ""; sub(/^ /, ""); print }'; }

status=$(get first)
[ "$status" = 200 ] || fail "GET $url answered $status, not 200: $(cat "$work/first.body")"
grep -q '^BEGIN:VCALENDAR' "$work/first.body" || fail "GET $url served no calendar: $(head -c 200 "$work/first.body")"
etag=$(header first ETag)
[ -n "$etag" ] || fail "GET $url served no ETag"
md5=$(openssl dgst -md5 -r "$work/first.body" | cut -d' ' -f1)
[ "$etag" = "\"$md5\"" ] || fail "GET $url served ETag $etag, not the body's MD5 \"$md5\""
say "GET $url: 200, $(wc -c <"$work/first.body" | tr -d ' ') bytes of text/calendar, ETag $etag"
say "  openssl dgst -md5 of that body: $md5, the ETag"

status=$(get again -H "if-none-match: $etag")
[ "$status" = 304 ] || fail "GET $url with If-None-Match: $etag answered $status, not 304"
[ ! -s "$work/again.body" ] || fail "the 304 carried a body"
[ "$(header again ETag)" = "$etag" ] || fail "the 304's ETag is '$(header again ETag)', not $etag"
say "  sent back in If-None-Match: 304 Not Modified, the same ETag, no body"

status=$(get other -H 'if-none-match: "00000000000000000000000000000000"')
[ "$status" = 200 ] || fail "GET $url with another If-None-Match answered $status, not 200"
cmp -s "$work/first.body" "$work/other.body" || fail "GET $url served a different invite the second time"
say "  with another ETag in If-None-Match: 200, the same invite"
say "the invite's ETag is its MD5, for caching only, at $stage, as at every stage"
