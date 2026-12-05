"""The bouquets the shop sells."""

from dataclasses import dataclass


@dataclass(frozen=True)
class Bouquet:
    sku: str
    name: str
    price_pence: int


BOUQUETS = {
    b.sku: b
    for b in [
        Bouquet("QF-001", "Hedgerow posy", 2800),
        Bouquet("QF-002", "Peony and eucalyptus", 4500),
        Bouquet("QF-003", "Seasonal surprise", 3500),
        Bouquet("QF-004", "White wedding", 9000),
    ]
}


def find(sku: str) -> Bouquet | None:
    return BOUQUETS.get(sku)
