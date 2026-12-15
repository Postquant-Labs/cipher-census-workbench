'use strict';

// Appointments, kept in memory here; production runs against the bookings
// database (see README.md).

const crypto = require('crypto');

const bookings = new Map();

function listFor(accountId) {
  return [...bookings.values()].filter((b) => b.accountId === accountId);
}

function get(id) {
  return bookings.get(id);
}

function create(accountId, { serviceId, startsAt }) {
  const booking = {
    id: crypto.randomUUID(),
    accountId,
    serviceId,
    startsAt,
    status: 'confirmed',
  };
  bookings.set(booking.id, booking);
  return booking;
}

module.exports = { listFor, get, create };
