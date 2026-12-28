# cipher-census workbench

The workbench is a public test environment for post-quantum cryptography
inventory. Larkspur Managed IT, a fictional service provider, runs real
systems and codebases for three fictional clients, with planted problems in
them: RSA SSH host keys, TLS 1.0 and 1.1, RSA keys in Java keystores and in a
Kubernetes Secret, and more. Every planted problem has a self-check you run
with ordinary tools such as `openssl`, `ssh-keyscan`, `keytool` and
`kubectl`, so you can check a scanner's findings without trusting the vendor.
The licensed cipher-census product is swept against it in public, and every
published sweep is in the sweep log, product gaps included.

- [Suggest a planted problem](https://github.com/Postquant-Labs/cipher-census-workbench/issues/new?template=planted-problem.yml)
- [Sweep a real system as a founding partner](https://github.com/Postquant-Labs/cipher-census-workbench/discussions/50)

## Score

**24 of 26** planted problems detected at `baseline`, across the three
fictional clients, in sweep 1: Quillfeather 5/5, Harrow & Vale 10/10,
Tidewell 9/11.

From the latest sweep in the [sweep log](docs/sweep-log.md), which is the
record; this section is brought into step with it whenever a sweep is added.
That is sweep 1, with census 0.1.0, on workbench commit
[`76d4e2d`](https://github.com/Postquant-Labs/cipher-census-workbench/commit/76d4e2d66cd9abcdeb3aedc4edf1d9d7bccc14bc).
Each figure counts the planted problems the sweep detected out of those the
client's manifest says are present at that stage (Quillfeather has a single
stage):

| Client | `baseline` | `mid-migration` | `migrated` |
|---|---|---|---|
| Quillfeather Florist | 5/5 | — | — |
| Harrow & Vale Logistics | 10/10 | 7/7 | 5/5 |
| Tidewell Scheduling | 9/11 | 6/8 | 5/6 |

Added up, a planted problem counted once at each stage it is present in,
that is 47 of 52 (5 + 22 + 20 out of 5 + 22 + 25). The 5 not detected are
two product gaps in Tidewell: T01 at every stage and T11 at `baseline` and
`mid-migration`. Open product gaps:
[`label:product-gap is:open`](https://github.com/Postquant-Labs/cipher-census-workbench/issues?q=is%3Aissue%20is%3Aopen%20label%3Aproduct-gap).

Not yet swept: 10 planted problems were added after sweep 1 (H11, H12, H13,
Q06, Q07, Q08, Q09, T12, T13 and T15), and are `unknown` in their manifests until a
published sweep includes them. The score above does not cover them.

## What the product gives a licensee

Run offline, on the licensee's own network, against the licensee's own
systems and codebases:

- the findings, each with where it is
- a CBOM (cryptography bill of materials)
- fix guidance for each finding, and a migration roadmap
- progress across sweeps

## Quickstart

With Docker and the compose plugin:

```sh
make up && make check
```

About 12 minutes on a clean machine, under 3 with a warm cache on a faster one
("Running it" has the timings, and says what is downloaded the first time).

![make check: every self-check runs from the sweeper, ending with 45 passed, 0 failed](docs/recordings/make-check.svg)

## What this is

Larkspur Managed IT operates the product from the **sweeper**, a container on
the workbench's network.

The product itself is licensed separately and is **not** in this repository.
Only `make sweep` runs it, with a `census` a licensee built (see "Sweeping
with the product"); CI never does. Every planted problem is proved by a
**self-check** that
uses ordinary tools (`openssl`, `ssh`, `ssh-keyscan`, `keytool`, `git`,
`curl`, `kubectl`, and `python3` to run a client's own code).

- Terms: [`GLOSSARY.md`](GLOSSARY.md)
- Design: [`docs/design.md`](docs/design.md) and decisions in [`docs/adr/`](docs/adr/)
- Planted-problem manifests: `clients/<client>/MANIFEST.md`

## Running it

You need Docker with the compose plugin, and network access the first time.
Nothing is installed on your machine, and nothing on it is edited: `.test`
names resolve only inside the workbench network, and no ports are published,
but one: kind publishes Tidewell's API server on your machine's loopback, at a
random port, which nothing on the workbench uses.

Tidewell's cluster needs `kind` and `kubectl`, and neither is installed:
`make up` downloads kind, at a pinned version, checked against its pinned
SHA-256, into `.tools/` in the repository (git-ignored; `scripts/fetch`), as
it does ingress-nginx's and cert-manager's manifests (and `make lint` Istio's
release, whose charts Tidewell's mesh is rendered from), and clones the
unplanted codebases there at their pinned commits (see "Unplanted
codebases"); none is downloaded again once it is there. kubectl runs inside the
cluster's node, as its admin, and in the sweeper, with the grant. You do not
need kubectl to run the workbench; to look around as the admin with your own,
use the kubeconfig kind writes to `.cluster/<project>-tidewell.kubeconfig`.

```sh
make up      # build and start the hosts, the forge and the sweeper, then
             # Tidewell's cluster; waits until all serve, then seeds the forge
make check   # run every self-check from the sweeper
make check ONLY="Q02 Q03"   # run only some, by manifest ID or prefix
make stage CLIENT=harrow-vale STAGE=mid-migration   # move a client forward
make stage   # print each client's stage
make reset   # return every client to baseline
make seed    # seed the forge again (idempotent; `make up` does it)
make forge-state   # print the forge's users, orgs, repos, refs and tokens
make down    # remove containers, networks, volumes and the cluster; fails if
             # any are left
make lint    # secret scan (gitleaks, via Docker) with an allowlist self-test,
             # skipping make sweep's census-out/ but failing if any of it is
             # tracked, a check (with its self-test) that every published
             # report is a public excerpt, a check (with its self-test) that
             # the README's executive summary, if it has one, is its
             # report's, proof no unplanted codebase is
             # committed here, that each manifest gap links its product-gap
             # issue, that no tracked file links the private product
             # repository, that each of
             # Tidewell's image locks, and notify-svc's go.mod and go.sum,
             # is in step with its stage, and that
             # Tidewell's mesh manifests are what Istio's pinned charts render
make sweep CLIENT=tidewell CENSUS_BIN=/path/to/census CENSUS_LICENSE=/path/to/license.lic
             # sweep with the product
             # (see "Sweeping with the product")
make excerpts SWEEP=2 CENSUS_BIN=/path/to/census CENSUS_LICENSE=/path/to/license.lic
             # render a sweep's public excerpts into reports/
             # (see "Publishing a sweep's reports")
make logs    # container logs, and the cluster's pods and events
make help    # list targets
```

To look around from the sweeper:

```sh
docker compose --project-name cipher-census-workbench exec sweeper bash
openssl s_client -connect shop.quillfeather.test:443 -tls1 -cipher 'DEFAULT:@SECLEVEL=0'
```

OpenSSL 3 refuses TLS 1.0 and 1.1 above security level 0, so both the hosts
that plant legacy protocols and the sweeper's client use `@SECLEVEL=0`.

### How long it takes

`make up && make check`, measured on 2026-12-15 with the shell's clock, each
run starting from a fresh checkout with no workbench up for its project and an
empty `.tools/` (so kind, the two cluster manifests and the two unplanted
codebases were downloaded), and ending with every self-check passing (45
passed, 0 failed):

| Run | Machine | Docker's image and build cache | `make up && make check` |
|---|---|---|---|
| 1 | A | Empty: no images, containers, volumes or build cache, so every base image (kind's node image among them) was pulled and every image built from nothing | 11 min 43 s |
| 2 | B | Warm: base images already pulled, and every build step cached | 2 min 40 s |
| 3 | B | Base images already pulled, but the hosts', forge's and sweeper's images built without the build cache (`docker compose build --no-cache` first, timed with the rest); Tidewell's two service images still from the cache | 5 min 55 s |

- Machine A: a clean machine. Ubuntu 26.04.1 (x86_64), two Intel Xeon
  E5645 at 2.40 GHz (24 threads, from 2010), 121 GB RAM, Docker Engine
  29.10.2 and Compose v5.8.1. Nothing else ran in Docker.
- Machine B: Apple M3 Max (arm64, 14 cores, 36 GB RAM), macOS, Docker
  Desktop with Docker Engine 29.10.1 and Compose v5.8.1, its VM given 14
  CPUs and 12 GB. Another copy of the workbench was running alongside,
  under its own project name.

Network speed was not measured for either.

The Quickstart's recording is `make check` passing on machine A, after its
`make up` (recorded with asciinema 2.4.0 from
[`make-check.cast`](docs/recordings/make-check.cast), and rendered with
svg-term-cli 2.1.1; the script it recorded printed the `$ make check` line
and then ran `make check`; pauses longer than a second are cut to one).

### The real collector behind the SSH grants

Each host's minimal SSH grant forces the line the product prints,
`restrict,command="/usr/local/bin/census collect --client '<client>' --stdout"`
(ADR-0006). The hosts carry a stub `census` there, which prints one line
naming its host and arguments, so the self-checks run without the product.
To sweep through those grants with a `census` you built yourself, mount it
over the stub:

```sh
make up CENSUS_BIN=/path/to/census   # qf-web01, hv-app01, hv-mail01 and hv-customs01
```

The binary must run on the hosts (Linux, the hosts' architecture; the
product's static release build does). It is licensee-only, so the workbench
never commits or fetches it. Pass `CENSUS_BIN` to every `make up`: one
without it puts the stub back. `make check` passes either way: with the real
collector, the grant self-checks accept one evidence bundle of the right
client and host in place of the stub's line.

The binary is mounted, not copied, so each host's collector is that file, as
it is, for as long as the workbench is up. Keep it readable and executable by
everyone (mode 755): a host sees it with its owner's user ID, which is not
always the grant's user there (`chmod 700` left Harrow & Vale's collectors
refusing to run, and Quillfeather's running). Keep it where it is: if it is
moved or deleted, a host that restarts finds an empty directory there, which
Docker makes in its place, and exits. So keep it out of a directory the
machine clears, as some clear `/tmp` at boot.

### Sweeping with the product

Each client's sweep definitions are committed, in
`clients/<client>/sweeps/*.yaml`, with the workbench's `authorization:`
block: Quillfeather's as the client first hands it over, with the
over-privileged SSH key (`overprivileged.refused.yaml`), and corrected
(`minimal.yaml`); Harrow & Vale's and Tidewell's (`estate.yaml`), which
serve every stage. Each client's unplanted codebase is in a definition of
its own (`unplanted.yaml`), swept apart from the client's estate (ADR-0010).
Keys, tokens and kubeconfigs are referenced by path, relative to the
definition, and never inlined.

A definition can name a context file with `context:`, a path relative to
the definition: `context: ../context.yaml` in
`clients/<client>/sweeps/estate.yaml` names `clients/<client>/context.yaml`.
`make sweep` carries it into the sweeper at the same place relative to the
definition, where the product looks for it, and `make excerpts` renders with
it. A definition without `context:` is swept without one. Before Docker
starts, `make sweep` refuses a definition whose context file:

- does not exist;
- is named by an absolute path;
- lies outside `clients/<client>/`, as written or once its symbolic links
  are resolved;
- is in `clients/<client>/sweeps/`, whatever its name: a context file is not
  a sweep definition, and there a `.yaml` would be swept as one, and a file
  named like a grant file (`kubeconfig`, `repo-token`, ...) overwritten;
- would land on `make sweep`'s own files in the sweeper (`census`,
  `license.lic`, `sweep-run`, `definitions/`, `ledger/`, `out/`).

To sweep a client with a `census` you built yourself, and the licence it runs
under:

```sh
make up CENSUS_BIN=/path/to/census     # the hosts' collector is that census
make sweep CLIENT=quillfeather CENSUS_BIN=/path/to/census CENSUS_LICENSE=/path/to/license.lic
make sweep CLIENT=harrow-vale STAGE=mid-migration CENSUS_BIN=/path/to/census CENSUS_LICENSE=/path/to/license.lic
```

The licence is the licensee's own, like the binary: the workbench never
commits it (`*.lic` is git-ignored), and `make sweep` copies it into the
sweeper for that sweep only.

`make sweep` (`scripts/sweep`, with `sweeper/sweep-run` inside the
sweeper):

1. Refuses to start without `CENSUS_BIN`, or with a file that is not a Linux
   executable; without `CENSUS_LICENSE`, or with a file that is not a census
   licence; when a definition's context file is one it refuses (above); or
   when a host one of the client's SSH grants reaches does not run that same
   `census` as its collector (bring the workbench up with
   `make up CENSUS_BIN=<path>` first; Tidewell has no SSH grant).
2. With `STAGE`, moves the client to that stage first, as `make stage` does
   (forward only). Without it, sweeps the client at its current stage.
3. Copies the binary into the sweeper (`/usr/local/bin/census`), with the
   licence, the definitions, each one's context file and the ledger. census
   runs under that licence (`CIPHER_CENSUS_LICENSE`), and nothing is swept
   unless
   `census license status` accepts it; the licence is removed from the
   sweeper when the sweep ends, whether or not it succeeded, and never comes
   back to `census-out/`. It also puts the grant files beside the
   definitions there, readable by their owner alone as the product requires:
   `grants/` (the client's SSH grant keys), `repo-token` (its seed-time
   repository token, ADR-0005), `kubeconfig` (Tidewell's cluster grant) and
   `workbench-ca.crt`.
4. Sweeps each `*.refused.yaml` definition first, without the ledger: the
   product must refuse it before sweeping anything (exit 2) and print the
   minimal `authorized_keys` line, or `make sweep` fails (Q01). Then sweeps
   every other definition, writing the Markdown and HTML reports, the CBOM
   and the result file; a definition with a Kubernetes grant is swept with
   `--discover`. Each is saved to the ledger except `unplanted.yaml`
   (`--no-ledger`), so the ledger holds only sweeps of the client's own
   estate, and its progress never compares different grants. For a client
   with stages (Harrow & Vale, Tidewell), `census progress` then reports over
   every sweep of the client in the ledger, once it holds two or more.
5. Copies everything back to `census-out/` (git-ignored):
   `census-out/<client>/<UTC time>-<stage>/` holds that run's reports, with
   a refused definition's output in `<definition>.refused.txt` and progress
   in `progress/`; `census-out/ledger/` is the ledger, kept between runs, so
   a client's progress spans every sweep of it. Delete `census-out/ledger/`
   to start a demo with a fresh ledger (`make reset` does not touch it), and
   if it holds sweeps from before unplanted codebases were swept apart, which
   covered them too.

Repositories are swept by URL, through each client's seed-time token, with
the workbench CA as the grant's `ca_file:`, a private CA the product trusts
for that repository, and the forge serves HTTPS (#18). So the product clones
from the forge itself, and the sweep sees each codebase as the forge holds it at the client's stage.

Full reports never go in the repository (ADR-0003): they hold the paid
guidance. Only public excerpts are committed, by #11's procedure, as
`make excerpts` renders them (see "Publishing a sweep's reports"). To render
one by hand (`census report <sweep-result.json> --excerpt`), give it its own
`--out` directory: by default it is written as `report.md` and
`report.html` next to the result, over the full report there. `make lint`
refuses a published report without the excerpt marker the product writes
into every excerpt, naming the file. It recognises a report by the header
the product writes into every report, in any tracked text file, so a full
report renamed or moved is still refused; progress reports have no excerpt
mode and pass. Nothing in CI runs the product; CI checks only that
`make sweep` without `CENSUS_BIN` fails, naming it, and that with a Linux
binary but without a licence, or with a file that is not one, it fails
naming `CENSUS_LICENSE`; `make excerpts` without `CENSUS_BIN`, the same way;
and both with a stub `census` (`scripts/sweep-test` and
`scripts/excerpts-test`, which need neither the product nor Docker).

### Publishing a sweep's reports

With the workbench up, after `make sweep` has swept each client-stage:

```sh
make excerpts SWEEP=2 CENSUS_BIN=/path/to/census CENSUS_LICENSE=/path/to/license.lic
make excerpts SWEEP=2 CLIENT=harrow-vale STAGE=baseline CENSUS_BIN=/path/to/census CENSUS_LICENSE=/path/to/license.lic   # only some
```

`SWEEP` is the sweep's number in the [sweep log](docs/sweep-log.md).
`CENSUS_BIN` and `CENSUS_LICENSE` are as for `make sweep`, and the licence is
removed from the sweeper when it ends, whether or not it succeeded.

`make excerpts` (`scripts/excerpts`, with `sweeper/excerpts-run` inside the
sweeper) renders the latest run in `census-out/` of each client-stage, and
prints which run that is. Each excerpt is rendered into its own directory,
with the sweep definition's context file when it has one (`context:`) and the
statuses in `census-out/ledger/`. It reads the definitions and their context
files from the working tree, not from the sweep, so render a sweep's excerpts
at the sweep's workbench commit, as the [sweep log](docs/sweep-log.md) records
it: a context file changed since would be rendered into the sweep's reports.
It then writes:

```
reports/sweep-<n>/<client>/<stage>/   report.md, report.html, and cbom.cdx.json (the sweep's CBOM)
reports/sweep-<n>/<client>/           progress.md and progress.html, with the client's last stage
reports/sweep-<n>/quillfeather/baseline/   overprivileged.refused.txt, and minimal/ with the three files
```

- A published report is never overwritten: a client-stage already under
  `reports/sweep-<n>/` is left as it is, and `make excerpts` fails if that
  leaves nothing to render. A client-stage with no run is named and skipped.
- It publishes nothing unless everything it was asked for rendered, as a
  public excerpt. It refuses a run that lacks any file it would publish.
- `sweep-result.json` is never copied, and nor is an unplanted codebase's
  report: a definition named `unplanted.yaml` is left out, and a run of any
  other that covers an unplanted codebase is refused (ADR-0010).

The README shows a published report's executive summary only as a script
copies it, never by hand:

```sh
git add reports/sweep-2
scripts/readme-summary reports/sweep-2/harrow-vale/baseline/report.md
```

`scripts/readme-summary` copies the body of that `report.md`'s "Executive
summary" section (the headline counts, the severity table and the top risks),
verbatim, between two marker comments that name the report; it refuses a
report that lacks any of them. The first time, it puts them at the end of
"Score"; after that it replaces what is between them, from the same report or
another. `make lint` fails when that text differs from the report, and passes
while the README has no markers.

Set `PROJECT=<name>` on any target to run a second copy side by side (for
example in another git worktree). Tidewell's kind cluster is named after it,
`<name>-tidewell`.

CI (`.github/workflows/ci.yml`) runs `make lint` and `make up && make check`
on every pull request and push to `main`, checks that fetching the
unplanted codebases again clones nothing and that seeding again changes
nothing, walks Harrow & Vale and then Tidewell through their stages with
`make check` at each (bringing the workbench up again at `mid-migration`, to
prove the stage survives `make up`), checks that going back is refused, and
that `make reset` restores baseline and leaves the forge as it was first
seeded, then runs `make down`.

### Product gaps

A planted problem a sweep missed, or reported as the wrong thing, is a
**product gap**, and is tracked in public, here, because the product
repository is private (ADR-0007). Each gets an issue opened from the
[product-gap form](https://github.com/Postquant-Labs/cipher-census-workbench/issues/new?template=product-gap.yml),
labelled `product-gap`, which names the manifest ID, client and stage, the
sweep, and what the product reported instead; it never links or quotes the
product repository. The manifest row's `no` links that issue (`make lint`
refuses a `no` without one), and the gap is never dropped from the manifest
(ADR-0004). The issue closes only when a published sweep, with a product
version that fixes the gap, detects the planted problem; the closing comment
names that sweep. All gaps:
[`label:product-gap`](https://github.com/Postquant-Labs/cipher-census-workbench/issues?q=label%3Aproduct-gap).

### Stages

Harrow & Vale Logistics and Tidewell Scheduling move through stages,
`baseline` → `mid-migration` → `migrated` (their manifests' **Stages:** line),
so that a presenter can sweep between stages and the ledger has history to
show. A freshly brought-up workbench has every client at `baseline`.

- `make stage CLIENT=<client> STAGE=<stage>` moves a client forward, through
  each stage in between. Stages only move forward: asking for an earlier one
  is refused, naming `make reset`. Asking for the current stage re-applies it.
- `make reset` returns every client to `baseline`.
- Quillfeather Florist has a single stage: `STAGE=baseline` changes nothing,
  and any other stage is refused.
- `make reset` also empties the forge (every organization's repositories are
  deleted) and seeds
  it again, so it holds only the baselines and none of the commits stages
  pushed. Users, organizations and repository tokens are kept, so the grants
  the sweeper holds still work.

Each client's current stage is recorded in the `stages` volume, one file per
client (none means baseline). The sweeper and every staged host mount it
read-only at `/workbench/stages/`; only `stage-store`, a service that
`make up` never starts, writes it. So the stage survives `make up` and a
host being recreated, and `make down` forgets it along with everything else.
Self-checks read it with `client_stage <client>` (`checks/lib.sh`) and assert
what the manifest says for that stage.

## What's running

| Client | Host | Names on the network | Planted problems |
|---|---|---|---|
| Quillfeather Florist | `qf-web01` (nginx, sshd) | `shop.quillfeather.test` | Q01, Q02, Q03 |
| Harrow & Vale Logistics | `hv-app01` (Tomcat, sshd) | `dispatch.harrowvale.test` (Tomcat on 8443) | H01, H02, H03, H04, H10, H11, H12 |
| Harrow & Vale Logistics | `hv-mail01` (Postfix with STARTTLS, sshd) | `mail.harrowvale.test` (SMTP on 25) | H01, H02, H05 |
| Harrow & Vale Logistics | `hv-customs01` (nginx in FIPS mode, sshd) | `customs.harrowvale.test` (HTTPS on 443) | H13 |
| Harrow & Vale Logistics | `hv-ftp01` (sshd, SFTP), in no grant | `ftp.harrowvale.test` | none: the discovered target of H10 |
| Tidewell Scheduling | `<project>-tidewell-control-plane`, a kind node (Kubernetes 1.35, ingress-nginx, cert-manager) | `app.tidewell.test`, `pq.tidewell.test` (the ingress, on 443), `api.tidewell.test` (the API server, on 6443) | T03, T04, T05, T06, T09, T10; and the running booking-api and notify-svc (T01, T02, T11, T12, T13, T15) |
| Tidewell Scheduling | `tw-billing01` (nginx), in no grant | `legacy-billing.tidewell.test` (HTTPS) | none: the discovered target of T09 |

`hv-ftp01` is a **discovered target**: it runs on the workbench network, but
no access grant reaches it. `hv-app01`'s system-wide known_hosts
(`/etc/ssh/ssh_known_hosts`, world-readable) names it, with its real host key,
so the product's collector, running as the grant's account, can read it: the
product reports it, and never touches it. The sweeper has no shell on
`hv-app01`, so `hv-app01`'s healthcheck is what proves that file holds that
entry, readable by the grant's account (`ssh-keygen -F hv-ftp01` run as
`larkspur`, checked against the key's fingerprint), and that root's
`known_hosts` does not; the H10 self-check proves from the sweeper that
`hv-ftp01` is reachable, serves that key, and is named in and reached by no
grant.

`hv-app01` also carries a vendor's agent, the Tallowquill print agent (a
fictional vendor, `tallowquill.test`), installed in `/opt/tallowquill/` with
the vendor's own keystore (H12). The agent is not started and listens on
nothing, so only the collector, reading the world-readable keystore through
the grant, sees it. Harrow & Vale's context file,
`clients/harrow-vale/context.yaml`, names Tallowquill as the keystore's
vendor, so a report that detects it lists it under "Blocked and waiting".
`hv-app01`'s healthcheck proves the installed keystore is the committed one,
read as `larkspur`; the H12 self-check runs `keytool -list -v` on the
committed one, which the sweeper mounts read-only at
`/workbench/vendor-keys/harrow-vale/tallowquill`.

`hv-customs01`, Harrow & Vale's customs-filing gateway, runs in FIPS mode
(H13): its system-wide `/etc/ssl/openssl.cnf` activates an OpenSSL FIPS
provider, built in its image from OpenSSL 3.5.5's pinned source tarball, and
makes it the default for nginx and every other program that loads that
configuration. No CMVP certificate covers that build (the manifest says how to
check). `hv-customs01`'s healthcheck proves the provider: `openssl list
-providers -verbose`, run as `larkspur`, shows it active, as version and build
3.5.5, and no default provider. The H13 self-check proves from the sweeper,
with `openssl s_client`, that the endpoint refuses what FIPS mode disallows
(ChaCha20-Poly1305, X25519, X448), though nginx's settings are its defaults,
and accepts what it allows. That proves FIPS mode, not which provider, so the
healthcheck is what ties the endpoint to the unvalidated build.

| Client | Codebase on the forge | Planted problems |
|---|---|---|
| Quillfeather Florist | `quillfeather/shop` (Python) | Q04, Q05, Q06, Q07, Q08, Q09 |
| Harrow & Vale Logistics | `harrow-vale/dispatch` (Java), staged | H06, H09 |
| Harrow & Vale Logistics | `harrow-vale/portal` (C#), staged | H07, H08 |
| Tidewell Scheduling | `tidewell/booking-api` (Node), staged | T01, T07, T13, T15 (T11 is in its image) |
| Tidewell Scheduling | `tidewell/notify-svc` (Go), staged | T02, T08, T12 |
| Tidewell Scheduling | `tidewell/dex` (Go), [dexidp/dex](https://github.com/dexidp/dex), unplanted | none: real findings |
| Harrow & Vale Logistics | `harrow-vale/node-oidc-provider` (Node), [panva/node-oidc-provider](https://github.com/panva/node-oidc-provider), unplanted | none: real findings |
| Quillfeather Florist | `quillfeather/pyjwt` (Python), [jpadilla/pyjwt](https://github.com/jpadilla/pyjwt), unplanted | none: real findings |

The forge, `forge` (Forgejo) at `https://forge.larkspur.test`, is the service
provider's, and holds every client's codebases. It serves HTTPS only, with a
committed certificate signed by the workbench CA, which the sweeper trusts
(`throwaway-keys/README.md`).

Tidewell's booking-api and notify-svc are on the forge, and run in its
cluster built from there: see "Tidewell's services" below.

### Tidewell's cluster

`scripts/cluster up` (run by `make up`, after the compose services are up
and the forge is seeded) creates a one-node kind cluster named
`<project>-tidewell` from `clients/tidewell/cluster/kind.yaml`, if it is not
there, and brings it to
Tidewell's recorded stage. `make down` deletes it (`scripts/cluster down`),
and fails if its node, its network or its admin kubeconfig is left.

- **Network.** kind puts the node on a Docker network of its own, named after
  the cluster. The node is then connected to the `workbench` network as
  `app.tidewell.test`, `pq.tidewell.test` and `api.tidewell.test`.
  ingress-nginx listens on the node's ports 80 and 443 (host ports in kind's
  manifest for it), and the API server on 6443, which serves a committed
  certificate for `api.tidewell.test`. So the sweeper reaches all three by
  name, and the presenter's machine is not touched.
- **What runs.** ingress-nginx 1.15 (with `--enable-ssl-passthrough`) and
  cert-manager 1.21, from their pinned manifests, then Tidewell's own objects
  in `clients/tidewell/cluster/base/`: its namespaces, the grant, the
  `tidewell-ca` ClusterIssuer, booking-api behind `app.tidewell.test`,
  notify-svc (both built from their codebases, below), and pq-edge behind
  `pq.tidewell.test`. Everything is applied
  server-side, so `make up` again re-applies it without disturbing a stage.
- **The service mesh.** Istio in sidecar mode (T14), from
  `clients/tidewell/cluster/mesh/`: Istio's own Helm charts at each release
  the mesh runs (1.31.5 and 1.32.1), rendered into committed manifests by
  `clients/tidewell/cluster/mesh/render` (helm in a pinned image, on the
  release archives `scripts/fetch` downloads and checks against their pinned
  SHA-256), with Istio's demo profile (small resource requests) and every
  image pinned by digest. `make lint` (`render --check`) renders them again
  and fails if the committed ones differ, so no version can drift. Each
  istiod is installed as a **revision** (`1-31-5`, `1-32-1`), and only the
  `booking` and `notify` namespaces are labelled for one (`istio.io/rev`), so
  only their Pods get sidecars. Which renderings run is the stage's
  (`clients/tidewell/cluster/stages/<stage>/mesh`), as is the revision the
  namespaces are labelled for (`stages/<stage>/namespaces.yaml`): Tidewell
  upgrades by canary revision, 1.31.5 alone at `baseline`, 1.32.1 installed
  beside it at `mid-migration` with the namespaces still on 1.31.5, and at
  `migrated` the namespaces on 1.32.1 and 1.31.5 removed. Applying a stage
  installs its revisions and waits for each istiod before Tidewell's
  services' Pods are made, restarts a Deployment whose Pods are not on their
  namespace's revision (`remesh`), then removes the revisions the stage does
  not run (`prune_mesh`), so `make reset` brings back 1.31.5 alone. Istio's
  CA is loaded from a committed key before any istiod starts (see the keys'
  README), so every revision issues under the same root. The mesh's peer
  authentication is the stage's too (`stages/<stage>/peer-authentication.yaml`,
  T16): none at `baseline`, so Istio's default, `PERMISSIVE`, then `STRICT`
  for `notify`. Server-side apply removes nothing a stage stops listing, so
  applying a stage deletes every PeerAuthentication it does not list
  (`prune_peer_authentications`), and `make reset` removes `notify`'s.
- **The self-checks' own account.** T14's and T16's self-checks must read the
  sidecars' Envoy statistics with `kubectl exec`, which the grant may not do,
  T16's must send plaintext from a Pod outside the mesh, and T17's and
  T18's must run notify-svc's own binary in its container, to export its
  delivery log and to seal an SMS job. So
  the cluster has a service account of the workbench's,
  `kube-system/workbench-self-check`, that may only read Pods and exec into
  them in `booking`, `notify` and `workbench-probe`
  (`clients/tidewell/cluster/base/self-check.yaml`). `workbench-probe` holds
  the workbench's plaintext probe, an unmeshed Pod that only sleeps, with no
  service-account token: exec into it reaches nothing a Pod outside the mesh
  could not, where exec into an existing unmeshed container, such as
  ingress-nginx's, would reach that container's token.
  `make check` mints it an hour's token (`scripts/cluster self-check-token`)
  and hands it to the self-checks in their environment only
  (`self_check_kubectl`, `checks/lib.sh`, writes it only to a temporary
  kubeconfig for each call, removed afterwards); no sweep uses it, and it is
  in no volume or file the sweeper keeps.
- **Keys.** Every key and certificate in a Secret is committed, under
  `clients/tidewell/throwaway-keys/cluster/`, and loaded by `scripts/cluster`.
  That includes the certificate cert-manager issues for `app.tidewell.test`:
  the committed one matches the `app-tls` Certificate's spec, so cert-manager
  keeps it, and `scripts/cluster up` fails if it ever issues another (see the
  keys' README).
- **The API server's certificate.** kubeadm, which kind runs inside the node,
  makes the cluster's CA and the API server's certificate. `kind.yaml` mounts
  the committed CA where kubeadm uses it instead of making one, and a
  committed certificate the API server serves to a client asking for
  `api.tidewell.test` by SNI, so a sweep sees the same certificate on every
  bring-up; kubeadm still issues the API server's default certificate (for
  the node's address) per bring-up. `scripts/cluster up` fails if the node's
  CA is not the committed one, and
  `checks/tidewell/stable-api-server-cert.sh` checks what the sweeper sees
  (see the keys' README, which also lists what else is generated per
  bring-up).
- **Two kinds of TLS endpoint.** ingress-nginx terminates `app.tidewell.test`
  with the TLS groups its ConfigMap's `ssl-ecdh-curve` names, which apply to
  every host it terminates. `pq.tidewell.test` needs different groups, so
  ingress-nginx passes it through, by SNI, to pq-edge, an nginx in the `edge`
  namespace that terminates it with groups of its own. Both run OpenSSL 3.5,
  which has `X25519MLKEM768`.
- **The grant.** `clients/tidewell/cluster/base/grant.yaml`: the
  `larkspur-sweep` service account in the `larkspur` namespace, with `get`
  and `list` on resources listed one by one (never `*`, which would include
  subresources such as `pods/exec`), across every namespace, Secrets included.
  Its token is a long-lived service-account token Secret, issued at bring-up.
  `scripts/cluster` writes a kubeconfig for it, naming
  `https://api.tidewell.test:6443` and the cluster's CA, to the `kubeconfigs`
  volume (only `kubeconfig-store`, which `make up` never starts, writes it),
  which the sweeper mounts read-only at `/workbench/kubeconfigs/tidewell`.
  Self-checks read the cluster with `grant_kubectl tidewell ...`
  (`checks/lib.sh`), with nothing but that kubeconfig, and
  `checks/tidewell/grant-service-account.sh` proves the grant is only
  `get`/`list`.
- **Stages.** `clients/tidewell/cluster/stages/<stage>/` holds every field of
  the cluster that changes between stages, at that stage's values (not a
  change from the stage before). It is applied server-side under a field
  manager of its own, `tidewell-stage`, so applying a stage's directory sets
  its fields and drops any field it no longer lists, and re-applying the base
  or the upstream manifests leaves them alone. `clients/tidewell/stage-apply`
  (the client's stage hook) applies it on `make stage` and `make reset`, and
  `make up` applies the recorded stage's. From `mid-migration` on,
  `ssl-ecdh-curve` puts `X25519MLKEM768` first (T03), so
  `app.tidewell.test` negotiates hybrid key exchange (T04). The hook also
  pushes the stage's commits to Tidewell's codebases on the forge (see "A
  codebase that changes between stages"), then rebuilds and rolls out
  Tidewell's services from them, and its `--check` refuses a stage with no
  directory here, or none with an `images` file, before `make stage` records
  anything, as it does a stage with no lock for booking-api's image.
- **Tidewell's services.** booking-api and notify-svc run images built from
  their codebases as the forge holds them at the client's stage:
  `scripts/cluster` (`build_images`, on `make up`, `make stage` and
  `make reset`) fetches each codebase's `main` from the forge
  (`forge-seed --head` and `--archive`), builds it with Docker and the
  workbench's Dockerfile, `clients/tidewell/images/<repo>/Dockerfile`, with
  the stage's build arguments, `clients/tidewell/cluster/stages/<stage>/images`
  (booking-api's Node release: T11), and loads it into the cluster with
  `kind load`: there is no registry, and bring-up still needs only Docker
  (the builds pull the base images and the codebases' dependencies). Every
  input is pinned, so a stage builds the same images every time: the base
  images by digest, notify-svc's Go modules by its own `go.sum`, and
  booking-api's npm dependencies by the workbench's lock for the stage (see
  "Tidewell's image locks"). The
  image is `tidewell.test/<repo>:<stage>-<forge commit>`, labelled with the
  commit and the stage, and booking-api reports the commit, its Node and its
  OpenSSL at `https://app.tidewell.test/version`. The Dockerfiles are the
  workbench's, not the codebases', so nothing in a repository names the
  release an image runs on. The T01, T02, T11, T12, T13, T15, T17 and T18 self-checks prove, through
  the grant, that each Deployment runs the image built from its stage's head
  and is ready (`prove_staged_workload`, `checks/lib.sh`). The forge is
  seeded before the cluster comes up, for that.

To add a stage to the cluster: add `clients/tidewell/cluster/stages/<stage>/`
with the whole of the stage-dependent configuration (to put
`X25519MLKEM768` in front of `app.tidewell.test`, a copy of the baseline's
ingress-nginx ConfigMap with `ssl-ecdh-curve: X25519MLKEM768:X25519:prime256v1`),
and an `images` file naming its build arguments (a copy of the previous
stage's, if nothing changes), add booking-api's lock for it
(`clients/tidewell/images/locks --refresh <stage>`; see "Tidewell's image
locks"), and branch the self-checks on
`client_stage tidewell`. An object that exists
only from some stage on (a Deployment that a later stage adds) also needs
removing when going back to baseline: server-side apply drops fields, not
objects.

## Layout

```
compose.yaml                   every host and the sweeper, on the `workbench` network
Makefile                       up / seed / forge-state / stage / reset / down / check / sweep / excerpts / lint
sweeper/                       the sweeper image (ordinary tools only), sweep-run and excerpts-run (make sweep's
                               and make excerpts' halves in it)
clients/<client>/sweeps/       the client's sweep definitions (*.refused.yaml: one the product must refuse;
                               unplanted.yaml: its unplanted codebase, swept apart)
clients/<client>/context.yaml  the client's context file, if a sweep definition names one (context:)
scripts/sweep                  sweeps a client with a locally built census (make sweep)
scripts/sweep-test             proves make sweep with a stub census, without Docker
scripts/excerpts               renders a sweep's public excerpts into reports/ (make excerpts)
scripts/excerpts-test          proves make excerpts with a stub census, without Docker
scripts/census-inputs.sh       checks CENSUS_BIN and CENSUS_LICENSE for make sweep and make excerpts
scripts/context-file.sh        reads a sweep definition's context: for make sweep and make excerpts
scripts/readme-summary         copies a published report's executive summary into the README, and
                               checks it is still the report's (make lint)
census-out/                    make sweep's reports and the ledger (git-ignored)
shared/ssh-grant/              the forced-command SSH grant pattern, shared by hosts
forge/                         the forge image and forge-seed, which seeds it
checks/run.sh                  finds and runs the self-checks, inside the sweeper
checks/lib.sh                  shared helpers for self-checks
checks/<client>/<ID>-<slug>.sh one self-check per planted problem
checks/<client>/grant-<slug>.sh   a check of a grant that serves several planted problems
checks/<client>/codebase-heads each staged codebase's head SHA at each stage
checks/forge/stable-forge-cert.sh  the forge serves HTTPS only, with the committed certificate
clients/<client>/MANIFEST.md   the planted-problem manifest
.github/ISSUE_TEMPLATE/product-gap.yml  the form for a product-gap issue
.github/ISSUE_TEMPLATE/planted-problem.yml  the form for suggesting a planted problem
clients/<client>/hosts/<host>/ a host's Dockerfile and config
clients/<client>/codebases/<repo>/  a codebase, pushed to the forge as <client>/<repo>
clients/unplanted-codebases    the unplanted codebases' pins, one per line
clients/<client>/codebase-stages/<repo>/<stage>/  that stage's commits to it, as patches
clients/<client>/stage-apply   the client's stage hook (Harrow & Vale's pushes stage commits)
clients/tidewell/images/<repo>/   the Dockerfile Tidewell's service is built from, in its cluster
clients/tidewell/images/<repo>/locks/<stage>/  a Node image's dependency lock at that stage
clients/tidewell/images/locks  checks (make lint) and refreshes those locks
clients/<client>/throwaway-keys/  committed keys and certificates (ADR-0002)
clients/<client>/throwaway-keys/grants/  the client's SSH grant keys, mounted in the sweeper
clients/harrow-vale/throwaway-keys/tallowquill/  H12's vendor keystore, mounted in the sweeper for its self-check
throwaway-keys/                the workbench's own: its CA, which the sweeper trusts, and the forge's certificate
clients/<client>/hosts/<host>/stage-apply  writes a staged host's config for its client's stage
clients/tidewell/cluster/      Tidewell's kind cluster: its kind config, base/ objects and stages/
clients/tidewell/cluster/mesh/ Tidewell's service mesh, Istio, rendered from its charts; render
                               writes the manifests and checks them (make lint)
scripts/cluster                brings Tidewell's cluster up and down (make up, make down)
scripts/fetch                  downloads pinned kind and manifests into .tools/, checksummed,
                               and clones the unplanted codebases at their pins
scripts/not-vendored           proves no unplanted codebase is committed here (make lint)
scripts/manifest-gaps          checks each manifest's `no` links a product-gap issue, and that
                               no tracked file links the private product repository (make lint)
scripts/stage                  moves clients between stages (make stage, make reset)
scripts/secret-scan.sh         gitleaks, with an allowlist self-test; refuses a
                               published report that is not a public excerpt
```

### Adding a host or a planted problem

1. Add the host under `clients/<client>/hosts/<host>/` and as a service in
   `compose.yaml` named after its hostname, on the `workbench` network, with
   its `.test` names as network aliases and a healthcheck. Make the sweeper
   `depends_on` it being healthy.
2. Commit any keys or certificates under `clients/<client>/throwaway-keys/`
   and list them in that directory's README. Keys anywhere else fail
   `make lint`.
3. Add `checks/<client>/<ID>-<slug>.sh`, named after the manifest ID. It is
   run with `bash` inside the sweeper, sources `../lib.sh`, and exits 0 only
   when the planted problem is present (or, for a problem that changes
   between stages, when the client's systems are as the manifest says for
   its current stage). A problem with an access grant also
   gets a check that the corrected grant the product asks for is in place
   (`Q01-grant-minimal.sh`), so the demo's second sweep is proved too. Write it first and watch it fail, then
   plant the problem.

### Adding a codebase to the forge

The forge (Forgejo, `https://forge.larkspur.test`, reachable only on the
workbench network, over HTTPS only) holds one private organization per
fictional client. Its certificate is committed
(`throwaway-keys/forge/forge.larkspur.test.crt`), signed by the committed
workbench CA (`throwaway-keys/workbench-ca.crt`), which the sweeper's and the
forge's own trust stores hold, so `git` and `curl` verify it;
`checks/forge/stable-forge-cert.sh` proves it, and that nothing answers plain
HTTP. The sweep definitions' repository grants name the workbench CA as
their `ca_file:` (see "Sweeping with the product").
`forge/forge-seed` brings it to the state this repository describes, and runs
on every `make up`; running it twice changes nothing (`make forge-state`
prints the state to compare). For each `clients/<client>/codebases/<repo>/`
it makes sure there are:

- a user `<client>-owner`, the client's own account, owning the organization
  `<client>`;
- a private repository `<client>/<repo>` whose only branch, `main`, is one
  commit of that directory with a fixed author and date, so its SHA is the
  same on every machine. The push is forced and prunes, so the repository
  matches the directory. A `main` that already builds on that commit (later
  commits pushed on top, as a stage will) is kept, so seeding again does not
  undo a stage;
- the client's repository-token grant: one token, `larkspur-sweep`, issued
  by `<client>-owner` with the read-only scopes `read:repository` and
  `read:organization`. It is written to the `repo-tokens` volume, which the
  sweeper mounts read-only at `/workbench/repo-tokens/<client>`. It is issued
  at seed time rather than committed (ADR-0005), and kept while it still
  matches.

The forge requires sign-in to read anything, so a clone that works is the
token's doing. To add a codebase:

1. Put its source at `clients/<client>/codebases/<repo>/`. The client's
   name for the organization comes from its manifest's title.
2. Write the self-checks: clone it with `clone_codebase <client> <repo> DIR`
   (`checks/lib.sh`), which uses only the client's token, and prove the
   planted problem at the place the manifest names (`python_function` prints
   one Python function with line numbers; `line_at` pins one line, so the
   finding's place does not move).
3. Add the client's grant check, `checks/<client>/grant-repo-token.sh`,
   calling `prove_repo_token_grant <client> <repo>...` with every one of its
   codebases: the token clones each and lists only those repositories, and is
   refused a push and repository creation.
   It is named `grant-<slug>.sh`, not after a manifest ID, because the grant
   serves several planted problems (`make check ONLY=grant`).

A codebase that must hold a key or keystore at a path of its own (Harrow &
Vale's `portal/certs/client-auth.pfx`, H08) holds a symbolic link there to the
file under the client's `throwaway-keys/`; forge-seed follows it and commits
the file. `make lint` fails on any key, certificate or keystore file outside
`throwaway-keys/` that is not such a link, because gitleaks cannot see into a
binary keystore.

### Unplanted codebases

An unplanted codebase is a real open-source project that a fictional client
owns, on the forge unmodified, so its findings are real and nobody staged
them. Each is pinned to a commit in `clients/unplanted-codebases`, the only
place the pins are kept, and nothing of it is committed to this repository.
Each is included only under its license, and is removed if its maintainers
object (ADR-0008, ADR-0009). Its algorithms are published as ordinary
findings; anything in it that looks like a real vulnerability is reported
privately to the project, and the sweep log says only that a finding was
withheld, until it is fixed or 90 days pass (ADR-0008).

| Client | On the forge | Upstream | License |
|---|---|---|---|
| Tidewell Scheduling (its SSO) | `tidewell/dex` | [dexidp/dex](https://github.com/dexidp/dex) | Apache-2.0 |
| Harrow & Vale Logistics (its customer portal's login) | `harrow-vale/node-oidc-provider` | [panva/node-oidc-provider](https://github.com/panva/node-oidc-provider) | MIT |
| Quillfeather Florist (its shop's JWT library) | `quillfeather/pyjwt` | [jpadilla/pyjwt](https://github.com/jpadilla/pyjwt) | MIT |

- `scripts/fetch unplanted` (run by `make up`, `make seed` and `make lint`)
  clones each, with its history up to the pin and nothing else, into a bare
  repository at `.tools/unplanted/<client>/<repo>.git` (git-ignored), whose
  only ref, `main`, is the pinned commit. git runs in the forge's base image,
  so it need not be installed. A clone already at its pin is not fetched
  again, so re-running it changes nothing and uses no network.
- `forge-seed` pushes each from there, as it is, to `<client>/<repo>`: `main`
  is the pinned commit itself, with the project's own history and license,
  and any other branch or tag is removed. They are not squashed into a
  baseline commit like the clients' own codebases, do not change between
  stages, and come back with the rest on `make reset`.
- `checks/<client>/unplanted-<repo>.sh` proves, with only the client's
  repository token, that the forge's `HEAD` is `main` at the pinned commit,
  its only ref, and that the commit carries the project's license
  (`prove_unplanted_codebase` in `checks/lib.sh`, reading the pins mounted
  read-only at `/workbench/unplanted-codebases`). The client's
  `grant-repo-token.sh` lists the codebase among the client's repositories.
- `scripts/not-vendored` (`make lint`) proves none is committed here: no
  pinned commit is in this repository, and no file in its history or index is
  byte for byte a file from a project's history, renamed or not (with a
  self-test that a committed copy is caught).
- `make sweep` sweeps each through its client's `sweeps/unplanted.yaml`,
  apart from the client's own estate and never saved to the ledger. Its
  report stays in `census-out/` and is never published; the sweep log
  summarises its findings, unscored (ADR-0010).

To add one (ADR-0008, ADR-0009):

1. Check that its license permits it.
2. Add its line to `clients/unplanted-codebases`, add
   `checks/<client>/unplanted-<repo>.sh` calling
   `prove_unplanted_codebase <client> <repo>` (teach it the project's license
   if it is neither Apache-2.0 nor MIT), add `<repo>` to the client's
   `grant-repo-token.sh` and grant it in the client's `sweeps/unplanted.yaml`
   (never in another definition), credit the project below with its license,
   add it to the table above, and mention it in the client's manifest.

If its maintainers object, remove all of that; sweep-log rows that mention it
stay.

### A codebase that changes between stages

On the forge, a stage is commits pushed in order on top of the previous
stage's, never forced, so finding IDs stay stable and the ledger shows real
resolved and new findings (`harrow-vale/dispatch` and `harrow-vale/portal`,
`tidewell/booking-api` and `tidewell/notify-svc`).

1. The baseline is `clients/<client>/codebases/<repo>/`, as for any codebase.
2. Each stage's commits are `git format-patch` files in
   `clients/<client>/codebase-stages/<repo>/<stage>/`, applied in name order
   with `git am`. A stage that changes nothing in a repository has no
   directory. Each patch carries a fixed author, date (one week after the
   stage before is the convention) and message; the committer is the client
   at the author's date, so every head has the same SHA on every machine.
   Make one from a scratch clone at the previous stage's head with
   `git format-patch --full-index --no-binary --no-signature --zero-commit`:
   `--no-binary` keeps a deleted keystore's bytes out of the patch (git
   applies the deletion from the full index line). A deleted text key (a
   PEM file) needs marking binary in the scratch clone first
   (`*.pem binary` in `.git/info/attributes`), or its text lands in the
   patch, outside `throwaway-keys/` (Tidewell's booking-api, T07).
3. The client's `stage-apply` hook runs
   `$COMPOSE exec -T forge forge-seed --stage <client> "$1"`
   (`clients/harrow-vale/stage-apply`). forge-seed rebuilds the stage's head
   from the baseline and the patches, and fast-forwards `main` to it; a
   `main` that is not on the way there is refused, naming `make reset`.
   Re-applying the current stage changes nothing, and `make up` keeps the
   stage's commits.
4. List each stage's head in `checks/<client>/codebase-heads`, and clone with
   `clone_staged_codebase <client> <repo> DIR` (`checks/lib.sh`) in the
   self-checks: it proves `main` is the current stage's head, builds on every
   earlier stage's head, and that no later stage's commit is on the forge.
   Pin each planted problem to its line with `line_at`, so a problem that
   persists keeps its place (`checks/harrow-vale/H06-edi-sha1withrsa.sh`).

### Tidewell's image locks

booking-api's codebase has no `package-lock.json`, and must not gain one: a
lock on the forge would change what a repository sweep sees, and the
codebase's heads. So the workbench keeps one per stage,
`clients/tidewell/images/booking-api/locks/<stage>/package-lock.json`, and
the image build installs from it with `npm ci`, which installs exactly what
it names and fails the build if it is not in step with the codebase's
`package.json` at the stage. `make lint` (`clients/tidewell/images/locks
--check`) proves each stage's lock is in step, with `npm ci --dry-run` in the
stage's Node image, and `clients/tidewell/stage-apply --check` refuses a
stage with no lock. Each Node codebase (one with a `package.json`) gets
locks the same way.

When a stage's commits change `package.json`, or a stage is added, refresh
that stage's lock (and any later stage's) and commit it:

```sh
clients/tidewell/images/locks --refresh mid-migration migrated
clients/tidewell/images/locks --check
```

`--refresh` runs `npm install --package-lock-only` in the stage's Node image
(its `NODE_BASE_IMAGE`) on the codebase's `package.json` at that stage
(its baseline with the stages' patches applied), starting from the stage's
lock or, failing that, the closest earlier stage's: what `package.json` still
allows stays as locked, so only what it changed moves. To move every
dependency to the newest that `package.json` allows, delete every stage's
lock and refresh them all, in stage order.
A stage's sweep findings can change with its lock, so a refresh is a change
to the stage like any other.

notify-svc needs no lock of the workbench's: its `go.mod` and `go.sum`, the
codebase's own and the same at every stage, fix every module and its hash,
`go build` refuses a module `go.sum` does not name, and the Go image's
`GOTOOLCHAIN=local` keeps the pinned toolchain. `make lint` proves them
complete and tidy at each stage instead (`clients/tidewell/images/locks
--check`): `go mod tidy -diff` in the image's pinned Go (the first `FROM` of
`clients/tidewell/images/notify-svc/Dockerfile`) on the codebase at the
stage, after a self-test that a `go.sum` missing a module is refused. When a
dependency changes, run `go mod tidy` with that Go release and commit both
files.

### Adding an SSH access grant to a host

Every host grant reuses `shared/ssh-grant/`, the pattern `qf-web01` set up
(Q01): a forced command that runs the product's read-only collector, exactly
as the product prints it (ADR-0006), and a stub `census` there so the
restriction is testable without the product.

1. In the host image, install `openssh-server`, delete the host keys the
   package generates, and copy in committed ones from the client's
   `throwaway-keys/` with mode 0600, with a `HostKey` line for each in
   `/etc/ssh/sshd_config.d/<host>.conf`.
2. Copy in from `shared/ssh-grant/`:
   - `sshd-grant.conf` to `/etc/ssh/sshd_config.d/grant.conf`: keys only, no
     root. Forwarding and PTYs stay allowed server-wide on purpose, so what a
     self-check proves is the grant's own restriction.
   - `census` to `/usr/local/bin/`: the stub, which prints one identifying
     line, naming its host and arguments, where the product's collector
     would run. Add the host to `compose.census.yaml`, so
     `make up CENSUS_BIN=<path>` mounts a real `census` over it.
   - `sshd-healthy` to `/usr/local/bin/`, and call it from the host's
     healthcheck.
   - `start-sshd`, run during the host's startup before its main process
     (on nginx, as a `/docker-entrypoint.d/` hook).
3. Generate each grant key into `clients/<client>/throwaway-keys/grants/`
   (`ssh-keygen -t ed25519 -N ''`) and list it in the `authorized_keys` file
   in the host's directory. A minimal grant is the line the product prints,
   with the client's name as its sweep definition gives it:

   ```
   restrict,command="/usr/local/bin/census collect --client '<client>' --stdout" ssh-ed25519 AAAA... cipher-census
   ```

   `restrict` refuses forwarding, a PTY and `~/.ssh/rc`. The trailing
   `cipher-census` is the product's key comment; the `# ...` lines above it
   name the grant. Install the file with
   `shared/ssh-grant/add-grant-account`, which creates the `larkspur`
   account the grants log in as.
4. Mount the client's `throwaway-keys/grants/` into the sweeper at
   `/workbench/grants/<client>` (once per client).
5. Prove the grants with self-checks. `grant_ssh <client> <grant> ...` in
   `checks/lib.sh` runs ssh with only that key;
   `prove_minimal_grant <client> '<client name>' <grant> larkspur@<host> <port>`
   proves the forced command runs the collector for that client, and the
   arbitrary-command, port-forwarding and PTY refusals, `<port>`
   being one a service on the host listens on (HTTP, HTTPS or SMTP)
   (`checks/quillfeather/Q01-grant-minimal.sh`,
   `checks/harrow-vale/grant-ssh.sh`).

### Adding something that changes between stages

`scripts/stage` (`make stage`, `make reset`) records the client's stage and
then runs the client's stage hooks. There are two kinds; a client may have
both.

- **A host whose configuration changes** (`hv-app01`, H01, H03 and H11;
  `hv-mail01`, H01 and H05): put a
  `stage-apply` script in `clients/<client>/hosts/<host>/`. Its presence is
  what marks the host as staged. Copy it into the image and run it on every
  start, before the host's services: it reads
  `/workbench/stages/<client>` (missing means `baseline`) and writes that
  stage's configuration. Mount the `stages` volume read-only at
  `/workbench/stages` on the host. `make stage` and `make reset` restart the
  host once the stage is recorded, and wait until it is healthy again, so a
  stage is re-applied config, and survives the container being recreated.
- **Anything else, such as commits pushed to the forge or config applied to
  a cluster**: put an executable `clients/<client>/stage-apply` in the
  client's directory. It runs on the presenter's machine, with `COMPOSE` set
  to the workbench's `docker compose` command, as `stage-apply <stage>` once
  for each stage moved through, in order, after that stage is recorded. On
  `make reset` it runs once as `stage-apply baseline` and must return what it
  changed to baseline; by then the forge has already been emptied and seeded
  again. Harrow & Vale's pushes its codebases' stage commits (see "A codebase
  that changes between stages"); Tidewell's does that, then applies its
  cluster's stage. Before recording anything, `make stage` also
  runs it as `stage-apply --check <stage>` for each stage it would move
  through; the hook exits 0 if it can apply that stage, and otherwise prints
  why and fails, and the stage is refused, unrecorded. Every hook must
  handle `--check` (Harrow & Vale's always succeeds; Tidewell's succeeds only
  for a stage whose `clients/tidewell/cluster/stages/<stage>/` exists).

A client with neither is refused by `make stage`. Self-checks of a problem
that changes between stages branch on `client_stage <client>` and assert what
the manifest says for that stage, problem or fix
(`checks/harrow-vale/H01-classical-ssh-kex.sh`). Prove each branch fails at
the wrong stage: record a stage without re-applying it, as `stage-store` can,

```sh
docker compose --project-name cipher-census-workbench --progress quiet \
  run --rm --no-deps -T stage-store sh -c 'echo mid-migration > harrow-vale'
```

and run the check.

## Contributing

If you see cryptography go wrong in real client estates, suggest it as a planted
problem with the
[Suggest a planted problem](https://github.com/Postquant-Labs/cipher-census-workbench/issues/new?template=planted-problem.yml)
form: what is wrong, the kind of host, service, codebase or config it lives
in, which fictional client it would fit, and how to prove it with ordinary
tools. The issue is public and labelled `needs-triage`: never paste real keys,
certificates, hostnames or customer details, or name a real company. A
suggestion that is taken is planted, listed in its client's manifest and given
a self-check (see "Adding a host or a planted problem").

A planted problem a published sweep missed is a product gap, with its own form
(see "Product gaps").

## Throwaway keys

Every key and certificate the workbench uses is committed, in directories
named `throwaway-keys/`, so that the product's finding IDs are the same on
every run and every machine (ADR-0002). **They protect nothing.** The
directories are allowlisted in `.gitleaks.toml` and
`.github/secret_scanning.yml`; `make lint` proves that a key outside them is
still reported.

## License

The workbench is MIT licensed (see [`LICENSE`](LICENSE)). The cipher-census
product is licensed separately and is not included.

### Credits

The unplanted codebases are other people's work, used unmodified and under
their own licenses. A project is removed if its maintainers object,
in an issue here or in any other way (ADR-0008). They are not vendored:
nothing of them is in this repository, which only names the commit to fetch.

- [dex](https://github.com/dexidp/dex), by the Dex authors, Apache License 2.0
  ([`LICENSE`](https://github.com/dexidp/dex/blob/5bd1b03ab2efb3ec20607df2b0541d7344ec86fe/LICENSE)).
- [node-oidc-provider](https://github.com/panva/node-oidc-provider), by Filip
  Skokan, MIT License
  ([`LICENSE.md`](https://github.com/panva/node-oidc-provider/blob/48924b4be24cc0b9abb2ee2a6f8fde0167b9335b/LICENSE.md)).
- [PyJWT](https://github.com/jpadilla/pyjwt), by José Padilla, MIT License
  ([`LICENSE`](https://github.com/jpadilla/pyjwt/blob/7d5ef55e42ce42221f58dc49943e92ccad1fa66a/LICENSE)).
