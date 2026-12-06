# Product gaps are tracked as public workbench issues

Date: 2026-12-06
Status: Accepted

A **product gap** is tracked as an issue in this public repository, labelled `product-gap` and opened from its issue form (`.github/ISSUE_TEMPLATE/product-gap.yml`), not as an issue in the product repository. The product repository is private, so a manifest row whose `no` links a product issue is a dead link for every visitor, and gaps are what a skeptic checks first. This amends where ADR-0004 files a gap; ADR-0004's rule that a gap is never dropped from the manifest still holds.

- A product-gap issue names the planted problem's manifest ID, the fictional client and stage, the sweep that missed it, what the product reported instead (nothing, or the wrong thing), and its status. It never quotes, links or names anything from the private product repository (its issues, code, commits or documents).
- A manifest's `no` links the gap's product-gap issue by its full URL. `scripts/manifest-gaps` (`make lint`) refuses a `no` without one, and any link to the product repository.
- **Closing rule:** a product-gap issue closes only when a published sweep, with a product version that fixes the gap, detects the planted problem. The closing comment names that sweep. A fix released in the product, or a sweep that was not published, does not close it. The manifest row's `no` then becomes `yes`; the closed issue stays as the gap's history.

## Considered options

- **Link the product's own issues**: the product's tracker is where the fix is made, but every link is dead to the public, so a gap could not be checked.
- **Mirror each product issue's text here**: shows more, but leaks the private repository and goes stale.

## Consequences

- A fix is tracked twice: privately in the product, publicly here. The public issue carries only what a visitor can check against the workbench and its published sweeps.
