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

"Detected by product" stays `unknown` until the first real sweep. After that it is `yes`, or `no` plus a link to the product issue for the gap. A gap is never dropped from the manifest.

| ID | What is wrong | Where | Present in | What changes | Detected by product |
|---|---|---|---|---|---|
| T01 | Session tokens are signed with RSA (RS256). No library version in use offers a post-quantum algorithm, so the fix is blocked. The interim action is to shorten token lifetime. | `booking-api` (Node), token signing | all | Token lifetime drops from 24h to 1h at `mid-migration`. The RSA signing stays. | unknown |
| T02 | Webhook payloads are encrypted with ECDH P-256. | `notify-svc` (Go), payload encryption | baseline, mid-migration | Replaced by a hybrid X25519 + ML-KEM-768 KEM at the same place (an improved finding). | unknown |
| T03 | The ingress controller's TLS groups are classical only (X25519, P-256). | ingress-nginx ConfigMap | baseline | `X25519MLKEM768` added first (an improved finding). | unknown |
| T04 | The public endpoint `app.tidewell.test` negotiates only classical key exchange. | TLS endpoint behind the ingress | baseline | Negotiates hybrid from `mid-migration` on, following T03. | unknown |
| T05 | Certificates are issued with RSA-2048 keys. Blocked on protocol and peer support for post-quantum certificates. | cert-manager `ClusterIssuer` and `Certificate` specs | all | None. | unknown |
| T06 | Internal mTLS uses an ECDSA P-256 key. The presenter marks it **accepted risk** at `mid-migration`. | Kubernetes TLS Secret `notify-mtls` | all | Status only. | unknown |
| T07 | A development RSA-2048 private key is committed (secret exposure). | `booking-api/config/dev-jwt.pem` | baseline | Deleted and rotated at `mid-migration` (a resolved finding). | unknown |
| T08 | A JOSE library is in the dependency manifest (info). | `notify-svc/go.mod` | all | None. | unknown |
| T09 | A certificate SAN names `legacy-billing.tidewell.test`. That host runs on the workbench but is in no grant, so it is a **discovered target**: reported, never touched. | Ingress certificate | all | None. | unknown |
| T10 | **Negative control:** `pq.tidewell.test` already negotiates hybrid key exchange only. No key-exchange finding should be reported above info. | TLS endpoint | all | None. | unknown |

The service account's `get`/`list` covers Secrets in every namespace, because T06 is a key in a Secret. That reads every private key in the cluster, the cert-manager CA's included; no Secret holds another service account's token, so it reaches no further than the grant's own rights.

`pq.tidewell.test`'s certificate has an ECDSA P-256 key, signed by Tidewell's CA. ECDSA is quantum-vulnerable, so a sweep is expected to report the certificate, and that finding does not fail T10: T10 is about key exchange only. The first real sweep rated the certificate medium.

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
- the grant: `grant-service-account.sh` (a `SelfSubjectRulesReview` in each namespace shows only `get`/`list`)
- T03: the ingress-nginx ConfigMap's `ssl-ecdh-curve`
- T04, T10: `openssl s_client -groups`
- T05: the `ClusterIssuer` and `Certificate` specs, and the certificate `app.tidewell.test` serves
- T06: the `notify-mtls` Secret
- T09: the served certificate's SAN, and `legacy-billing.tidewell.test` reachable but in no grant
- the cluster's own certificates: `stable-api-server-cert.sh` (`api.tidewell.test:6443` serves the committed certificate, the kubeconfig trusts the committed CA and verifies the API server with it, kubeadm's per-bring-up certificate is signed by that CA, and the kubelet's is self-signed); CI also compares the fingerprints across `make down` / `make up`: the committed ones the same, kubeadm's and the kubelet's new

Through the repository token, on the codebases as cloned from the forge at the head the stage says (`codebase-heads`):
- the grant: `grant-repo-token.sh` (clones `booking-api`, `notify-svc` and `dex`, lists only those, refused a push)
- T01: `booking-api/src/auth/tokens.js` signs with RS256; its token lifetime is `24h`, then `1h`, each at the same line
- T02: `notify-svc/internal/webhook/seal.go`, `Seal`: ECDH P-256, then X25519 + ML-KEM-768 at the same place
- T07: `booking-api/config/dev-jwt.pem` is the committed RSA-2048 key, then gone from the head
- T08: go-jose in `notify-svc/go.mod`
- the unplanted codebase: `unplanted-dex.sh` (`tidewell/dex`'s `HEAD` is `main` at the pinned commit, its only ref, with dex's Apache-2.0 license)
