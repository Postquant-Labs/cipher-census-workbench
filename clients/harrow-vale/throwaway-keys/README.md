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
| `hv-mail01/ssh_host_rsa_key` (+ `.pub`) | RSA-3072 SSH host key, the host's only one | `hv-mail01` sshd | H02 |
| `hv-mail01/dh1024.pem` | 1024-bit finite-field DH parameters | `hv-mail01` Postfix, at `baseline` and `mid-migration` (`/etc/postfix/dh1024.pem`) | H05 |
| `hv-mail01/smtpd.key`, `hv-mail01/smtpd.crt` | RSA-2048 key and its self-signed certificate for `mail.harrowvale.test` (and `hv-mail01`), valid to 2036 | `hv-mail01` Postfix, for STARTTLS | none; RSA because TLS 1.2's DHE suites, through which H05 shows, all authenticate with RSA |
| `hv-customs01/ssh_host_rsa_key` (+ `.pub`) | RSA-3072 SSH host key, the host's only one | `hv-customs01` sshd | none |
| `hv-customs01/customs.harrowvale.test.key`, `hv-customs01/customs.harrowvale.test.crt` | ECDSA P-256 key and its self-signed certificate for `customs.harrowvale.test` (and `hv-customs01`), valid to 2036 | `hv-customs01` nginx | none; the endpoint through which H13 shows |
| `hv-ftp01/ssh_host_ed25519_key` (+ `.pub`) | Ed25519 SSH host key, the host's only one, fingerprint `SHA256:HE8raoH7zn2D0zbz+q1K0eorj0r/6I/+7KBxziLjqLM` | `hv-ftp01` sshd; its public key is the entry in `hv-app01`'s `/etc/ssh/ssh_known_hosts` | none (H10's discovered target) |
| `portal/client-auth.pfx` | PKCS#12, password `hv-portal-2019` (in the portal's `appsettings.json`), holding an RSA-2048 key and its self-signed client-auth certificate for `portal.harrowvale.test`, valid to 2036 | the `portal` codebase on the forge, as `certs/client-auth.pfx`, at `baseline` and `mid-migration` | H08 |
| `tallowquill/print-agent.jks` | JKS keystore, password `tallowquill`, holding one entry, `print-agent`: an RSA-2048 key and its certificate for `hv-app01.agents.tallowquill.test`, issued by `Tallowquill Agent CA` (RSA-2048, self-signed, in the entry's chain), both valid to 2036. Tallowquill Labelware is a fictional vendor | `hv-app01`, at `/opt/tallowquill/print-agent/conf/print-agent.jks`; mounted read-only in the sweeper for the H12 self-check | H12 |
| `grants/grant-collector` (+ `.pub`) | Ed25519 SSH key, forced command, no forwarding or PTY on `hv-app01`, `hv-mail01` and `hv-customs01` | the sweeper, as `larkspur@hv-app01`, `larkspur@hv-mail01` and `larkspur@hv-customs01` | none (the access grant) |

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

The Tallowquill print agent's keystore stands in for one a vendor's installer
ships: the vendor's CA, not the client, made its certificate. It was generated
once, with OpenSSL 3.6 and keytool from OpenJDK 17, by:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -keyout ca.key -out ca.crt -days 3650 -sha256 \
  -subj "/CN=Tallowquill Agent CA/O=Tallowquill Labelware" \
  -addext "basicConstraints=critical,CA:TRUE" -addext "keyUsage=critical,keyCertSign,cRLSign"
openssl req -newkey rsa:2048 -nodes -keyout agent.key -out agent.csr \
  -subj "/CN=hv-app01.agents.tallowquill.test/O=Tallowquill Labelware"
printf '%s\n' 'basicConstraints=critical,CA:FALSE' \
  'keyUsage=critical,digitalSignature,keyEncipherment' \
  'extendedKeyUsage=clientAuth,serverAuth' \
  'subjectAltName=DNS:hv-app01.agents.tallowquill.test' > agent.ext
openssl x509 -req -in agent.csr -CA ca.crt -CAkey ca.key -set_serial 0x1001 -days 3650 -sha256 \
  -extfile agent.ext -out agent.crt
openssl pkcs12 -export -inkey agent.key -in agent.crt -certfile ca.crt -name print-agent \
  -passout pass:tallowquill -out agent.p12
keytool -importkeystore -srckeystore agent.p12 -srcstoretype PKCS12 -srcstorepass tallowquill \
  -destkeystore print-agent.jks -deststoretype JKS -deststorepass tallowquill -destkeypass tallowquill
```

(every other file was then discarded, the vendor CA's key with them: the
client never had it). As `keytool -list -v -keystore tallowquill/print-agent.jks`
prints them, the entry's certificate's SHA-256 fingerprint is
`96:45:3C:20:3A:BA:EB:AB:5A:8A:6B:26:BA:D4:B2:79:8E:94:C6:41:33:16:13:41:71:85:5D:87:C2:E0:6F:D0`
and the CA's is
`9C:13:24:93:29:37:54:C9:59:B8:7D:2A:BA:98:78:F9:37:FE:9B:1B:3C:11:6A:3B:4A:E5:D6:88:8C:58:22:00`.
The file's own SHA-256,
`a1fa07ccfd58cbb62802bbe985e973d043f78e2e1d47af9c53c4596b325ae671`, is held
by `hosts/hv-app01/healthcheck`, which proves `hv-app01`'s copy is this file;
the H12 self-check (`checks/harrow-vale/H12-vendor-agent-keystore.sh`) holds
all three: change them together.

The SSH keys were generated once, with OpenSSH, by
`ssh-keygen -t rsa -b 3072 -N '' -C '<host> host key (Harrow & Vale Logistics, throwaway)'`
(`hv-app01`, `hv-mail01`, `hv-customs01`),
`ssh-keygen -t ed25519 -N '' -C 'hv-ftp01 host key (Harrow & Vale Logistics, throwaway)'`
and `ssh-keygen -t ed25519 -N '' -C 'grant-collector (Harrow & Vale Logistics, throwaway)'`.
`hv-ftp01`'s fingerprint is also held by `hosts/hv-app01/healthcheck` and the
H10 self-check, and its public key is in `hosts/hv-app01/ssh_known_hosts`: change
all of them together.

`hv-mail01`'s DH parameters and STARTTLS certificate were generated once, with
OpenSSL 3.5, by:

```sh
openssl dhparam -out dh1024.pem 1024
openssl req -x509 -newkey rsa:2048 -nodes -keyout smtpd.key -out smtpd.crt -days 3650 -sha256 \
  -subj "/CN=mail.harrowvale.test/O=Harrow & Vale Logistics" \
  -addext "subjectAltName=DNS:mail.harrowvale.test,DNS:hv-mail01"
```

`hv-customs01`'s certificate was generated once, with OpenSSL 3.5, by:

```sh
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -nodes \
  -keyout customs.harrowvale.test.key -out customs.harrowvale.test.crt -days 3650 -sha256 \
  -subj "/CN=customs.harrowvale.test/O=Harrow & Vale Logistics" \
  -addext "subjectAltName=DNS:customs.harrowvale.test,DNS:hv-customs01"
```

The portal's client-auth PKCS#12 file was generated once, with OpenSSL 3.5,
by:

```sh
openssl req -x509 -newkey rsa:2048 -nodes -keyout client-auth.key -out client-auth.crt -days 3650 -sha256 \
  -subj "/CN=portal.harrowvale.test/O=Harrow & Vale Logistics" \
  -addext "extendedKeyUsage=clientAuth" -addext "keyUsage=critical,digitalSignature"
openssl pkcs12 -export -inkey client-auth.key -in client-auth.crt -name portal-client-auth \
  -passout pass:hv-portal-2019 -out client-auth.pfx
```

(the key and certificate files were then discarded). Its certificate's
SHA-256 fingerprint is
`0F:0F:5C:F3:D9:C3:3F:FF:F2:53:37:9B:E5:6B:B1:24:62:46:17:7F:98:EF:B5:AB:9A:AD:3F:2A:05:A6:A1:2F`,
held also by the H08 self-check. The H08 planted problem is the file being
committed in the portal codebase, so the codebase holds a symbolic link,
`codebases/portal/certs/client-auth.pfx`, to it here: the bytes live under
this allowlisted directory, and forge-seed follows the link and commits the
file at the path the manifest names. The `migrated` stage's commit deletes
it; its patch (`codebase-stages/portal/migrated/`) is made with
`--no-binary`, so the key's bytes are nowhere else in this repository.

`grants/` is mounted read-only into the sweeper at
`/workbench/grants/harrow-vale/`; git checks the private keys out with mode
0644, so the self-checks hand ssh a private 0600 copy (`grant_ssh` in
`checks/lib.sh`).

Do not regenerate them casually: a new key changes the product's finding IDs.
