# Including open-source projects

Date: 2026-12-15
Status: Accepted. The notice rule is superseded by ADR-0009: maintainers are not given notice.

An **unplanted codebase** is someone else's real project, shown on a public workbench that demonstrates the licensed product, and its findings are published. These rules govern every unplanted codebase, those on the workbench now and any added later.

- **Inclusion: license plus notice.** A real open-source project joins the workbench only under a license that permits it, credited in the README with its license kept, and after its maintainers have been given **notice**: told publicly, in a Discussion on the project (or an issue, where it has no Discussions), that it is used unmodified on a public demonstration workbench, what the workbench publishes about it, and that it will be removed if they ask. The README's credit links that notice. Notice is not a request for permission: the project is added once notice is given, without waiting for an answer.
- **An objection removes it.** If the maintainers object, at any time and in any words, the project is removed from then on: its pin, self-check, grant entry, manifest paragraph and credit go, and no later sweep includes it. Published sweep-log rows that mention it stay, because the sweep log is append-only.
- **Disclosure: algorithms are findings; weaknesses are withheld.** Classical algorithms a project deliberately uses or offers (RS256 in a JWT library, ECDSA keys) are ordinary findings, and are published in the sweep log and the manifests as today. Anything that looks like a real vulnerability in the project (a hard-coded key, a verification bypass, an algorithm-confusion path, weak parameters) is never written in an issue, a manifest, a commit or the sweep log. It is reported privately through the project's own security channel (its security policy, or a private advisory), and the sweep log records only that a finding was withheld under ADR-0008. It is published, in a new sweep-log row, only once the project has fixed it or 90 days have passed since the report. When it is unclear which kind a finding is, it is withheld.

The rules apply retroactively to dex (`tidewell/dex`) and node-oidc-provider (`harrow-vale/node-oidc-provider`), which were added under their licenses alone.

## Considered options

- **License alone**: what dex and node-oidc-provider were added under. It is what the law asks, but it does nothing for maintainers who would object to their project being used to demonstrate a commercial product, and they would learn of it, if at all, from a published finding.
- **Consent first**: ask, and add the project only once the maintainers agree. The workbench would then depend on maintainers who may never answer, and silence would read as refusal.
- **Hide the project's name**: show the code under a fictional name. Impossible in a public repository: the pin and the forge copy identify it, and its license, which names it, must be kept.

## Consequences

- Adding an unplanted codebase now includes sending notice and linking it from the credit; dex and node-oidc-provider are owed notice too.
- An unplanted codebase can leave the workbench at its maintainers' request, so no planted problem, score or demonstration may depend on one.
- A sweep can find something in an unplanted codebase that the workbench cannot publish for up to 90 days. The sweep log says that a finding was withheld, never what or where.
- Every issue, commit and document in this repository is public, so a suspected weakness in a real project is first written down outside it.
