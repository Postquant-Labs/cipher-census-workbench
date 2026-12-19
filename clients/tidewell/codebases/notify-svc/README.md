# notify-svc

Tidewell Scheduling's notification service: it sends booking events to the
webhook endpoints Tidewell's customers register. It runs in the `notify`
namespace, and only booking-api calls it, inside the cluster.

```sh
go build .
./notify-svc
```

- **Callers** connect over mutual TLS, with the `notify-mtls` Secret mounted
  at `/etc/notify-mtls` (`tls.crt`, `tls.key`, `ca.crt`), and send the
  session token booking-api issued (RS256, verified with go-jose).
- **Webhooks** are encrypted to each subscriber's registered public key
  (`internal/webhook/seal.go`) and posted to its endpoint as a JSON envelope.
- **Receipts**: each delivered webhook gets a receipt, signed with a
  post-quantum key notify-svc makes at start (Dilithium, from Cloudflare's
  CIRCL; `internal/webhook/receipt.go`), and logged with it. The receipt
  key's public half is logged at start.

**Delivery log.** notify-svc writes each event it takes, and what became of
each subscriber's copy, to its delivery log (JSON lines, `DELIVERY_LOG`). For
a support ticket, the operations team exports it from the running service:

```sh
kubectl -n notify exec deploy/notify-svc -- /notify-svc export-deliveries OPS-1234
```

The export is sealed to the operations team's X25519 public key
(`internal/export/seal.go`; X25519, HKDF-SHA256, ChaCha20-Poly1305), so it
can go into the ticket as it is: only the team's private key opens it.

**SMS reminders.** The SMS sender worker sends booking reminders through the
SMS provider, taking jobs off a queue it shares with other services. Each job
holds a customer's phone number, so it is sealed to the worker's public key
with HPKE (`internal/sms/seal.go`; the standard library's `crypto/hpke`,
ML-KEM-768 + X25519, HKDF-SHA256, ChaCha20-Poly1305). To send one by hand,
seal it and put the output on the queue:

```sh
kubectl -n notify exec deploy/notify-svc -- /notify-svc sms-job +15555550100 'Your booking is tomorrow at 10:00'
```

Configuration is from the environment (`main.go`):

| Variable | Default |
|---|---|
| `LISTEN` | `:8443` |
| `MTLS_DIR` | `/etc/notify-mtls` |
| `BOOKING_JWT_PUBLIC_KEY_FILE` | `/etc/booking-jwt/public.pem` |
| `JWT_ISSUER` | `https://app.tidewell.test` |
| `SUBSCRIPTIONS_FILE` | `/etc/notify/subscriptions.json` |
| `DELIVERY_LOG` | `/var/lib/notify/deliveries.jsonl` |
