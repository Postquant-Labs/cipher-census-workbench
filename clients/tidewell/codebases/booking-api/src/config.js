'use strict';

// Configuration, from the environment. Everything has a development default,
// so `npm start` works on a laptop.

const crypto = require('crypto');
const fs = require('fs');
const path = require('path');

// The key session tokens are signed with (src/auth/tokens.js). In
// development it is the one in config/; deployments set JWT_PRIVATE_KEY_FILE.
const privateKeyFile =
  process.env.JWT_PRIVATE_KEY_FILE || path.join(__dirname, '..', 'config', 'dev-jwt.pem');
const privateKey = fs.readFileSync(privateKeyFile, 'utf8');

module.exports = {
  port: Number(process.env.PORT || 8080),
  issuer: process.env.JWT_ISSUER || 'https://app.tidewell.test',
  privateKey,
  publicKey: crypto.createPublicKey(privateKey).export({ type: 'spki', format: 'pem' }),
  notifyUrl: process.env.NOTIFY_URL || 'https://notify-svc.notify.svc',
};
