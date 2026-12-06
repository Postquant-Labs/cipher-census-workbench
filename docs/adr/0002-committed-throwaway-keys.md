# Every throwaway key and certificate is committed

Date: 2026-12-04
Status: Accepted

The workbench commits every private key, certificate and keystore its fictional clients use, in clearly named throwaway-key directories that are allowlisted as a whole in gitleaks and GitHub secret scanning. The product's finding IDs for keys and certificates are derived from the public-key or certificate SHA-256 (product ADR-0002), so keys generated at bring-up would change those IDs on every run: the ledger would show each key finding as resolved and new between stages, and no published report could be reproduced by anyone else.

## Considered options

- **Generate keys at bring-up, commit only the "committed private key" planted problems**: rejected for the ID churn above.
- **Generate once per checkout, outside git**: stable on one laptop, but published reports wouldn't match anyone else's run.
- **Deterministic generation from a committed seed**: equivalent to committing, and harder to audit.

## Consequences

- None of these keys protect anything; a README in each key directory says so.
- Secret scanners will flag the repo unless the allowlist is kept in step with the key directories.
- The same holds for the workbench's own infrastructure that a sweep sees: the workbench CA and the forge's certificate are committed under the top-level `throwaway-keys/`.
