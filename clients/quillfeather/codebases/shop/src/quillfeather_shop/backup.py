"""Nightly backup of the orders database to the SFTP server.

Run from cron as `python -m quillfeather_shop.backup`. The first run creates
the backup's SSH key and prints its public half, to be added to the backup
server's authorized_keys.
"""

import datetime
import os
import shutil
import tempfile
from pathlib import Path

import paramiko
from cryptography.hazmat.primitives import serialization
from cryptography.hazmat.primitives.asymmetric import rsa

from .orders import DB_PATH

BACKUP_HOST = os.environ.get("BACKUP_HOST", "backup.quillfeather.test")
BACKUP_USER = os.environ.get("BACKUP_USER", "shop")
KEY_PATH = Path.home() / ".quillfeather" / "backup_key"


def generate_backup_key(path: Path) -> None:
    """Creates the backup's SSH key at path and prints its public half."""
    key = rsa.generate_private_key(public_exponent=65537, key_size=2048)
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(
        key.private_bytes(
            serialization.Encoding.PEM,
            serialization.PrivateFormat.TraditionalOpenSSL,
            serialization.NoEncryption(),
        )
    )
    path.chmod(0o600)
    public = key.public_key().public_bytes(
        serialization.Encoding.OpenSSH, serialization.PublicFormat.OpenSSH
    )
    print(f"Add this key to {BACKUP_USER}@{BACKUP_HOST}'s authorized_keys:")
    print(public.decode(), "quillfeather-shop-backup")


def upload_backup(snapshot: Path) -> None:
    """Uploads snapshot to the SFTP server, authenticating with the backup key."""
    pkey = paramiko.RSAKey.from_private_key_file(str(KEY_PATH))
    transport = paramiko.Transport((BACKUP_HOST, 22))
    try:
        transport.connect(username=BACKUP_USER, pkey=pkey)
        sftp = paramiko.SFTPClient.from_transport(transport)
        sftp.put(str(snapshot), f"backups/{snapshot.name}")
    finally:
        transport.close()


def main() -> None:
    if not KEY_PATH.exists():
        generate_backup_key(KEY_PATH)
    stamp = datetime.date.today().isoformat()
    with tempfile.TemporaryDirectory() as tmp:
        snapshot = Path(tmp) / f"orders-{stamp}.db"
        shutil.copyfile(DB_PATH, snapshot)
        upload_backup(snapshot)


if __name__ == "__main__":
    main()
