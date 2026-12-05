# Throwaway keys: Tidewell Scheduling

**These keys protect nothing.** They belong to a fictional client on a public
test workbench, they are published on purpose, and nobody should trust them for
anything.

They are committed so that every run of the workbench, on any machine, presents
the same keys and certificates, and the product's findings (whose IDs derive
from the public key or certificate) stay stable across runs and stages
(ADR-0002). Directories named `throwaway-keys/` are allowlisted as a whole in
`.gitleaks.toml` and `.github/secret_scanning.yml`. A key anywhere else fails
`make lint`.

`scripts/cluster` loads the `cluster/` files into the cluster as
`kubernetes.io/tls` Secrets when it brings the cluster up.

`booking-api/dev-jwt.pem` is committed to the `tidewell/booking-api` codebase
on the forge at baseline. Its deletion at `mid-migration`
(`codebase-stages/booking-api/mid-migration/`) is a patch made with `*.pem`
marked binary, so the key's text is not in the patch: git deletes the file
by its full index line.

| Path | What | Used by | Planted problem |
|---|---|---|---|
| `cluster/tidewell-ca.key`, `cluster/tidewell-ca.crt` | RSA-2048 key and its self-signed CA certificate, "Tidewell Scheduling Internal CA", valid to 2036 | Secret `cert-manager/tidewell-ca`, the `tidewell-ca` ClusterIssuer's CA | T05 (the issuer) |
| `cluster/app.tidewell.test.key`, `cluster/app.tidewell.test.crt` | RSA-2048 key and its certificate, signed by the CA, for `app.tidewell.test` and `legacy-billing.tidewell.test`, valid to 2036 | Secret `booking/app-tls`, which the `app-tls` Certificate keeps (see below); ingress-nginx serves it for `app.tidewell.test` | T05, T09 |
| `cluster/notify-mtls.key`, `cluster/notify-mtls.crt` | ECDSA P-256 key and its certificate, signed by the CA, for `notify-svc.notify.svc`, valid to 2036 | Secret `notify/notify-mtls`, mounted by notify-svc | T06 |
| `cluster/pq.tidewell.test.key`, `cluster/pq.tidewell.test.crt` | ECDSA P-256 key and its certificate, signed by the CA, for `pq.tidewell.test`, valid to 2036 | Secret `edge/pq-tls`, served by pq-edge | none (T10 is its key exchange) |
| `tw-billing01/legacy-billing.tidewell.test.key`, `tw-billing01/legacy-billing.tidewell.test.crt` | RSA-2048 key and its self-signed certificate for `legacy-billing.tidewell.test`, valid to 2036 | `tw-billing01` nginx | none (T09's discovered target) |
| `booking-api/dev-jwt.pem` | RSA-2048 private key (PKCS#8 PEM), public key SHA-256 `b0:ed:2f:68:c7:68:4b:ea:14:26:5b:bf:11:63:4d:48:da:4e:e4:95:a3:f2:4d:e0:04:77:6e:73:53:c3:87:ba` | the `booking-api` codebase's `config/dev-jwt.pem`, a symbolic link to it, which forge-seed commits as a file; deleted at `mid-migration` | T07 |

**The ingress certificate and cert-manager.** cert-manager issues
`app.tidewell.test`'s certificate (the `app-tls` Certificate in
`clients/tidewell/cluster/base/booking.yaml`). Left to itself it would issue a
new key and certificate on every bring-up, so `scripts/cluster` loads the
committed pair into `booking/app-tls` first, with the annotations cert-manager
puts on a Secret it issued. They match the Certificate's spec (RSA-2048, the
same DNS names, the same issuer, ten years), so cert-manager keeps them: the
Certificate is ready and no CertificateRequest is made. `scripts/cluster up`
fails if cert-manager issues anyway.

Generated once, with OpenSSL 3.5, by:

```sh
cd cluster
openssl req -x509 -newkey rsa:2048 -noenc -sha256 -days 3650 \
  -keyout tidewell-ca.key -out tidewell-ca.crt \
  -subj "/O=Tidewell Scheduling/CN=Tidewell Scheduling Internal CA" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,keyCertSign,cRLSign,digitalSignature"

# As cert-manager's CA issuer issues: no subject, the DNS names as a critical
# SAN, digital signature and key encipherment.
openssl req -new -newkey rsa:2048 -noenc -keyout app.tidewell.test.key -out app.csr -subj "/"
openssl x509 -req -in app.csr -CA tidewell-ca.crt -CAkey tidewell-ca.key -sha256 -days 3650 \
  -out app.tidewell.test.crt -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' \
    'keyUsage=critical,digitalSignature,keyEncipherment' \
    'subjectAltName=critical,DNS:app.tidewell.test,DNS:legacy-billing.tidewell.test')

openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -keyout notify-mtls.key -out notify.csr -subj "/O=Tidewell Scheduling/CN=notify-svc.notify.svc"
openssl x509 -req -in notify.csr -CA tidewell-ca.crt -CAkey tidewell-ca.key -sha256 -days 3650 \
  -out notify-mtls.crt -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth,clientAuth' \
    'subjectAltName=DNS:notify-svc.notify.svc,DNS:notify-svc.notify.svc.cluster.local')

openssl req -new -newkey ec -pkeyopt ec_paramgen_curve:P-256 -noenc \
  -keyout pq.tidewell.test.key -out pq.csr -subj "/O=Tidewell Scheduling/CN=pq.tidewell.test"
openssl x509 -req -in pq.csr -CA tidewell-ca.crt -CAkey tidewell-ca.key -sha256 -days 3650 \
  -out pq.tidewell.test.crt -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' 'keyUsage=critical,digitalSignature' \
    'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:pq.tidewell.test')

cd ../tw-billing01
openssl req -x509 -newkey rsa:2048 -noenc -sha256 -days 3650 \
  -keyout legacy-billing.tidewell.test.key -out legacy-billing.tidewell.test.crt \
  -subj "/O=Tidewell Scheduling/CN=legacy-billing.tidewell.test" \
  -addext "subjectAltName=DNS:legacy-billing.tidewell.test"

cd ../booking-api
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out dev-jwt.pem
```

The cluster's own keys (its Kubernetes CA, the API server's certificate,
ingress-nginx's admission webhook certificate) are generated by kind and the
controllers at bring-up, and are not planted problems. **This is an exception
to ADR-0002, not yet decided by an ADR:** the sweeper reaches the API server
at `api.tidewell.test:6443`, so a sweep that reports its certificate gets a
new finding ID on every bring-up. It is not simply committed because kubeadm
issues the API server's certificate for the node's Docker-assigned address,
which differs per run; committing the Kubernetes CA (mounted where kubeadm
looks for it) would steady the chain but not the leaf. The grant's
service-account token is issued at bring-up too, and is not committed: like a
repository token (ADR-0005), it is not swept and appears in no finding.

Do not regenerate them casually: a new key changes the product's finding IDs.
