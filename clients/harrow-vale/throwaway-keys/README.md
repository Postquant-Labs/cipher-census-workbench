# Throwaway keys: Harrow & Vale Logistics

**These keys protect nothing.** They belong to a fictional client on a public
test workbench, they are published on purpose, and nobody should trust them for
anything.

They are committed so that every run of the workbench, on any machine, presents
the same keys and certificates, and the product's findings (whose IDs derive
from the public key or certificate) stay stable across runs and stages
(ADR-0002). Directories named `throwaway-keys/` are allowlisted as a whole in
`.gitleaks.toml` and `.github/secret_scanning.yml`. A key anywhere else fails
`make lint`.

| Path | What | Used by | Planted problem |
|---|---|---|---|
| `hv-app01/ssh_host_rsa_key` (+ `.pub`) | RSA-3072 SSH host key, the host's only one | `hv-app01` sshd | H02 |
| `hv-app01/dispatch.jks` | JKS keystore, password `harrowvale`, holding one entry, `dispatch`: an RSA-2048 key and its self-signed certificate for `dispatch.harrowvale.test`, valid to 2036 | `hv-app01` Tomcat | H04 |
| `grants/grant-collector` (+ `.pub`) | Ed25519 SSH key, forced command, no forwarding or PTY on `hv-app01` | the sweeper, as `larkspur@hv-app01` | none (the access grant) |

The keystore was generated once, with keytool from OpenJDK 21, by:

```sh
keytool -genkeypair -alias dispatch -keyalg RSA -keysize 2048 -sigalg SHA256withRSA \
  -validity 3650 -dname "CN=dispatch.harrowvale.test, O=Harrow & Vale Logistics" \
  -ext san=dns:dispatch.harrowvale.test \
  -keystore dispatch.jks -storetype JKS -storepass harrowvale -keypass harrowvale
```

Its certificate's SHA-256 fingerprint, as
`keytool -list -v -keystore hv-app01/dispatch.jks -storepass harrowvale` prints
it, is
`97:FB:08:8D:45:7B:68:18:ED:7D:BD:A7:06:6E:78:E3:AB:23:5B:AB:0A:23:BA:EF:BA:23:46:0B:21:C0:22:67`.
The H04 self-check (`checks/harrow-vale/H04-rsa-2048-keystore-certificate.sh`)
holds the same value: the sweeper is not given the keystore, so the check
proves the certificate Tomcat serves is this one.

The SSH keys were generated once, with OpenSSH, by
`ssh-keygen -t rsa -b 3072 -N '' -C 'hv-app01 host key (Harrow & Vale Logistics, throwaway)'`
and `ssh-keygen -t ed25519 -N '' -C 'grant-collector (Harrow & Vale Logistics, throwaway)'`.
`grants/` is mounted read-only into the sweeper at
`/workbench/grants/harrow-vale/`; git checks the private keys out with mode
0644, so the self-checks hand ssh a private 0600 copy (`grant_ssh` in
`checks/lib.sh`).

Do not regenerate them casually: a new key changes the product's finding IDs.
