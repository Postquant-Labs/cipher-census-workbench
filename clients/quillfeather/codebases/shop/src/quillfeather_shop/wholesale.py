"""The morning price list from Hollowmead Market, the shop's flower wholesaler.

Each morning Hollowmead Market publishes the day's prices, per stem, as a CSV
file with a signature beside it: prices-YYYY-MM-DD.csv and
prices-YYYY-MM-DD.csv.sig. The shop costs its bouquets from these prices, so
it uses a list only if Hollowmead signed it. The wholesaler's public key,
PEM-encoded, is in the file WHOLESALE_PRICE_LIST_KEY names. Check a downloaded
list with

    python -m quillfeather_shop.wholesale prices-2026-12-15.csv
"""

import csv
import io
import os
import sys
from functools import cache
from pathlib import Path

from cryptography.exceptions import InvalidSignature
from cryptography.hazmat.primitives import hashes, serialization
from cryptography.hazmat.primitives.asymmetric import padding

__all__ = ["InvalidSignature", "load_price_list", "verify_price_list"]


@cache
def wholesaler_public_key():
    path = os.environ["WHOLESALE_PRICE_LIST_KEY"]
    with open(path, "rb") as f:
        return serialization.load_pem_public_key(f.read())


def verify_price_list(data: bytes, signature: bytes) -> None:
    """Raises InvalidSignature unless Hollowmead Market signed data."""
    wholesaler_public_key().verify(
        signature,
        data,
        padding.PSS(
            mgf=padding.MGF1(hashes.SHA256()),
            salt_length=padding.PSS.DIGEST_LENGTH,
        ),
        hashes.SHA256(),
    )


def load_price_list(path: Path) -> dict[str, int]:
    """The price in pence of each stem on the list at path, once verified."""
    data = path.read_bytes()
    signature = path.with_name(path.name + ".sig").read_bytes()
    verify_price_list(data, signature)
    prices = {}
    for row in csv.DictReader(io.StringIO(data.decode("utf-8"))):
        prices[row["stem"]] = int(row["price_pence"])
    return prices


def main() -> None:
    if len(sys.argv) != 2:
        sys.exit("usage: python -m quillfeather_shop.wholesale PRICE-LIST.csv")
    path = Path(sys.argv[1])
    try:
        prices = load_price_list(path)
    except InvalidSignature:
        sys.exit(f"{path}: not signed by Hollowmead Market; do not use these prices")
    print(f"{path}: {len(prices)} stems, signed by Hollowmead Market")


if __name__ == "__main__":
    main()
