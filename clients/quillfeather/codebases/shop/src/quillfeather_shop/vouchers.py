"""Gift vouchers, sold on the website and spent online or in the shop.

A voucher code carries the voucher's number, value and expiry date, signed
with the shop's voucher key so that nobody can make one up or change its
value. The website issues and checks codes with that key, read from the PEM
file VOUCHER_KEY names.

The till in the shop checks codes with this same module, run from a checkout
of the shop on the counter PC's own Python, where the shop's dependencies are
not installed:

    PYTHONPATH=src python3 -m quillfeather_shop.vouchers QFV-...

There, without the cryptography package, it reads the code and checks the
expiry date but cannot check the signature, and says so: confirm the voucher
number on the website before accepting it.
"""

import base64
import binascii
import datetime
import os
import sys
from dataclasses import dataclass
from functools import cache

try:
    from cryptography.exceptions import InvalidSignature
    from cryptography.hazmat.primitives import hashes, serialization
    from cryptography.hazmat.primitives.asymmetric import ec

    HAVE_CRYPTOGRAPHY = True
except ModuleNotFoundError:
    HAVE_CRYPTOGRAPHY = False

PREFIX = "QFV-"


class InvalidVoucher(ValueError):
    pass


@dataclass(frozen=True)
class Voucher:
    number: int
    value_pence: int
    expires: datetime.date

    def payload(self) -> bytes:
        return f"{self.number}:{self.value_pence}:{self.expires.isoformat()}".encode()


def _b64encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _b64decode(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


@cache
def _voucher_key():
    path = os.environ["VOUCHER_KEY"]
    with open(path, "rb") as f:
        key = serialization.load_pem_private_key(f.read(), password=None)
    if not isinstance(key, ec.EllipticCurvePrivateKey):
        raise ValueError(f"{path}: the voucher key should be an EC key")
    return key


def issue(voucher: Voucher) -> str:
    """The code to send the buyer of voucher."""
    if not HAVE_CRYPTOGRAPHY:
        raise RuntimeError("issuing vouchers needs the cryptography package")
    payload = voucher.payload()
    signature = _voucher_key().sign(payload, ec.ECDSA(hashes.SHA256()))
    return PREFIX + _b64encode(payload) + "." + _b64encode(signature)


def read(code: str, today: datetime.date | None = None) -> tuple[Voucher, bool]:
    """The voucher code stands for, and whether its signature was checked.

    Raises InvalidVoucher if the code is malformed or expired, or if its
    signature was checked and is not the shop's.
    """
    try:
        if not code.startswith(PREFIX):
            raise ValueError
        payload_part, signature_part = code[len(PREFIX) :].split(".")
        payload = _b64decode(payload_part)
        signature = _b64decode(signature_part)
        number, value_pence, expires = payload.decode().split(":")
        voucher = Voucher(
            int(number), int(value_pence), datetime.date.fromisoformat(expires)
        )
    except (ValueError, binascii.Error):
        raise InvalidVoucher("this is not a Quillfeather voucher code") from None
    if voucher.expires < (today or datetime.date.today()):
        raise InvalidVoucher(f"voucher {voucher.number} expired on {voucher.expires}")
    if HAVE_CRYPTOGRAPHY:
        try:
            _voucher_key().public_key().verify(
                signature, payload, ec.ECDSA(hashes.SHA256())
            )
        except InvalidSignature:
            raise InvalidVoucher(
                f"voucher {voucher.number} was not signed by the shop"
            ) from None
    return voucher, HAVE_CRYPTOGRAPHY


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: python3 -m quillfeather_shop.vouchers VOUCHER-CODE")
    try:
        voucher, checked = read(sys.argv[1])
    except InvalidVoucher as e:
        sys.exit(f"Do not accept: {e}")
    print(
        f"Voucher {voucher.number}: £{voucher.value_pence / 100:.2f},"
        f" valid until {voucher.expires:%d %B %Y}"
    )
    if not checked:
        print("Signature not checked here: confirm the number on the website.")


if __name__ == "__main__":
    main()
