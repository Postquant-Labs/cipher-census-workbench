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

Generated once, with OpenSSL 3.0, by:

```sh
openssl req -x509 -newkey rsa:2048 -noenc -sha256 -days 3650 \
  -keyout shop.quillfeather.test.key -out shop.quillfeather.test.crt \
  -subj "/O=Quillfeather Florist/CN=shop.quillfeather.test" \
  -addext "subjectAltName=DNS:shop.quillfeather.test"
```

Do not regenerate them casually: a new key changes the product's finding IDs.
