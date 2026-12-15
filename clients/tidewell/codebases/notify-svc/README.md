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

Configuration is from the environment (`main.go`):

| Variable | Default |
|---|---|
| `LISTEN` | `:8443` |
| `MTLS_DIR` | `/etc/notify-mtls` |
| `BOOKING_JWT_PUBLIC_KEY_FILE` | `/etc/booking-jwt/public.pem` |
| `JWT_ISSUER` | `https://app.tidewell.test` |
| `SUBSCRIPTIONS_FILE` | `/etc/notify/subscriptions.json` |
