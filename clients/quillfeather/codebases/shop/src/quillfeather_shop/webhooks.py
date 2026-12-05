"""Verifying webhooks from Petalpay, the shop's payment provider.

Petalpay signs each webhook body with its RSA key and sends the signature,
base64-encoded, in the Petalpay-Signature header.
"""

import base64
import os
from functools import cache

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding, rsa

__all__ = ["InvalidSignature", "verify_webhook"]


@cache
def provider_public_key() -> rsa.RSAPublicKey:
    path = os.environ["PAYMENT_WEBHOOK_PUBLIC_KEY"]
    with open(path, "rb") as f:
        key = serialization.load_pem_public_key(f.read())
    if not isinstance(key, rsa.RSAPublicKey):
        raise ValueError(f"{path}: Petalpay's webhook key should be RSA")
    return key


def verify_webhook(body: bytes, signature_header: str) -> None:
    """Raises InvalidSignature unless Petalpay signed this body."""
    try:
        signature = base64.b64decode(signature_header, validate=True)
    except ValueError:
        raise InvalidSignature("signature is not base64") from None
    provider_public_key().verify(
        signature,
        body,
        padding.PKCS1v15(),
        hashes.SHA256(),
    )
