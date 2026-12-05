# Shared helpers for self-checks. Sourced, not executed.
#
# A self-check proves that one planted problem is present, using ordinary tools
# and never the product. It exits 0 when the problem is present and non-zero
# when it is not. For a problem with an access grant, a second self-check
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
