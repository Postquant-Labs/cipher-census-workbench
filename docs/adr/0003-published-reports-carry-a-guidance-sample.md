# Published reports carry only a sample of the guidance

Date: 2026-12-04
Status: Accepted

Published reports show findings, the CBOM, the ledger and trends in full, but only the first one or two fix recipes; the remaining recipes, playbooks and agent prompts are redacted. Fix recipes and playbooks are private, paid content (product ADR-0014), and a public report is permanent: once published, guidance can't be taken back. Findings prove the scanner; a sample shows the quality of the guidance without giving away the library.

## Considered options

- **Full reports**: the strongest proof, but publishes the paid guidance library one client at a time.
- **No guidance at all**: hides what customers actually pay for.

## Consequences

- The product needs a render mode that produces this public excerpt; the workbench does not post-process reports by hand.
