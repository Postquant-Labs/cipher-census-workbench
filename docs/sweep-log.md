# Sweep log

Every published sweep of the workbench with the licensed product, gaps included (ADR-0004, ADR-0007). A score counts the planted problems a sweep detected out of those the client's planted-problem manifest says are present at that stage. Each manifest's "Detected by product" column is from the latest sweep here, and every `no` links its product-gap issue.

**Rows are append-only.** A sweep's row is never edited once published. A later sweep adds a new row, even when it only re-checks a gap.

Anything in an unplanted codebase that looks like a real vulnerability is never described here: a row says only that a finding was withheld under ADR-0008, until the project fixes it or 90 days pass.

From sweep 2 on, each client's unplanted codebase is swept separately from its own estate (ADR-0010). Its findings are summarised here, under each sweep's "Unplanted codebases (not scored)", and are not in the published reports.

Only counts and detection values are published here. The reports themselves stay out of the repository until the product can render a public excerpt (ADR-0003).

| Sweep | Date (UTC) | Product | Workbench commit | Quillfeather | Harrow & Vale | Tidewell | Product gaps |
|---|---|---|---|---|---|---|---|
| 1 | 2026-12-15 | census 0.1.0 | [`76d4e2d`](https://github.com/Postquant-Labs/cipher-census-workbench/commit/76d4e2d66cd9abcdeb3aedc4edf1d9d7bccc14bc) | baseline 5/5 | baseline 10/10 · mid-migration 7/7 · migrated 5/5 | baseline 9/11 · mid-migration 6/8 · migrated 5/6 | T01: [#40](https://github.com/Postquant-Labs/cipher-census-workbench/issues/40) · T11: [#39](https://github.com/Postquant-Labs/cipher-census-workbench/issues/39) |

## Sweep 1

Swept with census 0.1.0, the first release: its `aarch64` Linux musl build, as released, its SHA-256 matching the release's `SHA256SUMS`. Swept on workbench commit `76d4e2d`, from a fresh ledger: Quillfeather at its one stage, then Harrow & Vale and Tidewell each through `baseline`, `mid-migration` and `migrated` with `make sweep`, in that order. The workbench was brought up with the same census as every SSH grant's collector (`make up CENSUS_BIN=<path>`).

**Quillfeather Florist, baseline: 5/5.** The over-privileged SSH grant was refused, and the product printed the minimal `authorized_keys` line (Q01). The minimal grant then swept.

**Harrow & Vale Logistics: 10/10, 7/7, 5/5.** Each stage change the manifest describes showed in the sweep that followed it:
- H01: `mlkem768x25519-sha256` was reported as hybrid on both hosts from `mid-migration`.
- H03: the Tomcat connector's TLS 1.0 and 1.1 findings were gone at `mid-migration`.
- H06: the EDI signature moved from RSA-SHA1 to RSA at `mid-migration`.
- H05 and H08: both were gone at `migrated`.

H10's `hv-ftp01` was listed as a discovered target at every stage.

**Tidewell Scheduling: 9/11, 6/8, 5/6.**
- T03, T04 and T02 moved to hybrid key exchange at the stages the manifest gives.
- T07 was gone at `mid-migration`.
- T09's `legacy-billing.tidewell.test` was a discovered target at every stage.
- T10, the negative control: `pq.tidewell.test`'s key exchange (X25519MLKEM768) was reported at info only.
- Gap: T11, booking-api's runtime (Node 22.19.0, with OpenSSL 3.0 and no ML-KEM), was not reported at any stage, and nothing changed when the image moved to Node 24.11.1 at `migrated` ([#39](https://github.com/Postquant-Labs/cipher-census-workbench/issues/39)).
- Gap: T01 was found only in `booking-api`'s code (RS256). Its RSA-2048 signing key in the cluster, the Opaque Secret `booking/booking-jwt`, was not reported at any stage, so T01 counts as missed at every stage ([#40](https://github.com/Postquant-Labs/cipher-census-workbench/issues/40)).
- T06 was not marked accepted risk at `mid-migration` for this sweep. That is a ledger status, and does not change what was detected.

**Unplanted codebases** (not scored):
- `harrow-vale/node-oidc-provider`: 64 findings at every stage. Ed25519, RSA, EC and ECDSA P-256 keys and signatures, and JOSE algorithms (RS256, PS256, ES256, RSA-OAEP, ECDH-ES). No finding was reported for its ML-DSA code, the post-quantum negative control.
- `tidewell/dex`: 73 findings at every stage. RSA key generation and use, RS256 and ES256 signing, ECDSA keys, ECDH P-256 and DH.
