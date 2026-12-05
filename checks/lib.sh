# Shared helpers for self-checks. Sourced, not executed.
#
# A self-check proves that one planted problem is present, using ordinary tools
# and never the product. It exits 0 when the problem is present and non-zero
# when it is not. For a problem with an access grant, a second self-check
# proves the corrected grant the product asks for is in place and restricted.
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
