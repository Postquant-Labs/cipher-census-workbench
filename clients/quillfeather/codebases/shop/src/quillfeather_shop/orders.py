"""Orders, kept in a small SQLite database."""

import os
import sqlite3
from pathlib import Path

DB_PATH = Path(os.environ.get("QUILLFEATHER_DB", "orders.db"))

SCHEMA = """
CREATE TABLE IF NOT EXISTS orders (
    id INTEGER PRIMARY KEY,
    sku TEXT NOT NULL,
    recipient TEXT NOT NULL,
    deliver_on TEXT NOT NULL,
    status TEXT NOT NULL DEFAULT 'awaiting payment',
    payment_ref TEXT
)
"""


def connect() -> sqlite3.Connection:
    db = sqlite3.connect(DB_PATH)
    db.execute(SCHEMA)
    return db


def place(sku: str, recipient: str, deliver_on: str) -> int:
    with connect() as db:
        cur = db.execute(
            "INSERT INTO orders (sku, recipient, deliver_on) VALUES (?, ?, ?)",
            (sku, recipient, deliver_on),
        )
        return cur.lastrowid


def mark_paid(order_id: int, payment_ref: str) -> None:
    with connect() as db:
        db.execute(
            "UPDATE orders SET status = 'paid', payment_ref = ? WHERE id = ?",
            (payment_ref, order_id),
        )
