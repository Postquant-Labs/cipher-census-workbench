# Built for the Rust product's access-grant model from day one

Date: 2026-12-04
Status: Accepted

The workbench targets the Rust product (`cipher-census-rust`) and its read-only access-grant model (product ADR-0013, ADR-0015): fictional clients expose Kubernetes service accounts, forced-command SSH keys, repository tokens and TLS endpoints, and sweeps reach them only through those grants. We do not shape it around what the frozen Python reference can scan today (a checked-out repo and listed TLS endpoints), even though that means nothing on the workbench can be demonstrated end to end until the Rust product can sweep.

## Considered options

- **Build only what the Python reference scans** (repos and TLS): demoable now, but the workbench would be rebuilt around grants once Rust lands, and it would show a product nobody can buy.
- **Build for Rust, run Python against the repo and TLS subset in the meantime**: rejected; it keeps the frozen reference in the demo path and invites tuning the workbench to Python's output.

## Consequences

- Until the Rust product sweeps, the workbench is infrastructure without published reports.
- Grant types the product marks as "next" (the AWS read-only role) are left out until the product supports them.
