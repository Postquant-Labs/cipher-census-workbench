# Throwaway keys: Quillfeather Florist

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
| `qf-web01/shop.quillfeather.test.key` | RSA-2048 private key | `qf-web01` nginx | Q03 |
| `qf-web01/shop.quillfeather.test.crt` | Self-signed certificate for `shop.quillfeather.test`, valid to 2036 | `qf-web01` nginx | Q03 |
| `qf-web01/ssh_host_ed25519_key` (+ `.pub`) | Ed25519 SSH host key | `qf-web01` sshd | none |
| `grants/grant-overprivileged` (+ `.pub`) | Ed25519 SSH key, no restrictions on `qf-web01` | the sweeper, as `larkspur@qf-web01` | Q01 |
| `grants/grant-minimal` (+ `.pub`) | Ed25519 SSH key, forced command, no forwarding or PTY on `qf-web01` | the sweeper, as `larkspur@qf-web01` | none (the fix for Q01) |
| `shop/order-links.key`, `shop/order-links.pub` | ECDSA P-256 private key (PKCS#8) and its public key, public key SHA-256 (DER) `36:6e:e2:aa:28:67:30:dc:8e:ab:d0:33:0f:1e:5f:1f:53:3c:fe:5d:da:e9:ea:de:d1:9f:f1:eb:b1:36:a4:48` | the `shop` codebase's order-status links, as `ORDER_LINK_KEY`; not in the codebase. Mounted read-only in the sweeper at `/workbench/client-keys/quillfeather/shop/`, where the Q09 self-check runs the shop's code with it and verifies the signature with `openssl` | Q09 |

Generated once, with OpenSSL 3.0, by:

```sh
openssl req -x509 -newkey rsa:2048 -noenc -sha256 -days 3650 \
  -keyout shop.quillfeather.test.key -out shop.quillfeather.test.crt \
  -subj "/O=Quillfeather Florist/CN=shop.quillfeather.test" \
  -addext "subjectAltName=DNS:shop.quillfeather.test"
```

The shop's link key was generated once, with OpenSSL 3.6, by:

```sh
openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256 -out order-links.key
openssl pkey -in order-links.key -pubout -out order-links.pub
```

The SSH keys were generated once, with OpenSSH, by
`ssh-keygen -t ed25519 -N '' -C '<name> (Quillfeather Florist, throwaway)'`.
`grants/` is mounted read-only into the sweeper at
`/workbench/grants/quillfeather/`; git checks the private keys out with mode
0644, so the self-checks hand ssh a private 0600 copy (`grant_ssh` in
`checks/lib.sh`).

Do not regenerate them casually: a new key changes the product's finding IDs.
