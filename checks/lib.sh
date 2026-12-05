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
# check proving it is in place and restricted.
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

# prove_minimal_grant CLIENT GRANT DEST PORT
# Proves that GRANT, a forced-command grant, is in place for DEST (user@host)
# and really restricted: it runs only its forced command (the collector stub);
# an arbitrary command, port forwarding and a PTY are all refused. PORT is a
# port a service listens on, on the host (HTTP, HTTPS or SMTP), which local
# forwarding (-W) would reach were it allowed.
prove_minimal_grant() {
  local client=$1 grant=$2 dest=$3 port=$4 out rc nonce stub_output
  stub_output="cipher-census-collector stub on ${dest#*@}"

  # 1. The key is accepted and runs the forced command.
  rc=0
  out=$(grant_ssh "$client" "$grant" -T "$dest" 2>&1 </dev/null) || rc=$?
  [ "$rc" -eq 0 ] && [ "$out" = "$stub_output" ] \
    || fail "$grant did not run the collector on $dest (exit $rc): $out"
  say "$grant runs the forced command: $out"

  # 2. An arbitrary command is not run: the forced command runs instead.
  nonce="arbitrary-command-$RANDOM$RANDOM"
  rc=0
  out=$(grant_ssh "$client" "$grant" -T "$dest" "echo $nonce; id -un" 2>&1 </dev/null) || rc=$?
  [ "$out" = "$stub_output" ] \
    || fail "$grant ran something other than the forced command (exit $rc): $out"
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
# /workbench/repo-tokens/<client> (compose.yaml).

FORGE_URL=http://forge.larkspur.test:3000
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
