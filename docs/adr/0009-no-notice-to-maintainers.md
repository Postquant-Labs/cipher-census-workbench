# Maintainers of unplanted codebases are not given notice

Date: 2026-12-19
Status: Accepted

The workbench does not tell the maintainers of an **unplanted codebase** that it uses their project. This supersedes ADR-0008's notice rule, for the projects on the workbench now and any added later: each project's license permits this use, and the project is credited, used unmodified, and removed if its maintainers object. No notice was given while the rule stood, and none is owed.

ADR-0008's other rules stand:

- **Inclusion** still needs a license that permits it, and a credit in the README with the license kept.
- **An objection removes it**, at any time and in any words.
- **Disclosure** is unchanged: anything that looks like a real vulnerability is withheld, and reported privately to the project.

## Considered options

- **Keep the notice rule**: maintainers would learn of the workbench from us rather than from a published finding, as ADR-0008 wanted. But it makes every project added wait on a public message its license does not require, posted where the project does its own work, about a use that leaves the project itself unmodified.
- **Give notice only for projects added later**: two rules for the same use, with no reason for the difference.

## Consequences

- Adding an unplanted codebase takes a license check and a credit, and no message to the project.
- Unless a vulnerability is reported to them, maintainers learn that their project is here only by coming across it, so the README's credits and its offer to remove a project are what they have to go on, and must stay.
