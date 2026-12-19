# Workbench design

Decisions from the design session on 2026-12-04. Terms are defined in `GLOSSARY.md`. Decisions that are hard to reverse have ADRs in `docs/adr/`.

## Purpose and target

The workbench is real, running software and real codebases belonging to fictional clients, with planted problems. The licensed cipher-census product is demonstrated against it in public.

- It targets the Rust product's access-grant model (ADR-0001).
- Grant types the product marks as "next", such as the AWS read-only role, are left out.

## Cast

| Role | Name | Shape | Grants | Stages |
|---|---|---|---|---|
| Service provider | Larkspur Managed IT | Runs the clients' systems and operates the product | n/a | n/a |
| Fictional client | Tidewell Scheduling | Kubernetes SaaS (`kind`, ingress-nginx, cert-manager, an Istio service mesh, Go and Node services) | `get`/`list` service account with `--discover`; repo token | baseline → mid-migration → migrated |
| Fictional client | Harrow & Vale Logistics | Legacy host estate (containers running sshd, Tomcat, Postfix and nginx; Java and C# repos) | Forced-command SSH key; repo token | baseline → mid-migration → migrated |
| Fictional client | Quillfeather Florist | One web host and a Python shop | An over-privileged SSH key (refused), then a minimal one; repo token | Single stage |

The names were checked against web search for real companies on 2026-12-04.

## Planted problems

- Each client has a public planted-problem manifest at `clients/<name>/MANIFEST.md`.
- Each manifest is written independently of the product's rules. Nothing from either product repo's `content/` or private `demo/` is copied into this repo.
- Problems are planted to match what real client estates contain, not only what the product detects (ADR-0004).
- Each problem has a self-check in workbench CI that uses ordinary tools (`openssl`, `ssh`, `ssh-keyscan`, `keytool`, `kubectl`). The product never runs in public CI.

## Unplanted codebases

These are fetched by a script, pinned to a commit SHA (`clients/unplanted-codebases`), and never vendored. They are pushed to the forge unmodified, at the pinned commit, into the organization of the fictional client that owns them; each one belongs to one fictional client, as every repository does in the product's model:

- **dexidp/dex** (Go, Apache-2.0), `tidewell/dex` on the forge, owned by Tidewell Scheduling as the SSO in front of its cluster: a real identity service with RSA and ECDSA key generation, RS256 as the default signing algorithm, key files, DH parameters, and go-jose in `go.mod`.
- **panva/node-oidc-provider** (Node, MIT), `harrow-vale/node-oidc-provider` on the forge, owned by Harrow & Vale Logistics as the login for its customer portal: RS*, ES256, EdDSA and ECDH-ES. Its ML-DSA code is a post-quantum negative control.
- **jpadilla/pyjwt** (Python, MIT), `quillfeather/pyjwt` on the forge, owned by Quillfeather Florist as its shop's JWT library: RS*, PS*, ES* (ES256K among them), EdDSA and HMAC through the cryptography package, imported inside a guard, and RSA, EC and Ed25519 test key files.

Each is swept apart from its client's own estate, through `clients/<client>/sweeps/unplanted.yaml`, and never saved to the ledger. Its report is not published; the sweep log summarises its findings, which are not scored (ADR-0010).

## Running it

- Bring-up is local and one command: `make up`, `make stage CLIENT=<name> STAGE=<stage>`, `make reset`, `make down`. The only prerequisite is Docker. Tidewell's cluster also needs `kind` and `kubectl`, but nothing is installed for them: `make up` downloads a pinned, checksummed `kind` into a git-ignored directory in the repository, and `kubectl` runs inside the cluster's node and in the sweeper.
- A Forgejo forge holds the clients' codebases, with one organization per client. Sweeps use repository-token grants against it. It serves HTTPS only, at `https://forge.larkspur.test`, with a committed certificate signed by a committed workbench CA that the sweeper trusts.
- Stages only move forward:
  - For repos, a stage is commits pushed to the forge in order.
  - For the cluster and hosts, a stage is re-applied config.
  - `make reset` returns everything to `baseline` and empties the forge. A demo run starts with a fresh ledger directory: `make sweep` keeps the ledger between sweeps in the git-ignored `census-out/ledger/`, which the presenter deletes to start one.
- Sweeps run from the **sweeper**, a container on the workbench's network: `make sweep` copies a locally built licensed binary in and sweeps each client's committed sweep definitions (`clients/<client>/sweeps/`), its own estate apart from its unplanted codebase.
  - Hostnames use the `.test` domain and resolve inside that network.
  - Nothing on the presenter's machine is edited.
- All throwaway keys and certificates are committed (ADR-0002).
- A hosted, always-on copy may come later, as a separate decision.

## Demos and published reports

- Live demos are run by the presenter. Licensees can also run the workbench to evaluate the product.
- Published reports are committed to this repo. They show findings, the CBOM, the ledger and trends in full, but only a sample of the fix recipes (ADR-0003). This needs a product render mode, which the product tracks privately. They cover each client's own estate, never an unplanted codebase (ADR-0010).
- A false-positive demo will be chosen after the first real sweep, from a finding the product actually reports.

## License

The workbench is MIT. The cipher-census product is licensed separately and is not included.
