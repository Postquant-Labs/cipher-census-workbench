# Harrow & Vale Logistics: planted-problem manifest

DRAFT for review.

Harrow & Vale Logistics is a fictional freight company with a legacy, host-based estate that Larkspur Managed IT runs. Its "hosts" are containers running real sshd, Tomcat and Postfix. They are not VMs (workbench decision Q14).

**Access grants**
- A forced-command SSH key on `hv-app01` and `hv-mail01`.
- A repository token for the `harrow-vale` organization on the workbench forge.

**Stages:** `baseline` → `mid-migration` → `migrated`

## Planted problems

| ID | What is wrong | Where | Present in | What changes |
|---|---|---|---|---|
| H01 | sshd key exchange is classical only. | `hv-app01`, `hv-mail01` `sshd_config` | baseline | `mlkem768x25519-sha256` added first at `mid-migration` (an improved finding). |
| H02 | The SSH host keys are RSA. Blocked: SSH has no post-quantum host-key algorithm in common use. | `/etc/ssh/ssh_host_rsa_key` on both hosts | all | None. |
| H03 | The Tomcat connector accepts TLS 1.0 and 1.1. | `hv-app01` `server.xml`; endpoint `dispatch.harrowvale.test:8443` | baseline | Legacy protocols are disabled at `mid-migration` (a resolved finding). |
| H04 | The Tomcat keystore holds an RSA-2048 certificate. | `hv-app01` JKS keystore | all | None. |
| H05 | Postfix uses 1024-bit finite-field DH parameters. | `hv-mail01` `/etc/postfix/dh1024.pem` | baseline, mid-migration | Removed at `migrated`. |
| H06 | EDI messages are signed with SHA1withRSA. | `dispatch` (Java) | baseline | The digest moves to SHA256withRSA at `mid-migration`. RSA stays, blocked by trading-partner (peer) compatibility. |
| H07 | Customer-portal sessions use ECDH P-384. | `portal` (C#) | all | None. |
| H08 | A client-auth PKCS#12 file is committed, with its password in config (secret exposure). | `portal/certs/client-auth.pfx`, `appsettings.json` | baseline, mid-migration | Removed at `migrated`. |
| H09 | Bouncy Castle is in the dependency manifest (info). | `dispatch/pom.xml` | all | None. |
| H10 | `known_hosts` on `hv-app01` names `hv-ftp01`. That host runs on the workbench but is in no grant, so it is a **discovered target**. | `hv-app01` | all | None. |

## Open question

H05, and STARTTLS on `hv-mail01`, may be outside what the product detects today. See workbench design question Q24.
