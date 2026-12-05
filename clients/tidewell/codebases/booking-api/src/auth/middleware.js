'use strict';

const tokens = require('./tokens');

// requireSession: refuses a request without a valid session token, and puts
// its claims on req.session.
function requireSession(req, res, next) {
  const match = /^Bearer (.+)$/.exec(req.get('authorization') || '');
  if (!match) {
    return res.status(401).json({ error: 'missing session token' });
  }
  try {
    req.session = tokens.verify(match[1]);
  } catch (err) {
    return res.status(401).json({ error: 'invalid session token' });
  }
  req.sessionToken = match[1];
  return next();
}

module.exports = { requireSession };
