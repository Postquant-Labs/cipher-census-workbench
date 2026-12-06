# Plant what real estates have, not what the product detects

Date: 2026-12-04
Status: Accepted. Where a gap is filed is amended by ADR-0007: as a public product-gap issue in this repository.

Planted problems are chosen from what real client estates contain (Postfix DH parameters, Tomcat connectors, sshd key exchange, STARTTLS), whether or not the product detects them yet. Each manifest says, per problem, whether the product detected it; a gap is shown in the published report and filed as a product issue, never quietly removed from the manifest. A workbench tuned to the scanner would prove only that the scanner finds what it was built to find; showing gaps in public is what makes the rest of a published report believable.

## Considered options

- **Plant only what the product detects**: every report looks complete, and the workbench is worthless as evidence.

## Consequences

- Published reports may visibly miss planted problems; the manifest, not the report, is the workbench's source of truth.
