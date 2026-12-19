# Unplanted codebases are swept apart from the client's estate

Date: 2026-12-19
Status: Accepted

Each client's **unplanted codebase** is swept apart from the client's own estate, and its report is not published. A client's **published report** should cover the systems the workbench planted; in sweep 1, Harrow & Vale's and Tidewell's definitions also granted their unplanted codebases, so someone else's project made up much of each report.

- **Its own definition.** A client's unplanted codebases are granted in `clients/<client>/sweeps/unplanted.yaml`, and in no other definition of that client.
- **Never in the ledger.** `make sweep` sweeps `unplanted.yaml` with `--no-ledger`. The ledger holds only sweeps of the client's own estate, so `census progress` compares sweeps that cover the same grants.
- **Its report is never published.** It stays in the git-ignored `census-out/`, and `make excerpts` leaves it out, and refuses any other report that covers an unplanted codebase.
- **The sweep log still summarises its findings**, under "Unplanted codebases (not scored)", under ADR-0008's disclosure rule, and says that they were swept separately and are not in the published reports.

Scores do not change: they count planted problems only. Sweep 1's row and section in the sweep log stay as published.

## Considered options

- **One definition for everything**, as in sweep 1: one sweep fewer, but a reader cannot compare much of the published report with anything the workbench documents, and it shows every finding in someone else's project in full.
- **Remove the unplanted codebases' findings from the published report**: the workbench does not post-process reports by hand (ADR-0003), and the headline counts and the CBOM would no longer be the sweep's own.
- **Save both sweeps to the ledger**: the ledger keeps one history per client, so each client's progress would compare sweeps that cover different grants, and show the estate's findings as resolved and then new again.
- **Stop sweeping them**: the workbench would lose its only findings that nobody staged.

## Consequences

- `make sweep` runs one more `census sweep` for each client and stage, and leaves one more report in `census-out/`.
- An unplanted codebase's findings have no history: they change only with the product's version or the pin, which the sweep log records.
- A ledger that holds sweeps from before this decision, which covered the unplanted codebases, must be deleted before the next sweep, or progress would show their findings as resolved.
