# Harrow & Vale Logistics: planted-problem manifest

DRAFT for review.

Harrow & Vale Logistics is a fictional freight company with a legacy, host-based estate that Larkspur Managed IT runs. Its "hosts" are containers running real sshd, Tomcat and Postfix. They are not VMs (workbench decision Q14).

**Access grants**
- A forced-command SSH key on `hv-app01` and `hv-mail01`, installed with the line the product prints for client `Harrow & Vale Logistics` (workbench ADR-0006).
- A repository token for the `harrow-vale` organization on the workbench forge.

**Stages:** `baseline` → `mid-migration` → `migrated`

## Planted problems

"Detected by product" is from the latest published sweep in the [sweep log](../../docs/sweep-log.md): sweep 1, with census 0.1.0. It is `yes`; `no` plus a link to the gap's public product-gap issue in this repository, never to the private product repository; or `unknown` for a problem no published sweep has included yet. A gap is never dropped from the manifest (ADR-0004), and its issue closes only when a published sweep detects the planted problem (ADR-0007).

| ID | What is wrong | Where | Present in | What changes | Detected by product |
|---|---|---|---|---|---|
| H01 | sshd key exchange is classical only. | `hv-app01`, `hv-mail01` `sshd_config` | baseline | `mlkem768x25519-sha256` added first at `mid-migration` (an improved finding). | yes |
| H02 | The SSH host keys are RSA. Blocked: SSH has no post-quantum host-key algorithm in common use. | `/etc/ssh/ssh_host_rsa_key` on both hosts | all | None. | yes |
| H03 | The Tomcat connector accepts TLS 1.0 and 1.1. | `hv-app01` `server.xml`; endpoint `dispatch.harrowvale.test:8443` | baseline | Legacy protocols are disabled at `mid-migration` (a resolved finding). | yes |
| H04 | The Tomcat keystore holds an RSA-2048 certificate. | `hv-app01` JKS keystore | all | None. | yes |
| H05 | Postfix uses 1024-bit finite-field DH parameters. | `hv-mail01` `/etc/postfix/dh1024.pem` | baseline, mid-migration | Removed at `migrated`. | yes |
| H06 | EDI messages are signed with SHA1withRSA. | `dispatch` (Java) | baseline | The digest moves to SHA256withRSA at `mid-migration`. RSA stays, blocked by trading-partner (peer) compatibility. | yes |
| H07 | Customer-portal sessions use ECDH P-384. | `portal` (C#) | all | None. | yes |
| H08 | A client-auth PKCS#12 file is committed, with its password in config (secret exposure). | `portal/certs/client-auth.pfx`, `appsettings.json` | baseline, mid-migration | Removed at `migrated`. | yes |
| H09 | Bouncy Castle is in the dependency manifest (info). | `dispatch/pom.xml` | all | None. | yes |
| H10 | The system-wide `known_hosts` on `hv-app01` names `hv-ftp01`, and is world-readable, so the collector can read it through the grant. That host runs on the workbench but is in no grant, so it is a **discovered target**. | `hv-app01` `/etc/ssh/ssh_known_hosts` | all | None. | yes |
| H11 | The Tomcat connector accepts TLS 1.2 cipher suites with static-RSA key exchange (`TLS_RSA_*`), which have no forward secrecy. They are kept for an old trading partner. | `hv-app01` `server.xml` and the JVM's `java.security`; endpoint `dispatch.harrowvale.test:8443` | baseline, mid-migration | Still accepted at `mid-migration`, after H03's legacy protocols go. The connector refuses them at `migrated` (a resolved finding); the JVM's `java.security` still allows them. | unknown |
| H12 | A vendor's agent, the Tallowquill print agent (a fictional vendor), ships its own Java keystore, holding an RSA-2048 key and a certificate made by the vendor's own CA. Blocked: the client neither made the keystore nor can change it, so the fix is the vendor's. The installer left it world-readable, so the collector can read it through the grant; the agent listens on no port, so nothing else shows it. | `hv-app01` `/opt/tallowquill/print-agent/conf/print-agent.jks` | all | None. | unknown |

H01, H03 and H05 were once thought to be outside what the product detects. Sweep 1 detected all three, and their stage changes. They stay planted whatever a sweep detects (ADR-0004).

`hv-mail01`'s STARTTLS certificate has an RSA-2048 key. That is not a planted problem of its own: TLS 1.2's DHE cipher suites, through which H05 shows, all authenticate with RSA. A sweep may still report it.

## Unplanted codebase

The login for Harrow & Vale's customer portal is [panva/node-oidc-provider](https://github.com/panva/node-oidc-provider) (Node, MIT), on the forge as `harrow-vale/node-oidc-provider`, unmodified, at the commit `clients/unplanted-codebases` pins. Nothing is planted in it: its findings are real (RS*, ES256, EdDSA and ECDH-ES; its ML-DSA code is a post-quantum negative control), and are not listed here. It is swept through the same repository token, and does not change between stages. Its self-check, `checks/harrow-vale/unplanted-node-oidc-provider.sh`, proves with that token that the forge's `HEAD` is `main` at the pinned commit, its only ref, with the project's MIT license; `grant-repo-token.sh` clones it with `dispatch` and `portal` and lists only those three.
