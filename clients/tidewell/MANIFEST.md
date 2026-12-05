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
| T10 | **Negative control:** `pq.tidewell.test` already negotiates hybrid key exchange only. Nothing should be reported above info. | TLS endpoint | all | None. | unknown |

## Self-checks

To be written with the bring-up tooling. One check per row, for example:
- T04 and T10: `openssl s_client -groups`
- T05: `kubectl get certificate -o yaml`
- T07: the file exists at that stage's commit.
