# Throwaway keys: the workbench's own

**These keys protect nothing.** They belong to the fictional service
provider's infrastructure on a public test workbench, they are published on
purpose, and nobody should trust them for anything outside the workbench.

They are committed so that every run of the workbench, on any machine, presents
the same keys and certificates, and the product's findings (whose IDs derive
from the public key or certificate) stay stable across runs (ADR-0002).
Directories named `throwaway-keys/` are allowlisted as a whole in
`.gitleaks.toml` and `.github/secret_scanning.yml`. A key anywhere else fails
`make lint`.

These are the workbench's own, not a fictional client's: no planted problem is
in them.

| Path | What | Used by | Planted problem |
|---|---|---|---|
| `workbench-ca.key`, `workbench-ca.crt` | ECDSA P-256 key and its self-signed CA certificate, "Larkspur Managed IT Workbench CA", valid to 2036, SHA-256 `CB:B6:70:B6:FF:99:12:FD:30:25:2C:14:D0:08:BC:54:70:7E:60:7F:88:4A:E9:7A:24:F8:D3:1B:8F:18:8F:F1` | the workbench CA: installed in the sweeper's and the forge's trust stores (`sweeper/Dockerfile`, `forge/Dockerfile`) | none |
| `forge/forge.larkspur.test.key`, `forge/forge.larkspur.test.crt` | ECDSA P-256 key and its certificate, signed by the workbench CA, for `forge.larkspur.test`, valid to 2036, SHA-256 `7E:3F:95:AB:70:32:C8:A3:A5:73:76:17:43:C3:47:BF:D4:77:60:E9:34:20:28:0F:28:58:C2:2D:69:AF:D6:4D` | the forge, which serves its repositories with it at `https://forge.larkspur.test` (HTTPS only; `compose.yaml`, `forge/Dockerfile`) | none |

`checks/forge/stable-forge-cert.sh` proves from the sweeper that the forge
serves the committed certificate, that it verifies for `forge.larkspur.test`
against the committed CA in the sweeper's trust store, and that nothing
answers plain HTTP.

The product's repository URL grant trusts it too: each sweep definition's
repository grant names it as its `ca_file:`
([cipher-census-rust#43](https://github.com/Postquant-Labs/cipher-census-rust/issues/43)),
and `make sweep` puts a copy beside the definitions in the sweeper, so the
product clones from the forge over HTTPS (README, "Sweeping with the
product").

Generated once, with OpenSSL 3.6, by:

```sh
openssl req -x509 -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc -sha256 -days 3650 \
  -keyout workbench-ca.key -out workbench-ca.crt \
  -subj "/O=Larkspur Managed IT/CN=Larkspur Managed IT Workbench CA" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign,digitalSignature"

cd forge
openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -keyout forge.larkspur.test.key -out forge.csr -subj "/O=Larkspur Managed IT/CN=forge.larkspur.test"
openssl x509 -req -in forge.csr -CA ../workbench-ca.crt -CAkey ../workbench-ca.key -sha256 -days 3650 \
  -out forge.larkspur.test.crt -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:forge.larkspur.test')
```

Do not regenerate them casually: a new key changes the product's finding IDs,
and the fingerprints in `checks/forge/stable-forge-cert.sh` and above.
