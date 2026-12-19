# Quillfeather Florist: planted-problem manifest

DRAFT for review.

Quillfeather Florist is a fictional small business with one web host and one shop codebase, which Larkspur Managed IT looks after. It has one stage. Its story is the access grant.

**Access grants**
- `grant-overprivileged`: an SSH key with no forced command, as a busy client would hand over. The product must **refuse** it and print the minimal `authorized_keys` line to use instead.
- `grant-minimal`: the corrected, forced-command key, installed with the line the product prints for client `Quillfeather Florist` (workbench ADR-0006). The sweep then runs.
- A repository token for the `quillfeather` organization on the workbench forge, read-only: it clones the `shop` codebase and `pyjwt` (an unplanted codebase) and is refused a push.

**Stages:** `baseline` only. Every planted problem is present at every sweep. Asking to stage Quillfeather to `baseline` changes nothing, and any other stage is refused.

## Unplanted codebase

The JWT library Quillfeather's shop relies on is [jpadilla/pyjwt](https://github.com/jpadilla/pyjwt) (Python, MIT), on the forge as `quillfeather/pyjwt`, unmodified, at the commit `clients/unplanted-codebases` pins. Nothing is planted in it: its findings are real (the RS*, PS*, ES* (ES256K among them) and EdDSA JWT algorithms and HMAC, through the cryptography package imported inside a `try/except ModuleNotFoundError` guard; RSA, EC and Ed25519 test key files), and are not listed here. It is swept through the same repository token, apart from the client's own estate (`sweeps/unplanted.yaml`, ADR-0010), and does not change, as Quillfeather has one stage.

## Planted problems

"Detected by product" is from the latest published sweep in the [sweep log](../../docs/sweep-log.md): sweep 1, with census 0.1.0. It is `yes`; `no` plus a link to the gap's public product-gap issue in this repository, never to the private product repository; or `unknown` for a problem no published sweep has included yet. A gap is never dropped from the manifest (ADR-0004), and its issue closes only when a published sweep detects the planted problem (ADR-0007).

| ID | What is wrong | Where | Detected by product |
|---|---|---|---|
| Q01 | The offered SSH grant is over-privileged, so the product refuses it. This is a grant problem, not a crypto problem. | `throwaway-keys/grants/grant-overprivileged`; `qf-web01` `~larkspur/.ssh/authorized_keys` | yes |
| Q02 | nginx accepts TLS 1.0 and 1.1. | `qf-web01` `nginx.conf`; endpoint `shop.quillfeather.test` | yes |
| Q03 | The site certificate has an RSA-2048 key. | `qf-web01` | yes |
| Q04 | Backups to SFTP authenticate with an RSA key generated in code. | `shop` (Python), backup job: `src/quillfeather_shop/backup.py`, `generate_backup_key()` and `upload_backup()` | yes |
| Q05 | Payment-provider webhooks are verified with RSA PKCS#1 v1.5. | `shop` (Python), webhook handler: `src/quillfeather_shop/webhooks.py`, `verify_webhook()` with the key from `provider_public_key()` | yes |
| Q06 | Partner florists' keys, which sign their delivery confirmations, must be RSA: the shop refuses any other kind of key. The module names RSA only through the public-key type, imported by name from the RSA submodule (`from cryptography.hazmat.primitives.asymmetric.rsa import RSAPublicKey`), never through the `rsa` module itself. | `shop` (Python), partner keys: `src/quillfeather_shop/partners.py`, the import of `RSAPublicKey` and `load_partner_key()` | unknown |
| Q07 | Gift vouchers are signed when sold, and checked when spent, with ECDSA. The module imports EC (`from cryptography.hazmat.primitives.asymmetric import ec`) only inside a `try` whose `except ModuleNotFoundError` clears a flag, `HAVE_CRYPTOGRAPHY`, so that the till can run it without the cryptography package; it signs and verifies only when that flag is set. | `shop` (Python), gift vouchers: `src/quillfeather_shop/vouchers.py`, the guarded import, `issue()` and `read()` | unknown |
| Q08 | The wholesaler's daily price list is verified with an RSA-PSS signature (SHA-256) before the shop costs its bouquets from it. The key is the wholesaler's RSA public key, loaded from the PEM file that `WHOLESALE_PRICE_LIST_KEY` names, and is used only through its own `verify()` method with `padding.PSS`. That the key is RSA is a fact of the configured key and of the PSS call, which only RSA keys accept; the module never checks the key's type. Nothing in the module names RSA: it imports only `padding` from the asymmetric package (`from cryptography.hazmat.primitives.asymmetric import padding`), never the `rsa` module or an RSA type, and generates no key. | `shop` (Python), wholesale price list: `src/quillfeather_shop/wholesale.py`, `verify_price_list()` with the key from `wholesaler_public_key()` | unknown |
| Q09 | The link to each order's status page, emailed to the customer, is signed with ECDSA (P-256, SHA-256) and checked when it is followed. The module imports the ECDSA class by name from the EC submodule (`from cryptography.hazmat.primitives.asymmetric.ec import ECDSA`), as JWT libraries write ES256, and calls it bare: `key.sign(payload, ECDSA(hashes.SHA256()))`. It never imports or names the `ec` module itself, so no `ec.` qualifier appears. Otherwise it is the detected form: `hashes` and `serialization` imported as Q04 and Q05 do, and the key loaded from the PEM file that `ORDER_LINK_KEY` names. Q07 also signs with ECDSA, but imports the `ec` module, inside a guard, and writes `ec.ECDSA(...)` and `ec.EllipticCurvePrivateKey` to check the key's type; Q09 has no guard, and checks no key type, since that would name `ec` again, so the class imported by name is its one difference from the detected form. Q06 imports an RSA type by name in the same way, but only to check a key's type. The key is the throwaway `throwaway-keys/shop/order-links.key`, which is not in the codebase. | `shop` (Python), order-status links: `src/quillfeather_shop/order_links.py`, the import of `ECDSA`, `sign_link()` and `order_for()` | unknown |
