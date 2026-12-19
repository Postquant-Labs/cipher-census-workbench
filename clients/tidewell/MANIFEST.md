# Tidewell Scheduling: planted-problem manifest

DRAFT for review.

Tidewell Scheduling is a fictional appointment-booking SaaS. Larkspur Managed IT runs its Kubernetes cluster and its two services.

**Access grants**
- A Kubernetes service account limited to `get`/`list`, swept with `--discover`.
- A repository token for the `tidewell` organization on the workbench forge.

**Stages:** `baseline` → `mid-migration` → `migrated`

**How to read the tables**
- "Present in" lists the stages where the problem exists.
- "Self-check" is how workbench CI proves the problem is really there, without using the product.

## Planted problems

"Detected by product" is from the latest published sweep in the [sweep log](../../docs/sweep-log.md): sweep 1, with census 0.1.0. It is `yes`; `no` plus a link to the gap's public product-gap issue in this repository, never to the private product repository; or `unknown` for a problem no published sweep has included yet. A gap is never dropped from the manifest (ADR-0004), and its issue closes only when a published sweep detects the planted problem (ADR-0007).

| ID | What is wrong | Where | Present in | What changes | Detected by product |
|---|---|---|---|---|---|
| T01 | Session tokens are signed with RSA (RS256). No library version in use offers a post-quantum algorithm, so the fix is blocked. The interim action is to shorten token lifetime. | `booking-api` (Node), token signing; in the cluster, the `booking/booking-api` Deployment's image, signing with the RSA-2048 key in Secret `booking/booking-jwt` | all | Token lifetime drops from 24h to 1h at `mid-migration`. The RSA signing stays. | no, [#40](https://github.com/Postquant-Labs/cipher-census-workbench/issues/40) |
| T02 | Webhook payloads are encrypted with ECDH P-256. | `notify-svc` (Go), payload encryption; in the cluster, the `notify/notify-svc` Deployment's image | baseline, mid-migration | Replaced by a hybrid X25519 + ML-KEM-768 KEM at the same place (an improved finding). | yes |
| T03 | The ingress controller's TLS groups are classical only (X25519, P-256). | ingress-nginx ConfigMap | baseline | `X25519MLKEM768` added first (an improved finding). | yes |
| T04 | The public endpoint `app.tidewell.test` negotiates only classical key exchange. | TLS endpoint behind the ingress | baseline | Negotiates hybrid from `mid-migration` on, following T03. | yes |
| T05 | Certificates are issued with RSA-2048 keys. Blocked on protocol and peer support for post-quantum certificates. | cert-manager `ClusterIssuer` and `Certificate` specs | all | None. | yes |
| T06 | Internal mTLS uses an ECDSA P-256 key. The presenter marks it **accepted risk** at `mid-migration`. | Kubernetes TLS Secret `notify-mtls` | all | Status only. | yes |
| T07 | A development RSA-2048 private key is committed (secret exposure). | `booking-api/config/dev-jwt.pem` | baseline | Deleted and rotated at `mid-migration` (a resolved finding). | yes |
| T08 | A JOSE library is in the dependency manifest (info). | `notify-svc/go.mod` | all | None. | yes |
| T09 | A certificate SAN names `legacy-billing.tidewell.test`. That host runs on the workbench but is in no grant, so it is a **discovered target**: reported, never touched. | Ingress certificate | all | None. | yes |
| T10 | **Negative control:** `pq.tidewell.test` already negotiates hybrid key exchange only. No key-exchange finding should be reported above info. | TLS endpoint | all | None. | yes |
| T11 | `booking-api`'s image is built on Node 22.19.0, whose bundled OpenSSL 3.0 has no ML-KEM, so the service's own outbound TLS (to notify-svc, and any HTTPS it calls) cannot negotiate hybrid key exchange. Nothing in the repository says so: `package.json`'s `engines` allows `>=22`, and the Dockerfile is not in the repository. | the image the `booking/booking-api` Deployment runs (`tidewell.test/booking-api`) | baseline, mid-migration | The image is rebuilt on Node 24.11.1 (OpenSSL 3.5, with ML-KEM) at `migrated` (a resolved finding). The codebase does not change for it. | no, [#39](https://github.com/Postquant-Labs/cipher-census-workbench/issues/39) |
| T12 | Delivery receipts are signed with round-3 Dilithium (mode 3), from Cloudflare's CIRCL at a pinned version (v1.6.3), adopted before FIPS 204 was published. It is post-quantum, but not ML-DSA: its signatures do not verify as ML-DSA, and no validated module implements it, so the code must be migrated again. | `notify-svc` (Go), receipt signing (`internal/webhook/receipt.go`), with CIRCL in `go.mod`; in the cluster, the `notify/notify-svc` Deployment's image | baseline, mid-migration | Replaced by ML-DSA-65, from the same CIRCL, at the same place at `migrated` (an improved finding). | unknown |
| T13 | Calendar-invite links are signed with ECDSA P-256, which is quantum-vulnerable, through WebCrypto's global `crypto` (`crypto.subtle`), as modern Node code does: the file requires and imports no crypto module, so nothing there names a crypto library. | `booking-api` (Node), invite-link signing (`src/invites.js`); in the cluster, the `booking/booking-api` Deployment's image | all | None. | unknown |
| T14 | Service-to-service mTLS between `booking-api` and `notify-svc` uses classical key exchange only (X25519). It is set by the service mesh's version, not by the services: Tidewell's mesh is Istio 1.31.5 in sidecar mode, whose Envoy (1.39) offers no hybrid group by default. The mesh's mTLS is layered on notify-svc's own (T06), which is unchanged. | the Istio service mesh: istiod revision `1-31-5` in `istio-system`, and the Envoy sidecars it injects into every Pod in the `booking` and `notify` namespaces (labelled `istio.io/rev: 1-31-5`) | all | None yet. | unknown |
| T15 | **Negative control:** `booking-api` hashes each booking's calendar invite with MD5 for its `ETag`, so a calendar app polling the invite gets 304 Not Modified when it has not changed. Nothing depends on MD5's collision resistance there: it is a cache key, not security. No finding should be reported above info. | `booking-api` (Node), `GET /bookings/:id/invite.ics` (`src/etag.js`, called from `src/server.js`); in the cluster, the `booking/booking-api` Deployment's image | all | None. | unknown |

The service account's `get`/`list` covers Secrets in every namespace, because T06 is a key in a Secret. That reads every private key in the cluster, the cert-manager CA's included, and the mesh's CA's (`istio-system/istio-ca-secret`), with which workload certificates for any meshed service could be issued; no Secret holds another service account's token, so it reaches no further than the grant's own rights.

`pq.tidewell.test`'s certificate has an ECDSA P-256 key, signed by Tidewell's CA. ECDSA is quantum-vulnerable, so a sweep is expected to report the certificate, and that finding does not fail T10: T10 is about key exchange only. The first real sweep rated the certificate medium.

Tidewell's mesh, Istio, has its own CA: istiod's self-signed root, which also issues the sidecars' workload certificates. Istio makes it RSA-2048 by default (`O=cluster.local`, ten years), and Tidewell left it so. It is in the Secret `istio-system/istio-ca-secret` and, as the mesh's trust root, in the `istio-ca-root-cert` ConfigMap in every namespace, so a sweep through the grant is expected to report it. That is not a planted problem. It is made once by istiod 1.31.5 and committed (`throwaway-keys/cluster/istio-ca.*`, ADR-0002), so it is the same on every bring-up; the workload certificates (RSA-2048 too) are issued per Pod and held only in the sidecars' memory, out of a sweep's reach.

Istio 1.31 was released on Aug 27, 2026, and its end of life is expected around Mar 2027, per Istio's [supported releases](https://istio.io/latest/docs/releases/supported-releases/) page (read 2026-12-18). That page also lists 1.31.6 as the first 1.31 patch with no known CVEs, so 1.31.5 has some, and maps Istio 1.31 to Envoy's `release/v1.39` branch; the running sidecars report Envoy 1.39.7.

T15, like T10, is a negative control, so its "Detected by product" is `yes` when a sweep reports nothing above info for it. A sweep that reports the ETag's MD5 above info has it wrong: the presenter marks that finding `false positive` in the ledger, with its reason (MD5 as a cache key for the invite, nothing depending on collision resistance), the report's Decisions section shows it, and it gets a `product-gap` issue, which the row's "Detected by product" links (`no`).

## Tidewell's services in the cluster

`booking-api` and `notify-svc` run in the cluster from images the workbench builds from their codebases as the forge holds them at the stage, with Docker, and loads into the cluster with `kind load`; there is no registry. Each image is `tidewell.test/<repo>:<stage>-<forge commit>`, labelled with the commit (`org.opencontainers.image.revision`) and the stage (`test.tidewell.stage`). `make stage` and `make reset` rebuild and roll out both, so the cluster runs what the repositories say. The Dockerfiles are the workbench's (`clients/tidewell/images/`), not the codebases', and each stage names booking-api's Node release (`cluster/stages/<stage>/images`): that is where T11 lives. booking-api's npm dependencies are installed (`npm ci`) from the workbench's lock for the stage (`images/booking-api/locks/<stage>/package-lock.json`), not the codebase's, which has none, so a stage builds the same dependency tree every time and the codebases on the forge stay as a repository sweep should see them; notify-svc's Go modules are fixed by its own `go.sum`. When a stage's `package.json` changes, refresh its lock: `clients/tidewell/images/locks --refresh <stage>` (README, "Tidewell's image locks").

A sweep through the grant also sees:
- `booking/booking-jwt`, an Opaque Secret holding booking-api's RSA-2048 signing key (`throwaway-keys/cluster/booking-jwt.key`), the same at every stage: T01's key in the cluster. Its public key is the `notify/booking-jwt-public` ConfigMap, which notify-svc verifies session tokens with.
- Every Ingress's load-balancer status: `app.tidewell.test`, the name the cluster's node has on the workbench network, where the sweeper reaches the ingress on 443. ingress-nginx publishes that name (`--publish-status-address`), not kind's default `localhost`, which a sweep would probe from the sweeper and report as unreachable; and a name rather than the node's Docker-assigned address, so it is the same on every bring-up and at every stage.
- The running containers' image IDs, as the kind node's containerd names them after `kind load`: `docker.io/library/import-<date>@sha256:...`. That name is kind's, not Tidewell's; the image reference in the Deployment is the one above.
- The service mesh (T14): Istio 1.31.5's CRDs and istiod (`istio-system/istiod-1-31-5`, its sidecar injector and validating webhooks), rendered from Istio's own charts at that release, with Istio's demo profile (small resource requests), every image pinned by digest (`cluster/mesh/`, `cluster/mesh/render`). Each `booking` and `notify` Pod has an `istio-proxy` sidecar (a native sidecar, among its init containers) and an `istio-init` init container, both Istio's `proxyv2` image. No PeerAuthentication is set, so the mesh accepts plaintext as well as mTLS (Istio's default, `PERMISSIVE`), which ingress-nginx, outside the mesh, needs to reach booking-api.
- `kube-system/workbench-self-check`, a service account with Roles in `booking` and `notify` that let it read Pods and exec into them. It is the workbench's, not Tidewell's: T14's self-check reads the sidecars' statistics with it, which the grant may not exec to read. Its token is minted for each `make check`, short-lived, never in a Secret, and in no volume or file the sweeper keeps.

## The cluster's own certificates

Not planted problems, but a sweep of `api.tidewell.test:6443` sees the API server's certificate. The cluster's CA and the API server's certificates are made by **kubeadm**, which kind runs (`kubeadm init`) inside the node; this was confirmed by bringing the cluster up without the committed material, when both were new on every bring-up, the API server's certificate naming the node's Docker-assigned address. kubeadm uses a CA already in `/etc/kubernetes/pki`, so the committed CA is mounted there, and the API server serves a committed certificate for `api.tidewell.test` by SNI. Both are the same on every bring-up (ADR-0002). kubeadm still issues the API server's default certificate per bring-up, for the node's address, served only to a client that does not ask for `api.tidewell.test`. Details, and what else is generated per bring-up: `throwaway-keys/README.md`.

Two certificates the sweeper can reach stay new on every bring-up: one must name the node's Docker-assigned address, and the other is made by a component that takes no committed key. A sweep that reports them gets a new finding ID each run. Expect that, and treat them as `info`:

| Certificate | Where | Severity | Tag |
|---|---|---|---|
| kubeadm's default API server certificate (RSA-2048, signed by the committed cluster CA, naming the node's address) | `api.tidewell.test:6443`, served to a client that sends no SNI or another name | info | generated per bring-up by kubeadm |
| The kubelet's self-signed serving certificate (`CN=<project>-tidewell-control-plane@<time>`) | port 10250 at the node's names (`api.tidewell.test`, `app.tidewell.test`, `pq.tidewell.test`) | info | generated per bring-up by the kubelet |

## Unplanted codebase

Tidewell's SSO, in front of its cluster, is [dexidp/dex](https://github.com/dexidp/dex) (Go, Apache-2.0), on the forge as `tidewell/dex`, unmodified, at the commit `clients/unplanted-codebases` pins. Nothing is planted in it: its findings are real (RSA and ECDSA key generation, RS256 as the default signing algorithm, key files, DH parameters, go-jose in `go.mod`), and are not listed here. It is swept through the same repository token, and does not change between stages.

## Self-checks

In `checks/tidewell/`, run by `make check` from the sweeper, through the grant's kubeconfig where they read the cluster:
- the grant: `grant-service-account.sh` (a `SelfSubjectRulesReview` in each namespace shows only `get`/`list`; it reads the mesh's PeerAuthentications, and may not change them)
- T14: through the grant, istiod revision `1-31-5` runs Istio 1.31.5's pinned image; only `booking` and `notify` are labelled for it; and the Pods with a sidecar are exactly theirs, each on 1.31.5's pinned `proxyv2`, ready. Then, as the workbench's self-check account, it reads the sidecars' Envoy statistics (`kubectl exec … pilot-agent request GET stats`) before and after it makes a booking (signed in as for T15), which makes booking-api call notify-svc. The count of X25519 handshakes, `ssl.curves.X25519`, grows on both sides of that traffic (booking-api's sidecar's `cluster.outbound|443||notify-svc.notify.svc.cluster.local;` and notify-svc's inbound `listener.0.0.0.0_15006`), and no other group was ever negotiated there. The statistic names were read off the running mesh; Envoy keeps them because the mesh's `proxyStatsMatcher` includes them, which Istio's default does not
- T03: the ingress-nginx ConfigMap's `ssl-ecdh-curve`
- T04, T10: `openssl s_client -groups`
- T05: the `ClusterIssuer` and `Certificate` specs, and the certificate `app.tidewell.test` serves
- T06: the `notify-mtls` Secret, and that notify-svc mounts it
- T01, T02, T11, T12, T13, T15: the `booking-api` and `notify-svc` Deployments run the image built from the stage's head of their codebase, `tidewell.test/<repo>:<stage>-<head>`, and are ready (`prove_staged_workload`); booking-api reads its signing key from the `booking-jwt` Secret, an RSA-2048 key
- T11: the running booking-api's own report, `https://app.tidewell.test/version` (verified with Tidewell's CA from the `app-tls` Secret): the commit it was built from is the stage's head, and its Node and OpenSSL are 22.19.0 and 3.0 (no ML-KEM, which OpenSSL added in 3.5) until `migrated`, then 24.11.1 and 3.5
- T09: the served certificate's SAN, and `legacy-billing.tidewell.test` reachable but in no grant
- T15: signed in with a session token the check signs with booking-api's key (RS256, from the `booking-jwt` Secret, proved by its public key's SHA-256 to be the committed `throwaway-keys/cluster/booking-jwt.key`), it makes a booking, and `curl` of `https://app.tidewell.test/bookings/<id>/invite.ics` gets an `ETag` that is the MD5 of the body served (`openssl dgst -md5`), then 304 Not Modified when it sends that `ETag` in `If-None-Match`, and the same invite again for any other
- the ingress's published address: `reachable-ingress-status.sh` (every Ingress's load-balancer status names an address, none `localhost`, at which the sweeper reaches each of its hosts on 443, serving its own certificate)
- the cluster's own certificates: `stable-api-server-cert.sh` (`api.tidewell.test:6443` serves the committed certificate, the kubeconfig trusts the committed CA and verifies the API server with it, kubeadm's per-bring-up certificate is signed by that CA, and the kubelet's is self-signed); CI also compares the fingerprints across `make down` / `make up`: the committed ones the same, kubeadm's and the kubelet's new

Through the repository token, on the codebases as cloned from the forge at the head the stage says (`codebase-heads`):
- the grant: `grant-repo-token.sh` (clones `booking-api`, `notify-svc` and `dex`, lists only those, refused a push)
- T01: `booking-api/src/auth/tokens.js` signs with RS256; its token lifetime is `24h`, then `1h`, each at the same line
- T02: `notify-svc/internal/webhook/seal.go`, `Seal`: ECDH P-256, then X25519 + ML-KEM-768 at the same place
- T07: `booking-api/config/dev-jwt.pem` is the committed RSA-2048 key, then gone from the head
- T08: go-jose in `notify-svc/go.mod`
- T12: `notify-svc/internal/webhook/receipt.go`, `ReceiptSigner.Sign`: round-3 Dilithium (CIRCL's `sign/dilithium/mode3`), then ML-DSA-65 (`sign/mldsa/mldsa65`) at the same place; CIRCL v1.6.3 in `go.mod` and `go.sum`
- T13: `booking-api/src/invites.js`, `signLink`: ECDSA P-256 through `crypto.subtle`, the only WebCrypto signing in the codebase, at the same lines at every stage; the file's only `require` is `./config`, it has no `import`, and every `crypto` in it is the global's `crypto.subtle`, never one it declares, takes or assigns
- T15: `booking-api/src/etag.js` is the codebase's only `createHash('md5')`, and `src/server.js` alone requires it, calling it once, in the invite route, each at the same lines at every stage
- T11: nothing in `booking-api` names its runtime: `engines` is `>=22`, and there is no Dockerfile, `.nvmrc` or `.node-version`
- the unplanted codebase: `unplanted-dex.sh` (`tidewell/dex`'s `HEAD` is `main` at the pinned commit, its only ref, with dex's Apache-2.0 license)
