'use strict';

// Session tokens: the JWTs booking-api issues when someone signs in through
// Tidewell's SSO, which the web app sends back on every request. notify-svc
// verifies the same tokens on the calls booking-api makes to it.

const jwt = require('jsonwebtoken');
const config = require('../config');

// jsonwebtoken signs with RSA, ECDSA and HMAC only. No release of it (or of
// go-jose, which notify-svc verifies with) offers a post-quantum signature
// yet, so tokens stay RS256 until one does.
const ALGORITHM = 'RS256';

// How long a session token is good for.
const LIFETIME = '24h';

function issue(account) {
  return jwt.sign({ name: account.name, roles: account.roles }, config.privateKey, {
    algorithm: ALGORITHM,
    expiresIn: LIFETIME,
    issuer: config.issuer,
    subject: account.id,
  });
}

function verify(token) {
  return jwt.verify(token, config.publicKey, {
    algorithms: [ALGORITHM],
    issuer: config.issuer,
  });
}

module.exports = { issue, verify };
