# Quillfeather Florist shop

The online shop for Quillfeather Florist: the bouquet catalogue, orders, the
payment provider's webhooks, and the nightly backup of the orders database to
the SFTP server at `backup.quillfeather.test`.

```sh
pip install -e .
QUILLFEATHER_DB=orders.db \
PAYMENT_WEBHOOK_PUBLIC_KEY=/etc/quillfeather/petalpay-webhook.pem \
  flask --app quillfeather_shop.app run
```

The backup runs from cron as `python -m quillfeather_shop.backup`. On its first
run it creates its SSH key at `~/.quillfeather/backup_key` and prints the
public half to add to the backup server's `authorized_keys`.
