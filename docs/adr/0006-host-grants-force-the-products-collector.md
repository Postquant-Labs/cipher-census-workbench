# Every host grant forces the product's own collector line

Date: 2026-12-06
Status: Accepted

Every minimal SSH access grant on the workbench (Quillfeather's `grant-minimal` on `qf-web01`, Harrow & Vale's `grant-collector` on `hv-app01` and `hv-mail01`) is the exact `authorized_keys` line the product prints when it refuses a grant (product [ADR-0018](https://github.com/Postquant-Labs/cipher-census-rust/blob/main/docs/adr/0018-ssh-grant-shell-check.md), under [ADR-0015](https://github.com/Postquant-Labs/cipher-census-rust/blob/main/docs/adr/0015-read-only-access-grants.md)):

```
restrict,command="/usr/local/bin/census collect --client '<client>' --stdout" <public key> cipher-census
```

`<client>` is the client's name as its sweep definition gives it (`Quillfeather Florist`, `Harrow & Vale Logistics`): the collector names its client in the evidence bundle, and the product refuses a bundle of another client. The product's contract, as far as the workbench depends on it:

- **Path and arguments.** The binary is `census`, installed at `/usr/local/bin/census`; the forced command runs `census collect --client '<client>' --stdout`, which writes one evidence bundle to stdout and no file.
- **`SSH_ORIGINAL_COMMAND`.** The product asks for a shell and sends no command, so nothing dispatches on `SSH_ORIGINAL_COMMAND`; the forced command ignores it. A PTY must be refused, and stdout must be the bundle alone (ADR-0018 has the details).
- **What `restrict` adds.** No PTY and no port, agent or X11 forwarding, and no `~/.ssh/rc`. `restrict` is what closes forwarding.

The workbench ships a stub at `/usr/local/bin/census` (`shared/ssh-grant/census`) that prints one line naming its host and the arguments it was given, so the self-checks prove each grant runs the collector for its own client without the product. `make up CENSUS_BIN=<path>` mounts a locally built `census` over the stub on those hosts (`compose.census.yaml`). The binary is licensee-only (product [ADR-0014](https://github.com/Postquant-Labs/cipher-census-rust/blob/main/docs/adr/0014-licensee-only-source-and-one-license.md)): the workbench never commits or fetches it.

This replaces the first grant pattern (#3), which forced `/usr/local/bin/cipher-census-collector` with the restrictions spelled out one by one. That path was chosen before the product decided its own, and the product refused it (#14).

## Considered options

- **Keep the restrictions spelled out** (`no-port-forwarding,no-agent-forwarding,no-X11-forwarding,no-pty,no-user-rc`) to show what the grant cannot do: rejected. The grant should be what a client installs from the product's refusal, and `restrict` also covers restrictions OpenSSH adds later.
- **A wrapper that dispatches on `SSH_ORIGINAL_COMMAND`**: rejected. The product never sends one, and the line it prints has none.

## Consequences

- The self-checks (`prove_minimal_grant` in `checks/lib.sh`) prove the stub's line names the right client and arguments, and still that an arbitrary command, port forwarding and a PTY are refused. With a real `census` mounted, they accept one evidence bundle of that client and host instead.
- A client renamed in its sweep definition must be renamed in its grants' forced commands.
- If the product changes the line it prints, this ADR and every host's `authorized_keys` change with it.
