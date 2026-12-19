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
`kubernetes.io/tls` Secrets when it brings the cluster up (`booking-jwt` as
an Opaque Secret and a ConfigMap, having no certificate, and `istio-ca` as
the `istio.io/ca-root` Secret istiod keeps its CA in), except the
cluster's own CA and the API server's certificate, which
`clients/tidewell/cluster/kind.yaml` mounts into the node (see "The API
server's certificate" below).

`booking-api/dev-jwt.pem` is committed to the `tidewell/booking-api` codebase
on the forge at baseline. Its deletion at `mid-migration`
(`codebase-stages/booking-api/mid-migration/`) is a patch made with `*.pem`
marked binary, so the key's text is not in the patch: git deletes the file
by its full index line.

| Path | What | Used by | Planted problem |
|---|---|---|---|
| `cluster/kubernetes-ca.key`, `cluster/kubernetes-ca.crt` | RSA-2048 key and its self-signed CA certificate, `CN=kubernetes` (as kubeadm makes it), valid to 2036, SHA-256 `46:32:FC:0B:80:B3:DE:C2:50:BC:42:D7:17:FB:43:33:BF:6B:51:A0:ED:1A:7A:F1:0E:87:45:49:F8:7F:E6:16` | the cluster's CA: mounted at `/etc/kubernetes/pki/ca.{crt,key}` in the node, where kubeadm uses it; the grant's kubeconfig trusts it | none (the cluster's own) |
| `cluster/api.tidewell.test.key`, `cluster/api.tidewell.test.crt` | RSA-2048 key and its certificate, `CN=kube-apiserver`, signed by the cluster's CA, for `api.tidewell.test`, valid to 2036, SHA-256 `17:AA:92:AA:4B:52:B4:78:39:B0:6C:65:7B:74:0A:E5:79:99:DB:69:4F:F1:08:8E:F3:6C:30:18:9E:78:5E:88` | the API server, which serves it to a client asking for `api.tidewell.test` by SNI (`--tls-sni-cert-key`), as the sweeper does | none (the cluster's own) |
| `cluster/tidewell-ca.key`, `cluster/tidewell-ca.crt` | RSA-2048 key and its self-signed CA certificate, "Tidewell Scheduling Internal CA", valid to 2036 | Secret `cert-manager/tidewell-ca`, the `tidewell-ca` ClusterIssuer's CA | T05 (the issuer) |
| `cluster/app.tidewell.test.key`, `cluster/app.tidewell.test.crt` | RSA-2048 key and its certificate, signed by the CA, for `app.tidewell.test` and `legacy-billing.tidewell.test`, valid to 2036 | Secret `booking/app-tls`, which the `app-tls` Certificate keeps (see below); ingress-nginx serves it for `app.tidewell.test` | T05, T09 |
| `cluster/notify-mtls.key`, `cluster/notify-mtls.crt` | ECDSA P-256 key and its certificate, signed by the CA, for `notify-svc.notify.svc`, valid to 2036 | Secret `notify/notify-mtls`, mounted by notify-svc | T06 |
| `cluster/booking-jwt.key`, `cluster/booking-jwt.pub` | RSA-2048 private key (PKCS#8 PEM) and its public key (SPKI PEM), public key SHA-256 `a6:0e:09:36:9b:5a:7e:f4:a1:49:dc:b2:73:8e:b8:97:d5:89:c7:be:ab:de:df:2b:10:b4:07:f7:59:2d:85:3a` | Opaque Secret `booking/booking-jwt` (`private.pem`), which booking-api signs session tokens with; the public key is ConfigMap `notify/booking-jwt-public`, which notify-svc verifies them with | T01 (its key in the cluster) |
| `cluster/pq.tidewell.test.key`, `cluster/pq.tidewell.test.crt` | ECDSA P-256 key and its certificate, signed by the CA, for `pq.tidewell.test`, valid to 2036 | Secret `edge/pq-tls`, served by pq-edge | none (T10 is its key exchange) |
| `cluster/istio-ca.key`, `cluster/istio-ca.crt` | RSA-2048 key (PKCS#1 PEM) and its self-signed CA certificate, `O=cluster.local`, valid to 2036, SHA-256 `00:6C:C5:F4:A2:D5:5B:A9:45:CF:0E:07:F3:0B:D9:C1:3E:3A:40:C5:DD:AE:AC:4B:E9:D7:C9:95:08:DA:81:31`, made by istiod 1.31.5 itself (see below) | the service mesh's CA: Secret `istio-system/istio-ca-secret`, which istiod signs the sidecars' workload certificates with; istiod publishes the certificate as the `istio-ca-root-cert` ConfigMap in every namespace | none (Istio's default CA, noted in the manifest; T14 is the mesh's key exchange) |
| `tw-billing01/legacy-billing.tidewell.test.key`, `tw-billing01/legacy-billing.tidewell.test.crt` | RSA-2048 key and its self-signed certificate for `legacy-billing.tidewell.test`, valid to 2036 | `tw-billing01` nginx | none (T09's discovered target) |
| `booking-api/dev-jwt.pem` | RSA-2048 private key (PKCS#8 PEM), public key SHA-256 `b0:ed:2f:68:c7:68:4b:ea:14:26:5b:bf:11:63:4d:48:da:4e:e4:95:a3:f2:4d:e0:04:77:6e:73:53:c3:87:ba` | the `booking-api` codebase's `config/dev-jwt.pem`, a symbolic link to it, which forge-seed commits as a file; deleted at `mid-migration` | T07 |
| `ops/delivery-export.key`, `ops/delivery-export.pub` | X25519 private key (PKCS#8 PEM) and its public key (SPKI PEM), public key SHA-256 (DER) `44:b7:0a:d8:ff:5e:0a:13:fe:77:7d:6f:1e:17:ab:b1:41:37:8f:b3:08:2d:3d:6a:fe:b0:59:a1:b1:6c:b2:fe` | Tidewell's operations team's delivery-log export key. Its public half, raw and base64, is `OpsRecipient` in the `notify-svc` codebase (`internal/export/seal.go`), which notify-svc seals exports to; the private key is in neither the codebase nor the cluster. Mounted read-only in the sweeper at `/workbench/client-keys/tidewell/ops/`, where the T17 self-check opens an export the running notify-svc sealed, with `openssl` | T17 |
| `sms-sender/sms-jobs.key`, `sms-sender/sms-jobs.pub` | MLKEM768-X25519 (X-Wing, draft-ietf-hpke-pq) private key, its 32-byte seed, base64, and its public key, ML-KEM-768's encapsulation key (1184 bytes) then X25519's (32), base64; public key SHA-256 (raw) `66:ad:ba:cb:a4:ca:e5:ab:7d:a1:e7:e8:cb:aa:e5:2d:8c:37:bd:c9:b9:6c:2c:fd:3d:80:58:31:1f:46:53:1c` | Tidewell's SMS sender worker's key. Its public half is `SenderWorker` in the `notify-svc` codebase (`internal/sms/seal.go`), which notify-svc seals SMS jobs to with HPKE; the private key is in neither the codebase nor the cluster. Mounted read-only in the sweeper at `/workbench/client-keys/tidewell/sms-sender/`, where the T18 self-check opens a job the running notify-svc sealed, with `openssl` | T18 (a negative control) |

**The ingress certificate and cert-manager.** cert-manager issues
`app.tidewell.test`'s certificate (the `app-tls` Certificate in
`clients/tidewell/cluster/base/booking.yaml`). Left to itself it would issue a
new key and certificate on every bring-up, so `scripts/cluster` loads the
committed pair into `booking/app-tls` first, with the annotations cert-manager
puts on a Secret it issued. They match the Certificate's spec (RSA-2048, the
same DNS names, the same issuer, ten years), so cert-manager keeps them: the
Certificate is ready and no CertificateRequest is made. `scripts/cluster up`
fails if cert-manager issues anyway.

Generated once, with OpenSSL 3.5 (`ops/` and `sms-sender/`, with OpenSSL 3.6), by:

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

# The cluster's CA, as kubeadm makes one, and the API server's certificate
# for api.tidewell.test, as kubeadm issues one, but naming only that.
openssl req -x509 -newkey rsa:2048 -noenc -sha256 -days 3650 \
  -keyout kubernetes-ca.key -out kubernetes-ca.crt -subj "/CN=kubernetes" \
  -addext "basicConstraints=critical,CA:TRUE" \
  -addext "keyUsage=critical,digitalSignature,keyEncipherment,keyCertSign"
openssl req -new -newkey rsa:2048 -noenc -keyout api.tidewell.test.key -out api.csr -subj "/CN=kube-apiserver"
openssl x509 -req -in api.csr -CA kubernetes-ca.crt -CAkey kubernetes-ca.key -sha256 -days 3650 \
  -out api.tidewell.test.crt -extfile <(printf '%s\n' \
    'basicConstraints=critical,CA:FALSE' \
    'keyUsage=critical,digitalSignature,keyEncipherment' \
    'extendedKeyUsage=serverAuth' 'subjectAltName=DNS:api.tidewell.test')

openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out booking-jwt.key
openssl pkey -in booking-jwt.key -pubout -out booking-jwt.pub

cd ../tw-billing01
openssl req -x509 -newkey rsa:2048 -noenc -sha256 -days 3650 \
  -keyout legacy-billing.tidewell.test.key -out legacy-billing.tidewell.test.crt \
  -subj "/O=Tidewell Scheduling/CN=legacy-billing.tidewell.test" \
  -addext "subjectAltName=DNS:legacy-billing.tidewell.test"

cd ../booking-api
openssl genpkey -algorithm RSA -pkeyopt rsa_keygen_bits:2048 -out dev-jwt.pem

cd ../ops
openssl genpkey -algorithm X25519 -out delivery-export.key
openssl pkey -in delivery-export.key -pubout -out delivery-export.pub
# notify-svc's OpsRecipient: the raw public key, base64.
openssl pkey -in delivery-export.key -pubout -outform DER | tail -c 32 | base64

cd ../sms-sender
openssl rand 32 | base64 >sms-jobs.key
# The public key, as X-Wing derives it from the seed (Go's crypto/hpke makes
# the same): SHAKE256 expands the seed into ML-KEM-768's seed (d || z, 64
# bytes) and X25519's private key (32 bytes). notify-svc's SenderWorker is
# this file's text.
x=$(base64 -d <sms-jobs.key | openssl dgst -shake256 -xoflen 96 -binary | xxd -p | tr -d '\n')
openssl genpkey -algorithm ML-KEM-768 -pkeyopt hexseed:"${x:0:128}" -out /tmp/mlkem.pem
printf '302e020100300506032b656e04220420%s' "${x:128:64}" | xxd -r -p \
  | openssl pkey -inform DER -out /tmp/x25519.pem
{ openssl pkey -in /tmp/mlkem.pem -pubout -outform DER | tail -c 1184
  openssl pkey -in /tmp/x25519.pem -pubout -outform DER | tail -c 32; } | base64 | tr -d '\n' >sms-jobs.pub
echo >>sms-jobs.pub
rm /tmp/mlkem.pem /tmp/x25519.pem
```

**The API server's certificate.** The sweeper reaches the API server at
`api.tidewell.test:6443`, so a sweep sees its certificate, and the product's
finding ID for it must not change between bring-ups. The certificate and the
cluster's CA are made by **kubeadm**, which kind runs (`kubeadm init`) inside
the node: kubeadm writes the cluster's PKI to `/etc/kubernetes/pki`, and kind
only passes it a configuration (`/kind/kubeadm.conf` in the node). Confirmed
by bringing the cluster up without the mounts below: the node's
`/etc/kubernetes/pki/ca.crt` and `apiserver.crt` were new on every bring-up,
and `apiserver.crt` names the node's Docker-assigned address (such as
`172.21.0.2`) and its node name (`<project>-tidewell-control-plane`), both of
which differ per run or per copy of the workbench.

kubeadm uses a CA it finds in `/etc/kubernetes/pki` instead of making one,
and a leaf certificate it finds there only if that names the node's address
and node name (it checks). So `clients/tidewell/cluster/kind.yaml`:

- mounts `kubernetes-ca.crt` and `kubernetes-ca.key` at
  `/etc/kubernetes/pki/ca.crt` and `ca.key` before `kubeadm init`, so the
  cluster's CA, which the grant's kubeconfig trusts, is the committed one;
- mounts `api.tidewell.test.crt` and `.key` at
  `/etc/kubernetes/pki/tidewell/`, and passes the API server
  `--tls-sni-cert-key` for them, for `api.tidewell.test`: a client asking for
  that name by SNI, as the sweeper and `kubectl` do, is served the committed
  certificate.

kubeadm still issues the API server's **default** certificate on every
bring-up, now signed by the committed CA; the API server serves it to a
client that sends no SNI or another name (the node's own components, which
reach it by the node's address or name, and kind's loopback publish).
`scripts/cluster up` fails if the node's CA is not the committed one (a node
created before these mounts), and `checks/tidewell/stable-api-server-cert.sh`
proves what the sweeper sees; CI also compares its fingerprint across a
`make down` / `make up` cycle. The two per-bring-up certificates the sweeper
can reach (kubeadm's default one, and the kubelet's below) are listed in
`MANIFEST.md` as expected `info`.

**The mesh's CA.** istiod, Istio's control plane, makes itself a
self-signed CA when it first starts (RSA-2048, `O=cluster.local`, ten
years), keeps it in the Secret `istio-system/istio-ca-secret`, and publishes
its certificate in the `istio-ca-root-cert` ConfigMap of every namespace,
where the grant reads it. Left to itself it would make a new one on every
bring-up. It uses one it finds in that Secret instead, so
`scripts/cluster` (`mesh`) loads the committed `istio-ca.*` there before it
starts any istiod revision, and `scripts/cluster up` fails if the root istiod
publishes is not the committed one. Every revision reads the same Secret, so
istiod 1.32.1, installed beside 1.31.5 at `mid-migration` and alone at
`migrated`, issues under the same root. They are not made with OpenSSL:
istiod 1.31.5 made them, on the workbench's first bring-up with the mesh
(2026-12-19 UTC), and they were copied out of the Secret byte for byte
(`ca-cert.pem` and `ca-key.pem`; its `root-cert.pem` is the same certificate). The workload
certificates istiod issues the sidecars are new per Pod, and stay in the
sidecars' memory.

Still generated by kubeadm and the controllers on every bring-up, and not
committed: kubeadm's default API server certificate (above), the API
server's kubelet and etcd client certificates, the front-proxy CA and its
client certificate, the etcd CA and etcd's server, peer and health-check
certificates (etcd listens only on the node's own network, not the
workbench's), the service-account signing key (`sa.key`), the client
certificates in the node's kubeconfigs, the kubelet's self-signed serving
certificate (port 10250, on every address the node has, so reachable from
the sweeper at the node's names), and ingress-nginx's and cert-manager's
webhook certificates (in-cluster only). None is a planted problem. The
grant's service-account token is issued at bring-up too, and is not
committed: like a repository token (ADR-0005), it is not swept and appears
in no finding.

Do not regenerate them casually: a new key changes the product's finding IDs.
