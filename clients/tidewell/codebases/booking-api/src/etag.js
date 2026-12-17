'use strict';

// ETags for what calendar apps poll, such as a booking's invite: an app that
// sends back the ETag it has (If-None-Match) gets 304 Not Modified, not the
// same body again.

const crypto = require('crypto');

// etag: body's strong ETag, its MD5 in hex. A cache key: it tells one body
// from another, and nothing trusts it.
function etag(body) {
  return `"${crypto.createHash('md5').update(body).digest('hex')}"`;
}

// matches: whether an If-None-Match header names tag.
function matches(ifNoneMatch, tag) {
  return (ifNoneMatch || '').split(',').some((t) => t.trim() === tag || t.trim() === '*');
}

module.exports = { etag, matches };
