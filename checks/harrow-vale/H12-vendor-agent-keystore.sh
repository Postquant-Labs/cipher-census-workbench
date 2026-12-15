# H12: a vendor's agent on hv-app01, the Tallowquill print agent (a fictional
# vendor), ships its own Java keystore in the vendor's own directory, holding
# an RSA-2048 key and a certificate made by the vendor's own CA. The client
# neither made it nor can change it: the fix is the vendor's. At every stage.
#
# The sweeper has no shell on hv-app01 (its grant runs only the collector), and
# the agent listens on no port, so the keystore is proved where it lives and
# what it holds is proved from here, as H10's known_hosts is:
#
# - On hv-app01: the keystore is committed
#   (clients/harrow-vale/throwaway-keys/tallowquill/print-agent.jks) and baked
#   into its image, world-readable, at
#   /opt/tallowquill/print-agent/conf/print-agent.jks, where the collector,
#   running as the grant's account, can read it. hv-app01's healthcheck reads
#   it as larkspur, the grant's account, and requires its SHA-256 to be the one
#   below, so hv-app01 is not healthy without it, byte for byte. The sweeper
#   starts only once hv-app01 is healthy, and `make stage` and `make reset`
#   wait until it is healthy again.
# - From the sweeper (this check): the committed keystore, mounted read-only
#   at /workbench/vendor-keys/harrow-vale/tallowquill, has that SHA-256, and
#   `keytool -list -v` shows its one entry: an RSA-2048 key whose certificate
#   was issued by the vendor's CA, which is in the chain and signed itself.
# See clients/harrow-vale/MANIFEST.md.
source "$(dirname "$0")/../lib.sh"

keystore=/workbench/vendor-keys/harrow-vale/tallowquill/print-agent.jks
# The keystore's SHA-256; the same value is in
# clients/harrow-vale/hosts/hv-app01/healthcheck.
jks_sha256=a1fa07ccfd58cbb62802bbe985e973d043f78e2e1d47af9c53c4596b325ae671
# The entry's certificate and its issuer, the vendor's CA, as `keytool -list -v`
# prints them (see clients/harrow-vale/throwaway-keys/README.md).
agent_dn='O=Tallowquill Labelware, CN=hv-app01.agents.tallowquill.test'
agent_sha256=96:45:3C:20:3A:BA:EB:AB:5A:8A:6B:26:BA:D4:B2:79:8E:94:C6:41:33:16:13:41:71:85:5D:87:C2:E0:6F:D0
ca_dn='O=Tallowquill Labelware, CN=Tallowquill Agent CA'
ca_sha256=9C:13:24:93:29:37:54:C9:59:B8:7D:2A:BA:98:78:F9:37:FE:9B:1B:3C:11:6A:3B:4A:E5:D6:88:8C:58:22:00
say "harrow-vale is at $(client_stage harrow-vale)"

[ -r "$keystore" ] || fail "the vendor's keystore is not mounted in the sweeper at $keystore"
sum=$(sha256sum <"$keystore" | cut -d' ' -f1)
[ "$sum" = "$jks_sha256" ] \
  || fail "$keystore has SHA-256 $sum, not the $jks_sha256 hv-app01's healthcheck requires"

# No password: keytool lists a JKS keystore's certificates without one (it
# warns that it has not verified the keystore's integrity), as a collector can.
out=$(keytool -list -v -keystore "$keystore" </dev/null 2>&1) \
  || fail "keytool could not list $keystore: $out"
grep -qx 'Your keystore contains 1 entry' <<<"$out" \
  || fail "$keystore does not hold exactly one entry: $(grep '^Your keystore' <<<"$out" || echo none)"
grep -qx 'Alias name: print-agent' <<<"$out" \
  || fail "$keystore's entry is not the print agent's: $(grep '^Alias name' <<<"$out" || echo none)"
grep -qx 'Entry type: PrivateKeyEntry' <<<"$out" \
  || fail "$keystore's entry is not a private key"
grep -qx 'Certificate chain length: 2' <<<"$out" \
  || fail "$keystore's entry's chain is not the agent's certificate and the vendor's CA"

# cert N: prints the Nth certificate of the entry's chain.
cert() {
  awk -v n="Certificate[$1]:" '$0 == n { on = 1; next } /^Certificate\[/ { on = 0 } on' <<<"$out"
}
field() { sed -n "s/^[[:space:]]*$1: //p" | head -n1; }

agent=$(cert 1) ca=$(cert 2)
[ "$(field Owner <<<"$agent")" = "$agent_dn" ] \
  || fail "the entry's certificate is for '$(field Owner <<<"$agent")', not '$agent_dn'"
grep -qx 'Subject Public Key Algorithm: 2048-bit RSA key' <<<"$agent" \
  || fail "the entry's key is not RSA-2048: $(field 'Subject Public Key Algorithm' <<<"$agent")"
[ "$(field SHA256 <<<"$agent")" = "$agent_sha256" ] \
  || fail "the entry's certificate is $(field SHA256 <<<"$agent"), not $agent_sha256"
[ "$(field Issuer <<<"$agent")" = "$ca_dn" ] \
  || fail "the entry's certificate was issued by '$(field Issuer <<<"$agent")', not the vendor's CA, '$ca_dn'"
# The issuer is the vendor's own CA: next in the chain, and signed by itself.
[ "$(field Owner <<<"$ca")" = "$ca_dn" ] && [ "$(field Issuer <<<"$ca")" = "$ca_dn" ] \
  || fail "the chain's CA is '$(field Owner <<<"$ca")', issued by '$(field Issuer <<<"$ca")', not the vendor's own '$ca_dn'"
[ "$(field SHA256 <<<"$ca")" = "$ca_sha256" ] \
  || fail "the vendor's CA certificate is $(field SHA256 <<<"$ca"), not $ca_sha256"

say "the Tallowquill print agent's keystore on hv-app01 (SHA-256 $sum) holds an RSA-2048 key, issued by the vendor's CA:"
say "  Alias name: print-agent"
grep -E '^(Owner|Issuer|Signature algorithm name|Subject Public Key Algorithm):' <<<"$agent" \
  | while read -r line; do say "  $line"; done
say "  SHA256: $agent_sha256"
say "  issuer's SHA256: $ca_sha256"
