# Quillfeather Florist: planted-problem manifest

DRAFT for review.

Quillfeather Florist is a fictional small business with one web host and one shop codebase, which Larkspur Managed IT looks after. It has one stage. Its story is the access grant.

**Access grants**
- `grant-overprivileged`: an SSH key with no forced command, as a busy client would hand over. The product must **refuse** it and print the minimal `authorized_keys` line to use instead.
- `grant-minimal`: the corrected, forced-command key. The sweep then runs.
- A repository token for the `quillfeather` organization on the workbench forge.

## Planted problems

| ID | What is wrong | Where |
|---|---|---|
| Q01 | The offered SSH grant is over-privileged, so the product refuses it. This is a grant problem, not a crypto problem. | `grants/grant-overprivileged` |
| Q02 | nginx accepts TLS 1.0 and 1.1. | `qf-web01` `nginx.conf`; endpoint `shop.quillfeather.test` |
| Q03 | The site certificate has an RSA-2048 key. | `qf-web01` |
| Q04 | Backups to SFTP authenticate with an RSA key generated in code. | `shop` (Python), backup job |
| Q05 | Payment-provider webhooks are verified with RSA PKCS#1 v1.5. | `shop` (Python), webhook handler |
