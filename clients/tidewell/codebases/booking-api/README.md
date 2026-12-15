# booking-api

Tidewell Scheduling's booking API: customers' appointments, and the session
tokens the web app signs in with. It runs in the `booking` namespace, behind
`app.tidewell.test`.

```sh
npm install
npm start
```

Signing in goes through Tidewell's SSO, which passes the account on to
`POST /sessions`; booking-api answers with a session token (a JWT, RS256),
which every other request carries as `Authorization: Bearer ...`.

Each booking has a calendar invite, `GET /bookings/:id/invite.ics`. Its link
opens the booking without signing in, so booking-api signs it, with a key it
keeps in memory (`src/invites.js`), and `GET /invites/:id` refuses a link
it did not sign.

Configuration is from the environment (`src/config.js`):

| Variable | Default | |
|---|---|---|
| `PORT` | `8080` | |
| `JWT_PRIVATE_KEY_FILE` | `config/dev-jwt.pem` | the RSA key session tokens are signed with |
| `JWT_ISSUER` | `https://app.tidewell.test` | |
| `NOTIFY_URL` | `https://notify-svc.notify.svc` | notify-svc, which sends booking webhooks |
