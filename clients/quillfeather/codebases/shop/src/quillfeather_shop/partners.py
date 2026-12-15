"""Partner florists' keys, for the Bloomline relay.

Orders for delivery outside Quillfeather's own area go through the Bloomline
relay to a partner florist near the recipient. Each partner signs its delivery
confirmations with its RSA key, and the relay accepts them only from keys the
shop has registered there. A partner sends its public key, PEM-encoded, when
it joins; check it, and get the fingerprint to register, with

    python -m quillfeather_shop.partners partner-key.pem
"""

import sys
from pathlib import Path

from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric.rsa import RSAPublicKey

# The shortest key Bloomline registers.
MIN_KEY_SIZE = 2048


def load_partner_key(path: Path) -> RSAPublicKey:
    key = serialization.load_pem_public_key(path.read_bytes())
    if not isinstance(key, RSAPublicKey):
        raise ValueError(f"{path}: Bloomline registers only RSA keys for partners")
    if key.key_size < MIN_KEY_SIZE:
        raise ValueError(
            f"{path}: a {key.key_size}-bit key is too short for Bloomline,"
            f" which needs {MIN_KEY_SIZE} bits or more"
        )
    return key


def fingerprint(key: RSAPublicKey) -> str:
    """The key's fingerprint as Bloomline shows it: SHA-256 of its DER form."""
    digest = hashes.Hash(hashes.SHA256())
    digest.update(
        key.public_bytes(
            serialization.Encoding.DER,
            serialization.PublicFormat.SubjectPublicKeyInfo,
        )
    )
    return "SHA256:" + digest.finalize().hex(":")


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: python -m quillfeather_shop.partners PARTNER-KEY.pem")
    path = Path(sys.argv[1])
    try:
        key = load_partner_key(path)
    except ValueError as e:
        sys.exit(str(e))
    print(f"Register this {key.key_size}-bit key with Bloomline as:")
    print(fingerprint(key))


if __name__ == "__main__":
    main()
