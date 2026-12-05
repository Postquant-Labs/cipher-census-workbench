# Shared helpers for self-checks. Sourced, not executed.
#
# A self-check proves that one planted problem is present, using ordinary tools
# and never the product. It exits 0 when the problem is present and non-zero
# when it is not.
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
