# Cipher Census Workbench

Public infrastructure and codebases that the licensed cipher-census product is demonstrated against. The product's own terms (client, access grant, sweep, finding, report, ...) are defined in the product glossary and keep those meanings here; this glossary adds only the workbench's terms.

## Language

**Workbench**:
Real, running software and real codebases belonging to fictional clients, with planted problems, against which the licensed product is demonstrated in public.
_Avoid_: Demo app (the product's private acceptance fixture), sandbox, fake infrastructure

**Service provider**:
The fictional IT company that runs the fictional clients' systems and operates the product, standing in for the product's first buyer.
_Avoid_: MSP, operator, customer

**Fictional client**:
An invented organization on the workbench, with its own systems, codebases and access grants, whose systems the service provider runs.
_Avoid_: Tenant, demo client, fake client

**Planted problem**:
A cryptographic weakness the workbench puts in a fictional client's systems or code on purpose, and documents.
_Avoid_: Vulnerability, bug, seeded finding

**Planted-problem manifest**:
The public, plain-language list of a fictional client's planted problems and where they are, written independently of the product's rules.
_Avoid_: Expected results, EXPECTED.md (the private acceptance fixture's list)

**Product gap**:
A planted problem that a sweep missed, or reported as the wrong thing, tracked as a public issue in the workbench's own repository until a published sweep detects it.
_Avoid_: Product issue (the private product repository's), false negative, miss

**Stage**:
One named point in a fictional client's migration (such as baseline, mid-migration, migrated), which the presenter switches between sweeps so the ledger has history to show.
_Avoid_: Version, scenario, era

**Self-check**:
A script that proves one planted problem is present using ordinary tools (`openssl`, `ssh`, `git`, `curl`, `ssh-keyscan`, `keytool`, `kubectl`, `python3` to run a client's own code), never the product; run from the sweeper by `make check`. For a problem with an access grant, a self-check also proves that the corrected grant is in place and restricted.
_Avoid_: Test, expected result

**Forge**:
The Forgejo instance on the workbench's network that holds the fictional clients' codebases, one organization per client, which the sweeper reads through each client's repository token.
_Avoid_: Git server, GitHub

**Workbench CA**:
The service provider's own certificate authority, committed as a throwaway key, which signs the certificates of the workbench's own infrastructure (the forge's) and which the sweeper trusts. It signs nothing a planted problem is in.
_Avoid_: Root CA, Larkspur CA, test CA

**Unplanted codebase**:
A real open-source project that a fictional client owns, on the forge unmodified at a pinned commit, whose findings nobody staged. It is fetched, never committed to the workbench.
_Avoid_: Wild repo, third-party target

**Notice**:
A public message to an unplanted codebase's maintainers, on their own project, that it is used unmodified on the workbench, with an offer to remove it. It informs; it does not ask permission.
_Avoid_: Consent, permission request, heads-up

**Published report**:
A report the product produced against the workbench, committed to the workbench so anyone can compare it with what it describes.
_Avoid_: Sample report, demo output

**Sweeper**:
The container on the workbench's network from which the licensed product sweeps; the network is everything it can reach.
_Avoid_: Scanner host, runner
