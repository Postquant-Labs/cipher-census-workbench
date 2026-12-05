# cipher-census workbench

Real, running software and real codebases belonging to fictional clients, with
planted problems, against which the licensed cipher-census product is
demonstrated in public. The fictional service provider, Larkspur Managed IT,
runs the clients' systems and operates the product from the **sweeper**, a
container on the workbench's network.

The product itself is licensed separately and is **not** in this repository.
Nothing here runs it: every planted problem is proved by a **self-check** that
uses ordinary tools (`openssl` and `ssh` today; later `ssh-keyscan`,
`keytool`, `kubectl`).

- Terms: [`GLOSSARY.md`](GLOSSARY.md)
- Design: [`docs/design.md`](docs/design.md) and decisions in [`docs/adr/`](docs/adr/)
- Planted-problem manifests: `clients/<client>/MANIFEST.md`

## Running it

You need Docker with the compose plugin. Nothing else is installed on your
machine, and nothing on it is edited: `.test` names resolve only inside the
workbench network, and no ports are published.

```sh
make up      # build and start the hosts and the sweeper; waits until healthy
make check   # run every self-check from the sweeper
make check ONLY="Q02 Q03"   # run only some, by manifest ID or prefix
make down    # remove containers, networks and volumes; fails if any are left
make lint    # secret scan (gitleaks, via Docker) with an allowlist self-test
make logs    # container logs
make help    # list targets
```

To look around from the sweeper:

```sh
docker compose --project-name cipher-census-workbench exec sweeper bash
openssl s_client -connect shop.quillfeather.test:443 -tls1 -cipher 'DEFAULT:@SECLEVEL=0'
```

OpenSSL 3 refuses TLS 1.0 and 1.1 above security level 0, so both the hosts
that plant legacy protocols and the sweeper's client use `@SECLEVEL=0`.

Set `PROJECT=<name>` on any target to run a second copy side by side (for
example in another git worktree).

CI (`.github/workflows/ci.yml`) runs `make lint` and `make up && make check`
on every pull request and push to `main`, then `make down`.

## What's running

| Client | Host | Names on the network | Planted problems |
|---|---|---|---|
| Quillfeather Florist | `qf-web01` (nginx, sshd) | `shop.quillfeather.test` | Q01, Q02, Q03 |

The other fictional clients (Harrow & Vale Logistics, Tidewell Scheduling) and
the forge are not built yet; their manifests describe what is planned.

## Layout

```
compose.yaml                   every host and the sweeper, on the `workbench` network
Makefile                       up / down / check / lint
sweeper/                       the sweeper image (ordinary tools only)
shared/ssh-grant/              the forced-command SSH grant pattern, shared by hosts
checks/run.sh                  finds and runs the self-checks, inside the sweeper
checks/lib.sh                  shared helpers for self-checks
checks/<client>/<ID>-<slug>.sh one self-check per planted problem
clients/<client>/MANIFEST.md   the planted-problem manifest
clients/<client>/hosts/<host>/ a host's Dockerfile and config
clients/<client>/throwaway-keys/  committed keys and certificates (ADR-0002)
clients/<client>/throwaway-keys/grants/  the client's SSH grant keys, mounted in the sweeper
scripts/secret-scan.sh         gitleaks, with an allowlist self-test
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
   when the planted problem is present. A problem with an access grant also
   gets a check that the corrected grant the product asks for is in place
   (`Q01-grant-minimal.sh`), so the demo's second sweep is proved too. Write it first and watch it fail, then
   plant the problem.

### Adding an SSH access grant to a host

Every host grant reuses `shared/ssh-grant/`, the pattern `qf-web01` set up
(Q01): a forced command that runs the product's read-only collector, and a
stub collector there so the restriction is testable without the product.

1. In the host image, install `openssh-server`, delete the host keys the
   package generates, and copy in committed ones from the client's
   `throwaway-keys/` with mode 0600, with a `HostKey` line for each in
   `/etc/ssh/sshd_config.d/<host>.conf`.
2. Copy in from `shared/ssh-grant/`:
   - `sshd-grant.conf` to `/etc/ssh/sshd_config.d/grant.conf`: keys only, no
     root. Forwarding and PTYs stay allowed server-wide on purpose, so what a
     self-check proves is the grant's own restriction.
   - `cipher-census-collector` to `/usr/local/bin/`: the stub, which prints
     one identifying line where the product's collector would run.
   - `sshd-healthy` to `/usr/local/bin/`, and call it from the host's
     healthcheck.
   - `start-sshd`, run during the host's startup before its main process
     (on nginx, as a `/docker-entrypoint.d/` hook).
3. Generate each grant key into `clients/<client>/throwaway-keys/grants/`
   (`ssh-keygen -t ed25519 -N ''`) and list it in the `authorized_keys` file
   in the host's directory. A minimal grant carries exactly these options:

   ```
   command="/usr/local/bin/cipher-census-collector",no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,no-user-rc ssh-ed25519 AAAA...
   ```

   They are spelled out rather than written as `restrict`, so the line shows
   what the grant cannot do and each restriction can be dropped to prove its
   self-check catches it. Install the file with
   `shared/ssh-grant/add-grant-account`, which creates the `larkspur`
   account the grants log in as.
4. Mount the client's `throwaway-keys/grants/` into the sweeper at
   `/workbench/grants/<client>` (once per client).
5. Prove the grants with self-checks. `grant_ssh <client> <grant> ...` in
   `checks/lib.sh` runs ssh with only that key;
   `checks/quillfeather/Q01-grant-minimal.sh` proves the forced command and
   the port-forwarding and PTY refusals.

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
