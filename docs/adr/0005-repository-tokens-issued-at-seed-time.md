# Repository tokens are issued when the forge is seeded, not committed

Date: 2026-12-04
Status: Accepted

Each fictional client's read-only repository token is issued by the forge when it is seeded (`make up`) and handed to the sweeper through a volume; it is not committed under `throwaway-keys/`. ADR-0002 commits keys and certificates because the product's finding IDs derive from them, and generating them at bring-up would churn those IDs. A repository token is not swept and appears in no finding, so a new value per bring-up costs nothing, and Forgejo cannot import a chosen token value except by writing its database directly.

Seeding stays idempotent: a token is kept while it still matches the grant (same name, same scopes, same value as the sweeper's copy), and replaced otherwise. What is reproducible is the grant (its scopes and what it can and cannot do, proved by `checks/quillfeather/grant-repo-token.sh`) and the codebases (each `main` is a commit with a fixed author and date, so its SHA is the same everywhere), not the token's value.

## Considered options

- **Commit a throwaway token and write its hash into Forgejo's database**: a fixed value, but it ties seeding to Forgejo's internal schema and token hashing, which change between versions.
- **Generate a token per `make check`**: the grant the sweeper holds would not exist between runs, so a presenter could not sweep with it.

## Consequences

- The token's value differs per bring-up and per machine; anything that shows it (a published report) must not depend on it.
- The sweeper reads the token from `/workbench/repo-tokens/<client>`, not from the repository.
