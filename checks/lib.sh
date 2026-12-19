# Shared helpers for self-checks. Sourced, not executed.
#
# A self-check proves that one planted problem is present, using ordinary tools
# and never the product. It exits 0 when the problem is present and non-zero
# when it is not. A problem that changes between stages is checked against
# the client's current stage (client_stage): the check exits 0 only when the
# client's systems look the way the manifest says they do at that stage, with
# the problem or with its fix. For a problem with an access grant, a second self-check
# proves the corrected grant the product asks for is in place and restricted;
# a grant that serves several problems (a repository token) has a grant-<slug>
# check proving it is in place and restricted. An unplanted codebase has no
# planted problem: its unplanted-<repo> check proves it is on the forge,
# unmodified, at its pinned commit (prove_unplanted_codebase).
#
# Sourcing this file turns on `set -euo pipefail` for the check, so any
# unexpected error fails it.

set -euo pipefail

# OpenSSL 3 refuses TLS 1.0/1.1 (and other weak settings) above security
# level 0, so the client lowers it to see what the server really accepts.
LEGACY_CIPHERS='DEFAULT:@SECLEVEL=0'

say()  { printf '    %s\n' "$*"; }
fail() { printf '    FAIL: %s\n' "$*"; exit 1; }

# Stages ------------------------------------------------------------------
#
# `make stage` and `make reset` (scripts/stage) record each fictional client's
# current stage in the stages volume, mounted read-only at
# /workbench/stages/<client> (compose.yaml). A client with no record is at
# baseline.

STAGES_DIR=/workbench/stages

# client_stage CLIENT
# Prints CLIENT's current stage.
client_stage() {
  local file=$STAGES_DIR/$1
  if [ -s "$file" ]; then cat "$file"; else echo baseline; fi
}

# tls_protocol HOST PORT FLAG
# Prints the protocol negotiated when the client offers only FLAG (an
# openssl s_client flag such as -tls1 or -tls1_1), or nothing if refused.
tls_protocol() {
  local host=$1 port=$2 flag=$3
  { openssl s_client -brief -connect "$host:$port" -servername "$host" \
      "$flag" -cipher "$LEGACY_CIPHERS" </dev/null 2>&1 || true; } \
    | sed -n 's/^Protocol version: *//p'
}

# server_cert HOST PORT
# Prints the leaf certificate the server presents, as PEM.
server_cert() {
  local host=$1 port=$2
  { openssl s_client -connect "$host:$port" -servername "$host" \
      -cipher "$LEGACY_CIPHERS" </dev/null 2>/dev/null || true; } \
    | openssl x509 -outform PEM
}

# tls_group HOST PORT [S_CLIENT-ARGS...]
# Prints the key-exchange group a TLS connection to HOST agrees on (such as
# X25519, prime256v1 or X25519MLKEM768), or nothing if the handshake fails. S_CLIENT-ARGS
# narrow what the client offers (-groups, -tls1_2). With none, the sweeper's
# OpenSSL 3.5 offers its defaults, X25519MLKEM768 first.
tls_group() {
  local host=$1 port=$2
  shift 2
  { openssl s_client -brief -connect "$host:$port" -servername "$host" "$@" </dev/null 2>&1 || true; } \
    | sed -n -e 's/^Negotiated TLS1\.3 group: *//p' \
        -e 's/^Peer Temp Key: *ECDH, *\([^,]*\).*/\1/p' \
        -e 's/^Peer Temp Key: *\([^,]*\).*/\1/p' | head -n1
}

# SSH access grants -------------------------------------------------------
#
# Each client's grant keys are mounted read-only at /workbench/grants/<client>/
# (compose.yaml). Git checks them out with mode 0644, which ssh may refuse for a
# private key, so grant_ssh hands ssh a private 0600 copy.

GRANTS_DIR=/workbench/grants

# grant_ssh CLIENT GRANT SSH-ARGS...
# Runs `ssh SSH-ARGS...` authenticating with only GRANT, a key in CLIENT's
# grants directory. Non-interactive: no agent, no other identities, no prompts.
# Host keys are not verified: these checks are about the grant, not the host's
# identity. Prints ssh's output and returns its exit status.
grant_ssh() {
  local client=$1 grant=$2 key rc=0
  shift 2
  key=$(mktemp)
  install -m 600 "$GRANTS_DIR/$client/$grant" "$key"
  ssh -F /dev/null -i "$key" \
    -o IdentitiesOnly=yes -o IdentityAgent=none -o BatchMode=yes \
    -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null \
    -o LogLevel=ERROR -o ConnectTimeout=5 \
    "$@" || rc=$?
  rm -f "$key"
  return "$rc"
}

# collector_command CLIENT-NAME
# Prints the forced command every minimal SSH grant carries: the product's
# read-only collector, bound to the client, writing its evidence bundle to
# stdout (docs/adr/0006-host-grants-force-the-products-collector.md).
# CLIENT-NAME is the client's name as its sweep definition gives it.
collector_command() {
  printf "/usr/local/bin/census collect --client '%s' --stdout" "$1"
}

# collector_ran STDOUT CLIENT-NAME HOST
# Succeeds if STDOUT is what collector_command writes on HOST for CLIENT-NAME:
# the stub's identifying line, which names the arguments it was given
# (shared/ssh-grant/census), or, where a locally built census is mounted over
# the stub (`make up CENSUS_BIN=...`), exactly one JSON document: an evidence
# bundle naming that client and host (the collector takes the host's name from
# the OS, which is the container's hostname).
collector_ran() {
  local out=$1 name=$2 host=$3
  [ "$out" = "census stub on $host: 'collect' '--client' '$name' '--stdout'" ] && return 0
  jq -e -s --arg c "$name" --arg h "$host" \
    'length == 1 and (.[0] | .format == "cipher-census-evidence-bundle"
                      and .evidence.client == $c and .evidence.host == $h)' \
    <<<"$out" >/dev/null 2>&1
}

# grant_session CLIENT GRANT DEST [COMMAND]
# Opens a session on DEST with only GRANT, without a PTY, asking for a shell
# (as the product's own check does) or running COMMAND. Prints the session's
# stdout, then its stderr and exit status on a line of their own, and returns
# ssh's exit status. Stdout is kept apart so it can be compared whole: the
# product reads the evidence bundle from it.
grant_session() {
  local client=$1 grant=$2 dest=$3 err rc=0
  shift 3
  err=$(mktemp) || return 2
  grant_ssh "$client" "$grant" -T "$dest" "$@" </dev/null 2>"$err" || rc=$?
  printf '\n[exit %s] %s' "$rc" "$(tr '\n' ' ' <"$err")"
  rm -f "$err"
  return "$rc"
}

# prove_minimal_grant CLIENT CLIENT-NAME GRANT DEST PORT
# Proves that GRANT, a forced-command grant, is in place for DEST (user@host)
# and really restricted: it runs only its forced command, the collector for
# CLIENT-NAME (collector_command); an arbitrary command, port forwarding and a
# PTY are all refused. CLIENT is the client's directory name, CLIENT-NAME its
# name as its sweep definition gives it. PORT is a port a service listens on,
# on the host (HTTP, HTTPS or SMTP), which local forwarding (-W) would reach
# were it allowed.
prove_minimal_grant() {
  local client=$1 name=$2 grant=$3 dest=$4 port=$5 host=${4#*@} out session rc nonce

  # 1. The key is accepted and, asked for a shell, runs the forced command.
  rc=0
  session=$(grant_session "$client" "$grant" "$dest") || rc=$?
  out=$(sed '$d' <<<"$session")
  [ "$rc" -eq 0 ] && collector_ran "$out" "$name" "$host" \
    || fail "$grant did not run $(collector_command "$name") on $dest; got: $out $(tail -n1 <<<"$session")"
  say "$grant runs the forced command, $(collector_command "$name"): $(head -c 160 <<<"$out")"

  # 2. An arbitrary command is not run: the forced command runs instead.
  nonce="arbitrary-command-$RANDOM$RANDOM"
  rc=0
  session=$(grant_session "$client" "$grant" "$dest" "echo $nonce; id -un") || rc=$?
  out=$(sed '$d' <<<"$session")
  collector_ran "$out" "$name" "$host" \
    || fail "$grant ran something other than the forced command; got: $out $(tail -n1 <<<"$session")"
  say "an arbitrary command is refused: 'echo $nonce; id -un' ran the collector"

  # 3. Port forwarding is refused, local (here stdio, -W) and remote (-R).
  rc=0
  out=$(grant_ssh "$client" "$grant" -W "127.0.0.1:$port" "$dest" 2>&1 \
          < <(printf 'HEAD / HTTP/1.0\r\n\r\n')) || rc=$?
  # A forward that got through would show the service's answer: an HTTP status
  # line, or an SMTP greeting.
  [ "$rc" -ne 0 ] && grep -q 'stdio forwarding failed' <<<"$out" && ! grep -qE '^(HTTP/|220 )' <<<"$out" \
    || fail "$grant was allowed local port forwarding (exit $rc): $out"
  say "local port forwarding is refused: $out"

  rc=0
  out=$(grant_ssh "$client" "$grant" -o ExitOnForwardFailure=yes \
          -R 2222:127.0.0.1:22 "$dest" 2>&1 </dev/null) || rc=$?
  [ "$rc" -ne 0 ] && grep -q 'remote port forwarding failed' <<<"$out" \
    || fail "$grant was allowed remote port forwarding (exit $rc): $out"
  say "remote port forwarding is refused: $out"

  # 4. A PTY is refused (-tt forces the request even without a terminal).
  rc=0
  out=$(grant_ssh "$client" "$grant" -tt "$dest" 2>&1 </dev/null) || rc=$?
  grep -q 'PTY allocation request failed' <<<"$out" \
    || fail "$grant was given a PTY (exit $rc): $out"
  say "a PTY is refused: $out"
}

# SSH servers -------------------------------------------------------------

# ssh_handshake HOST [SSH-ARGS...]
# Connects to HOST's sshd far enough to see the key exchange, and prints ssh's
# debug output, without the carriage returns ssh ends its log lines with. No
# key is offered, so the connection ends after the key exchange, refused at
# authentication.
ssh_handshake() {
  local host=$1
  shift
  { ssh -vv -F /dev/null -o BatchMode=yes -o IdentitiesOnly=yes -o IdentityAgent=none \
      -o IdentityFile=/dev/null -o PreferredAuthentications=publickey \
      -o StrictHostKeyChecking=no -o UserKnownHostsFile=/dev/null -o ConnectTimeout=5 \
      "$@" "probe@$host" true </dev/null 2>&1 || true; } | tr -d '\r'
}

# ssh_server_kex HOST
# Prints the key-exchange algorithms HOST's sshd offers in its KEXINIT, one per
# line, leaving out the extension markers (ext-info-*, kex-strict-*).
ssh_server_kex() {
  ssh_handshake "$1" \
    | sed -n '/peer server KEXINIT proposal/,/KEX algorithms:/s/^debug2: KEX algorithms: //p' \
    | head -n1 | tr ',' '\n' | grep -v -e '^ext-info-' -e '^kex-strict-' || true
}

# ssh_negotiated_kex HOST [SSH-ARGS...]
# Prints the key-exchange algorithm a connection to HOST agrees on, or nothing
# if none could be agreed. SSH-ARGS can narrow what the client offers.
ssh_negotiated_kex() {
  ssh_handshake "$@" | sed -n 's/^debug1: kex: algorithm: //p' | head -n1
}

# Repository-token grants -------------------------------------------------
#
# The forge (forge.larkspur.test) holds each fictional client's codebases in an
# organization named after the client. Seeding the forge (`make up`) issues
# each client one read-only repository token and hands it to the sweeper
# through the repo-tokens volume, mounted read-only at
# /workbench/repo-tokens/<client> (compose.yaml). The forge serves HTTPS
# only, with a certificate the workbench CA signed, which the sweeper's trust
# store holds, so git and curl verify it (checks/forge/stable-forge-cert.sh).

FORGE_URL=https://forge.larkspur.test
REPO_TOKENS_DIR=/workbench/repo-tokens

# repo_token CLIENT
# Prints CLIENT's repository token.
repo_token() {
  local file=$REPO_TOKENS_DIR/$1
  if [ ! -s "$file" ]; then
    echo "no repository token for $1 at $file (is the forge seeded? make up)" >&2
    return 1
  fi
  cat "$file"
}

# grant_git CLIENT GIT-ARGS...
# Runs `git GIT-ARGS...` authenticating to the forge with only CLIENT's
# repository token (as the HTTP basic-auth password). Non-interactive: no
# credential helpers, no prompts, no user or system git config.
grant_git() {
  local client=$1 token
  shift
  token=$(repo_token "$client") || return 1
  GIT_TERMINAL_PROMPT=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
    git -c credential.helper= \
      -c "http.extraHeader=Authorization: Basic $(printf 'larkspur:%s' "$token" | base64 -w0)" \
      "$@"
}

# grant_api CLIENT METHOD PATH [CURL-ARGS...]
# Calls the forge's API at PATH (under /api/v1) with only CLIENT's repository
# token. Prints the response body, then the HTTP status on a line of its own.
grant_api() {
  local client=$1 method=$2 path=$3 token
  shift 3
  token=$(repo_token "$client") || return 1
  curl -sS -w '\n%{http_code}\n' -X "$method" \
    -H "Authorization: token $token" -H 'Content-Type: application/json' \
    "$@" "$FORGE_URL/api/v1$path"
}

# clone_codebase CLIENT REPO DIR
# Clones REPO from CLIENT's organization on the forge into DIR, with only
# CLIENT's repository token.
clone_codebase() {
  local client=$1 repo=$2 dir=$3 out
  out=$(grant_git "$client" clone --quiet "$FORGE_URL/$client/$repo.git" "$dir" 2>&1) \
    || fail "$client's token could not clone $client/$repo: $out"
}

# prove_repo_token_grant CLIENT REPO...
# Proves CLIENT's repository token is in place and read-only: the forge
# refuses a read without it; it clones each REPO and lists exactly REPO... as
# CLIENT's repositories; it is refused a push and the creation of a
# repository. The REPOs are names within CLIENT's organization.
prove_repo_token_grant() {
  local client=$1 first=$2 url work rc out resp status names want heads branch path
  shift
  want=$(printf '%s\n' "$@" | sed "s|^|$client/|" | sort | xargs)
  url=$FORGE_URL/$client/$first.git
  work=$(mktemp -d)
  # shellcheck disable=SC2064 # removed on any exit, including a fail
  trap "rm -rf '$work'" EXIT

  # 1. Without a token the forge refuses, so what follows is the token's doing.
  # It must be refused for want of credentials (git, unable to prompt, cannot
  # answer the forge's 401), not for some other reason such as the forge being down.
  rc=0
  out=$(GIT_TERMINAL_PROMPT=0 GIT_CONFIG_NOSYSTEM=1 GIT_CONFIG_GLOBAL=/dev/null \
          git -c credential.helper= ls-remote "$url" 2>&1) || rc=$?
  [ "$rc" -ne 0 ] || fail "$client/$first can be read without a token"
  grep -q 'could not read Username' <<<"$out" \
    || fail "reading $client/$first without a token failed, but not by asking for credentials: $out"
  say "without a token, reading $client/$first is refused: $(tail -n1 <<<"$out")"

  # 2. The token clones each codebase.
  for repo; do
    clone_codebase "$client" "$repo" "$work/$repo"
    say "the token clones $client/$repo: $(git -C "$work/$repo" log --oneline -1)"
  done

  # 3. The token lists the client's repositories, and only those.
  resp=$(grant_api "$client" GET "/orgs/$client/repos")
  status=$(tail -n1 <<<"$resp")
  [ "$status" = 200 ] || fail "the token cannot list $client's repositories (HTTP $status): $resp"
  names=$(sed '$d' <<<"$resp" | jq -r '.[].full_name' | sort | xargs)
  [ "$names" = "$want" ] || fail "the token lists $client's repositories as '$names', expected '$want'"
  say "the token lists $client's repositories: $names"

  # 4. A push is refused, and the pushed branch does not reach the forge.
  branch=push-probe-$RANDOM$RANDOM
  git -C "$work/$first" -c user.name=sweeper -c user.email=sweeper@larkspur.test \
    commit --quiet --allow-empty -m "push probe"
  rc=0
  out=$(grant_git "$client" -C "$work/$first" push origin "HEAD:refs/heads/$branch" 2>&1) || rc=$?
  [ "$rc" -ne 0 ] || fail "the token was allowed to push $branch to $client/$first: $out"
  heads=$(grant_git "$client" ls-remote --heads "$url" 2>&1) \
    || fail "listing $client/$first's branches failed: $heads"
  ! grep -q "refs/heads/$branch" <<<"$heads" \
    || fail "the push of $branch failed but the branch is on the forge"
  say "a push is refused: $(grep -m1 -iE 'denied|forbidden|403' <<<"$out" || tail -n1 <<<"$out")"

  # 5. Creating a repository is refused, in the organization and as the user.
  for path in "/orgs/$client/repos" /user/repos; do
    resp=$(grant_api "$client" POST "$path" --data '{"name":"create-probe"}')
    status=$(tail -n1 <<<"$resp")
    [ "$status" = 403 ] \
      || fail "creating a repository at $path was not refused with 403 (HTTP $status): $resp"
    say "creating a repository at $path is refused: HTTP $status"
  done
}

# Kubernetes service-account grants ---------------------------------------
#
# A client whose systems run on a cluster hands Larkspur a kubeconfig for a
# service account. `make up` (scripts/cluster) writes it to the kubeconfigs
# volume, mounted read-only at /workbench/kubeconfigs/<client> (compose.yaml).

KUBECONFIGS_DIR=/workbench/kubeconfigs

# grant_kubectl CLIENT KUBECTL-ARGS...
# Runs `kubectl KUBECTL-ARGS...` with only CLIENT's kubeconfig: no other
# kubeconfig, and a cache of its own that is removed afterwards.
grant_kubectl() {
  local client=$1 file=$KUBECONFIGS_DIR/$1 cache rc=0
  shift
  if [ ! -s "$file" ]; then
    echo "no kubeconfig for $client at $file (is its cluster up? make up)" >&2
    return 1
  fi
  cache=$(mktemp -d)
  KUBECONFIG=$file kubectl --cache-dir "$cache" --request-timeout=20s "$@" || rc=$?
  rm -rf "$cache"
  return "$rc"
}

# self_check_kubectl CLIENT KUBECTL-ARGS...
# Runs `kubectl KUBECTL-ARGS...` as the workbench's own self-check account in
# CLIENT's cluster, not through the grant: for what a self-check must see
# inside a running Pod (`kubectl exec`), which the grant may not do. The
# account may only read Pods and exec into them, in the namespaces its Roles
# name (clients/tidewell/cluster/base/self-check.yaml). Its token is minted
# for each `make check` and handed to the self-checks in the environment, as
# <CLIENT>_SELF_CHECK_TOKEN (TIDEWELL_SELF_CHECK_TOKEN), and written only to
# a temporary kubeconfig for this call, removed afterwards. The
# API server and its CA are the grant's kubeconfig's.
self_check_kubectl() {
  local client=$1 grant=$KUBECONFIGS_DIR/$1 var token dir rc=0
  shift
  var=$(tr '[:lower:]-' '[:upper:]_' <<<"$client")_SELF_CHECK_TOKEN
  token=${!var-}
  if [ -z "$token" ]; then
    echo "no self-check token for $client in $var (run the self-checks with make check, with its cluster up)" >&2
    return 1
  fi
  if [ ! -s "$grant" ]; then
    echo "no kubeconfig for $client at $grant (is its cluster up? make up)" >&2
    return 1
  fi
  dir=$(mktemp -d)
  KUBECONFIG=$grant kubectl config view --raw --minify -o json \
    | jq --arg token "$token" '.users = [{name: "self-check", user: {token: $token}}]
        | .contexts[0].context.user = "self-check"' >"$dir/kubeconfig" \
    || { rm -rf "$dir"; echo "could not read $grant" >&2; return 1; }
  KUBECONFIG=$dir/kubeconfig kubectl --cache-dir "$dir/cache" --request-timeout=30s "$@" || rc=$?
  rm -rf "$dir"
  return "$rc"
}

# Workloads built from staged codebases -----------------------------------
#
# A client's service in its cluster runs an image the workbench built from
# the service's codebase as the forge held it at the client's stage, named
# <client>.test/<repo>:<stage>-<forge commit> (scripts/cluster, build_images)
# and loaded into the cluster (there is no registry).

# prove_staged_workload CLIENT NAMESPACE REPO HEAD
# Proves through CLIENT's grant that the Deployment REPO in NAMESPACE runs an
# image CLIENT built from REPO's codebase at HEAD, the forge commit of
# CLIENT's current stage (as clone_staged_codebase proved it), and not a
# stock image such as nginx: its one container's image is
# <client>.test/REPO:<stage>-HEAD; the Deployment has rolled out (every
# replica updated, ready and available); and every pod of it, but those
# being deleted, runs that image and is ready.
prove_staged_workload() {
  local client=$1 ns=$2 repo=$3 head=$4 stage want deploy image pods bad
  stage=$(client_stage "$client")
  want=$client.test/$repo:$stage-$head
  deploy=$(grant_kubectl "$client" -n "$ns" get deployment "$repo" -o json) \
    || fail "the grant cannot read the Deployment $ns/$repo"
  image=$(jq -r '[.spec.template.spec.containers[].image] | join(" ")' <<<"$deploy")
  [ "$image" = "$want" ] \
    || fail "$ns/$repo runs '$image', not $want (built from $client/$repo at $stage)"
  jq -e '.spec.replicas as $n
         | .metadata.generation == .status.observedGeneration and $n > 0
           and ([.status.updatedReplicas, .status.readyReplicas, .status.availableReplicas]
                | all(. == $n))' <<<"$deploy" >/dev/null \
    || fail "$ns/$repo has not rolled out: $(jq -c '{generation: .metadata.generation, status: .status}' <<<"$deploy")"
  pods=$(grant_kubectl "$client" -n "$ns" get pods -l "app=$repo" -o json \
           | jq '[.items[] | select(.metadata.deletionTimestamp == null)]') \
    || fail "the grant cannot list $ns/$repo's pods"
  [ "$(jq length <<<"$pods")" -gt 0 ] || fail "$ns/$repo has no pods"
  bad=$(jq -r --arg want "$want" '.[] | select(
          ([.status.containerStatuses[]? | select(.ready and .image == $want)] | length) == 0)
        | "\(.metadata.name): \([.status.containerStatuses[]? | "\(.image) ready=\(.ready)"] | join(", "))"' <<<"$pods")
  [ -z "$bad" ] || fail "$ns/$repo has pods not running $want, ready: $bad"
  say "$ns/$repo runs $want, built from $client/$repo at its $stage head; $(jq length <<<"$pods") pod(s), all ready"
}

# Signing in to booking-api -----------------------------------------------
#
# booking-api, at https://app.tidewell.test, takes a session token signed
# with its own key (RS256, the RSA key in the booking/booking-jwt Secret). A
# self-check that must call it signs one itself, with that key read through
# the grant.

# booking_session_key DIR
# Writes Tidewell's CA (from the booking/app-tls Secret), to verify
# app.tidewell.test with, to DIR/tidewell-ca.crt, and booking-api's signing
# key (from the booking/booking-jwt Secret) to DIR/booking-jwt.key, both read
# through the grant; fails unless the key is the committed
# throwaway-keys/cluster/booking-jwt.key, whose public key's SHA-256
# clients/tidewell/throwaway-keys/README.md gives.
booking_session_key() {
  local dir=$1 committed fingerprint
  grant_kubectl tidewell -n booking get secret app-tls -o jsonpath='{.data.ca\.crt}' | base64 -d >"$dir/tidewell-ca.crt" \
    || fail "the grant cannot read booking/app-tls's CA"
  grant_kubectl tidewell -n booking get secret booking-jwt -o jsonpath='{.data.private\.pem}' | base64 -d >"$dir/booking-jwt.key" \
    || fail "the grant cannot read booking/booking-jwt's key"
  committed=a60e09369b5a7ef4a149dcb2738eb897d589c7beabdedf2b10b407f7592d853a
  fingerprint=$(openssl pkey -in "$dir/booking-jwt.key" -pubout -outform DER 2>/dev/null | openssl dgst -sha256 -r | cut -d' ' -f1)
  [ "$fingerprint" = "$committed" ] \
    || fail "booking/booking-jwt's public key SHA-256 is '$fingerprint', not the committed booking-jwt.key's $committed"
  say "booking/booking-jwt holds the committed booking-jwt.key (public key SHA-256 $committed)"
}

# b64url: stdin, base64url-encoded without padding, as a JWT's parts are.
b64url() { base64 -w0 | tr '+/' '-_' | tr -d '='; }

# booking_session_token KEY SUBJECT NAME
# Prints a session token as booking-api issues one (src/auth/tokens.js):
# RS256 with KEY, its issuer, SUBJECT and NAME, a customer, five minutes' life.
# Returns non-zero, printing nothing, if it cannot sign one.
booking_session_token() {
  local key=$1 sub=$2 name=$3 now header claims signature
  now=$(date +%s)
  header=$(printf '{"alg":"RS256","typ":"JWT"}' | b64url) || return 1
  claims=$(jq -cn --argjson now "$now" --arg sub "$sub" --arg name "$name" \
    '{sub: $sub, name: $name, roles: ["customer"],
      iss: "https://app.tidewell.test", iat: $now, exp: ($now + 300)}' | b64url) || return 1
  signature=$(printf '%s.%s' "$header" "$claims" | openssl dgst -sha256 -sign "$key" -binary | b64url) || return 1
  [ -n "$signature" ] || return 1
  printf '%s.%s.%s\n' "$header" "$claims" "$signature"
}

# Discovered targets ------------------------------------------------------

# prove_no_grant_names TARGET NAMES
# Proves that no grant the sweeper holds, for any client, names TARGET: not
# the SSH grant keys (their comments included), the repository tokens or the
# kubeconfigs. NAMES is an extended regex of TARGET's names, matched without
# regard to case.
prove_no_grant_names() {
  local target=$1 names=$2 dir named rc=0
  for dir in "$GRANTS_DIR" "$REPO_TOKENS_DIR" "$KUBECONFIGS_DIR"; do
    [ -n "$(ls -A "$dir" 2>/dev/null)" ] || fail "the sweeper holds no grants in $dir"
  done
  named=$(grep -rlIiE "$names" "$GRANTS_DIR" "$REPO_TOKENS_DIR" "$KUBECONFIGS_DIR") || rc=$?
  [ "$rc" -le 1 ] || fail "could not search the grants for $target (grep exit $rc)"
  [ -z "$named" ] || fail "a grant names $target: $named"
  say "no grant in $GRANTS_DIR, $REPO_TOKENS_DIR or $KUBECONFIGS_DIR names $target"
}

# Codebases that change between stages ------------------------------------
#
# A staged codebase's `main` on the forge is its baseline commit, then each
# stage's commits on top, pushed in order by `make stage` and never forced
# (forge-seed --stage). Its commits have fixed authors and dates, so each
# stage's head has the same SHA on every machine. checks/<client>/codebase-heads
# lists them, one `<repo> <stage> <sha>` per line, stages in order.

# clone_staged_codebase CLIENT REPO DIR
# Clones REPO as clone_codebase does, then proves its history is what CLIENT's
# current stage says: `main` is that stage's head in codebase-heads, and every
# earlier stage's head is an ancestor of it (history only grows; no stage's
# commits were rewritten), and no later stage's head is on the forge at all
# (so after `make reset` the forge holds the baseline commit alone).
clone_staged_codebase() {
  local client=$1 repo=$2 dir=$3 heads stage head want s sha later=no resp status
  heads=$(dirname "${BASH_SOURCE[0]}")/$client/codebase-heads
  stage=$(client_stage "$client")
  clone_codebase "$client" "$repo" "$dir"
  head=$(git -C "$dir" rev-parse HEAD)
  want=$(awk -v r="$repo" -v s="$stage" '$1 == r && $2 == s { print $3 }' "$heads")
  [ -n "$want" ] || fail "$heads has no head for $repo at $stage"
  [ "$head" = "$want" ] \
    || fail "$client/$repo main is $head at $stage, not $want ($(git -C "$dir" log --oneline -1))"
  while read -r s sha; do
    if [ "$later" = no ]; then
      git -C "$dir" merge-base --is-ancestor "$sha" HEAD \
        || fail "$client/$repo main at $stage does not build on its $s head $sha"
      [ "$s" = "$stage" ] && later=yes
      continue
    fi
    # A later stage's commits are not on the forge at all, not even
    # unreachable: `make reset` empties the forge rather than rewinding main.
    [ "$sha" != "$head" ] || continue
    resp=$(grant_api "$client" GET "/repos/$client/$repo/git/commits/$sha")
    status=$(tail -n1 <<<"$resp")
    [ "$status" = 404 ] \
      || fail "the forge holds $client/$repo's $s head $sha at $stage (HTTP $status)"
  done < <(awk -v r="$repo" '$1 == r { print $2, $3 }' "$heads")
  say "$client/$repo main is its $stage head $head, $(git -C "$dir" rev-list --count HEAD) commit(s): $(git -C "$dir" log --format=%s | paste -sd'|' | sed 's/|/ <- /g')"
}

# Unplanted codebases -----------------------------------------------------
#
# A real open-source project a fictional client owns, pushed to the forge as
# <client>/<repo> unmodified, at the commit clients/unplanted-codebases pins
# (scripts/fetch, forge/forge-seed). The sweeper mounts that file read-only at
# /workbench/unplanted-codebases, so the pin a check compares with is the one
# that was fetched and pushed.

UNPLANTED_PINS=/workbench/unplanted-codebases

# unplanted_pin CLIENT REPO
# Prints "UPSTREAM SHA LICENSE" for CLIENT's unplanted codebase REPO.
unplanted_pin() {
  local pin
  pin=$(awk -v c="$1" -v r="$2" '$1 == c && $2 == r { print $3, $4, $5 }' "$UNPLANTED_PINS")
  [ -n "$pin" ] || fail "$UNPLANTED_PINS pins no $1/$2"
  printf '%s\n' "$pin"
}

# prove_unplanted_codebase CLIENT REPO
# Proves CLIENT's unplanted codebase REPO is on the forge as its pin says,
# with only CLIENT's repository token: `main`, the forge's only branch and its
# HEAD, is the pinned commit, there are no tags, and the commit carries the
# project's own license at the top of its tree.
prove_unplanted_codebase() {
  local client=$1 repo=$2 upstream sha license url refs symref main head others work file f out
  read -r upstream sha license < <(unplanted_pin "$client" "$repo")
  url=$FORGE_URL/$client/$repo.git

  # Lines are "OID<tab>REF", and, first, "ref: refs/heads/main<tab>HEAD".
  refs=$(grant_git "$client" ls-remote --symref "$url" 2>&1) \
    || fail "$client's token could not list $client/$repo's refs: $refs"
  symref=$(awk -F'\t' '$1 ~ /^ref: / && $2 == "HEAD" { sub(/^ref: /, "", $1); print $1 }' <<<"$refs")
  main=$(awk -F'\t' '$1 !~ /^ref: / && $2 == "refs/heads/main" { print $1 }' <<<"$refs")
  head=$(awk -F'\t' '$1 !~ /^ref: / && $2 == "HEAD" { print $1 }' <<<"$refs")
  others=$(awk -F'\t' '$1 !~ /^ref: / && $2 != "HEAD" && $2 != "refs/heads/main" { print $2 }' <<<"$refs" | xargs)
  [ "$main" = "$sha" ] || fail "$client/$repo main is '${main:-missing}', not the pinned $sha"
  [ "$symref" = refs/heads/main ] && [ "$head" = "$sha" ] \
    || fail "$client/$repo HEAD is '${head:-missing}' (${symref:-no branch}), not main at the pinned $sha"
  [ -z "$others" ] || fail "$client/$repo has refs besides main: $others"
  say "$client/$repo HEAD is main, the pinned $sha of $upstream, its only ref"

  # The commit itself, fetched and so hashed by git, with its license.
  work=$(mktemp -d)
  # shellcheck disable=SC2064 # removed on any exit, including a fail
  trap "rm -rf '$work'" EXIT
  out=$(grant_git "$client" clone --quiet --depth 1 "$url" "$work/$repo" 2>&1) \
    || fail "$client's token could not clone $client/$repo: $out"
  [ "$(git -C "$work/$repo" rev-parse HEAD)" = "$sha" ] \
    || fail "$client/$repo cloned at $(git -C "$work/$repo" rev-parse HEAD), not $sha"
  file=
  for f in "$work/$repo"/LICENSE*; do
    if [ -f "$f" ]; then file=${f##*/}; break; fi
  done
  [ -n "$file" ] || fail "$client/$repo has no LICENSE file at its top level"
  case $license in
    Apache-2.0) grep -q 'Apache License' "$work/$repo/$file" ;;
    MIT) grep -q 'Permission is hereby granted, free of charge' "$work/$repo/$file" ;;
    *) fail "no way to recognise the $license license" ;;
  esac || fail "$client/$repo's $file is not the $license license"
  say "$client/$repo carries its own $license license, unmodified, in $file: $(git -C "$work/$repo" log --oneline -1)"
}

# line_at DIR FILE LINE PATTERN
# Succeeds if line LINE of DIR/FILE matches the extended regex PATTERN, and
# prints it as FILE:LINE; fails the check otherwise. Pins a planted problem to
# the place its finding names, so a stage that keeps the problem keeps it on
# the same line, and the finding's location does not move.
line_at() {
  local dir=$1 file=$2 line=$3 pattern=$4 text
  [ -f "$dir/$file" ] || fail "there is no $file"
  text=$(sed -n "${line}p" "$dir/$file")
  grep -qE "$pattern" <<<"$text" \
    || fail "$file:$line does not match /$pattern/: '$text'"
  say "  $file:$line: $(sed 's/^ *//' <<<"$text")"
}

# python_function FILE NAME
# Prints the top-level Python function NAME in FILE, each line prefixed with
# its line number, or nothing if FILE has no such function.
python_function() {
  awk -v name="$2" '
    found && /^[^[:space:]#]/ { exit }
    $0 ~ "^def " name "\\(" { found = 1 }
    found { printf "%d: %s\n", NR, $0 }
  ' "$1"
}
