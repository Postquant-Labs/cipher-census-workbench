'use strict';

const express = require('express');
const config = require('./config');
const bookings = require('./bookings');
const tokens = require('./auth/tokens');
const { requireSession } = require('./auth/middleware');
const { version } = require('../package.json');

const app = express();
app.use(express.json());

app.get('/healthz', (req, res) => res.send('ok'));

// What is running, for the status page: the release, the commit it was built
// from (REVISION, which the image build sets) and the runtime under it.
app.get('/version', (req, res) => {
  res.json({
    version,
    revision: process.env.REVISION || null,
    node: process.versions.node,
    openssl: process.versions.openssl,
  });
});

// Tidewell's SSO sits in front of /sessions and passes on who signed in.
app.post('/sessions', (req, res) => {
  const id = req.get('x-auth-request-user');
  if (!id) {
    return res.status(401).json({ error: 'not signed in' });
  }
  const account = {
    id,
    name: req.get('x-auth-request-preferred-username') || id,
    roles: ['customer'],
  };
  return res.status(201).json({ token: tokens.issue(account) });
});

app.get('/bookings', requireSession, (req, res) => {
  res.json(bookings.listFor(req.session.sub));
});

app.post('/bookings', requireSession, async (req, res) => {
  const booking = bookings.create(req.session.sub, req.body);
  // notify-svc sends the booking's webhooks. It verifies the caller's session
  // token too.
  try {
    await fetch(`${config.notifyUrl}/events`, {
      method: 'POST',
      headers: {
        authorization: `Bearer ${req.sessionToken}`,
        'content-type': 'application/json',
      },
      body: JSON.stringify({ type: 'booking.created', booking }),
    });
  } catch (err) {
    console.error(`notify-svc: ${err.message}`);
  }
  res.status(201).json(booking);
});

app.listen(config.port, () => {
  console.log(`booking-api listening on :${config.port}`);
});
