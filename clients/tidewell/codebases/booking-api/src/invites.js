'use strict';

// Calendar invites: the .ics a customer adds a booking to their calendar
// with. Its link opens the booking without signing in, so the link is signed,
// and a link that was not issued here, or was altered, is refused.

const config = require('./config');

// Links are signed with ECDSA on P-256 (SHA-256), through WebCrypto.
const KEY_ALGORITHM = { name: 'ECDSA', namedCurve: 'P-256' };
const SIGNATURE_ALGORITHM = { name: 'ECDSA', hash: 'SHA-256' };

// The link-signing key, made the first time it is needed. Links signed before
// a restart stop verifying; the invite is sent again with a new one.
let linkKey;
function key() {
  linkKey ??= crypto.subtle.generateKey(KEY_ALGORITHM, false, ['sign', 'verify']);
  return linkKey;
}

// What a link's signature covers: the booking, its account and its time.
function signed(booking) {
  return new TextEncoder().encode(`${booking.id}\n${booking.accountId}\n${booking.startsAt}`);
}

// signLink: the link to booking, with its signature.
async function signLink(booking) {
  const { privateKey } = await key();
  const signature = await crypto.subtle.sign(SIGNATURE_ALGORITHM, privateKey, signed(booking));
  return `${config.issuer}/invites/${booking.id}?sig=${Buffer.from(signature).toString('base64url')}`;
}

// verifyLink: whether sig is this booking-api's signature of booking's link.
async function verifyLink(booking, sig) {
  const { publicKey } = await key();
  return crypto.subtle.verify(SIGNATURE_ALGORITHM, publicKey, Buffer.from(sig, 'base64url'), signed(booking));
}

// Each booking's invite is made once and kept, so a calendar app polling it
// gets the same invite, with the same link, until booking-api restarts.
const invites = new Map();

// invite: booking's calendar invite, made by render the first time.
function invite(booking) {
  if (!invites.has(booking.id)) {
    const made = render(booking);
    invites.set(booking.id, made);
    // One that could not be made is made again next time.
    made.catch(() => invites.delete(booking.id));
  }
  return invites.get(booking.id);
}

// render: booking's calendar invite (iCalendar), with its signed link.
async function render(booking) {
  const at = (t) => new Date(t).toISOString().replace(/[-:]|\.\d{3}/g, '');
  return [
    'BEGIN:VCALENDAR',
    'VERSION:2.0',
    'PRODID:-//Tidewell Scheduling//booking-api//EN',
    'METHOD:PUBLISH',
    'BEGIN:VEVENT',
    `UID:${booking.id}@tidewell.test`,
    `DTSTAMP:${at(Date.now())}`,
    `DTSTART:${at(booking.startsAt)}`,
    'SUMMARY:Your Tidewell appointment',
    `URL:${await signLink(booking)}`,
    'END:VEVENT',
    'END:VCALENDAR',
    '',
  ].join('\r\n');
}

module.exports = { invite, signLink, verifyLink };
