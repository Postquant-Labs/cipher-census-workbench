"""Order-status links, emailed to customers.

The confirmation email for each order carries a link to its status page, so
that the customer can follow the delivery without an account. The link holds
the order number and the date it stops working, signed with the shop's link
key so that nobody can read another customer's order by changing the number.
The key is read from the PEM file ORDER_LINK_KEY names.

To resend a customer's link by hand:

    python -m quillfeather_shop.order_links ORDER-ID
"""

import base64
import binascii
import datetime
import os
import sys
from functools import cache

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric.ec import ECDSA

BASE_URL = "https://shop.quillfeather.test/orders/status/"
VALID_FOR = datetime.timedelta(days=60)


class InvalidLink(ValueError):
    pass


def _b64encode(data: bytes) -> str:
    return base64.urlsafe_b64encode(data).rstrip(b"=").decode()


def _b64decode(text: str) -> bytes:
    return base64.urlsafe_b64decode(text + "=" * (-len(text) % 4))


@cache
def _link_key():
    with open(os.environ["ORDER_LINK_KEY"], "rb") as f:
        return serialization.load_pem_private_key(f.read(), password=None)


def sign_link(order_id: int, today: datetime.date | None = None) -> str:
    """The status link to email the customer of order_id."""
    expires = (today or datetime.date.today()) + VALID_FOR
    payload = f"{order_id}:{expires.isoformat()}".encode()
    signature = _link_key().sign(payload, ECDSA(hashes.SHA256()))
    return BASE_URL + _b64encode(payload) + "." + _b64encode(signature)


def order_for(token: str, today: datetime.date | None = None) -> int:
    """The order a status link's token stands for.

    Raises InvalidLink if the token is malformed, has expired, or was not
    signed with the shop's link key.
    """
    try:
        payload_part, signature_part = token.split(".")
        payload = _b64decode(payload_part)
        signature = _b64decode(signature_part)
        _link_key().public_key().verify(signature, payload, ECDSA(hashes.SHA256()))
        order_id, expires = payload.decode().split(":")
        order_id, expires = int(order_id), datetime.date.fromisoformat(expires)
    except (ValueError, binascii.Error, InvalidSignature):
        raise InvalidLink("this is not a Quillfeather order-status link") from None
    if expires < (today or datetime.date.today()):
        raise InvalidLink(f"the link for order {order_id} expired on {expires}")
    return order_id


def main() -> None:
    if len(sys.argv) != 2 or not sys.argv[1].isdigit():
        sys.exit("usage: python -m quillfeather_shop.order_links ORDER-ID")
    print(sign_link(int(sys.argv[1])))


if __name__ == "__main__":
    main()
