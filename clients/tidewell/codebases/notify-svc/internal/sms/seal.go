// Package sms hands SMS reminders to Tidewell's SMS sender worker, which
// sends them through the SMS provider. Jobs wait on a queue the worker shares
// with other services, and each holds a customer's phone number and booking,
// so a job travels sealed: encrypted with HPKE to the worker's public key,
// with a hybrid post-quantum KEM, and readable only with its private key.
package sms

import (
	"crypto/hpke"
	"encoding/base64"
	"encoding/json"
	"errors"
	"os"
	"time"
)

// Suite names how a Sealed job is encrypted (RFC 9180's base mode). The
// worker checks it before it opens one.
const Suite = "HPKE MLKEM768-X25519 HKDF-SHA256 ChaCha20Poly1305"

// Info is HPKE's info, binding a sealed job to its use.
const Info = "tidewell sms job v1"

// SenderWorker is the SMS sender worker's MLKEM768-X25519 public key, base64.
const SenderWorker = "4ga+GuFcraaREjwSFHudThp5Lycp4LM2nAjNCNmrR3copcoabYKSEemA1KxqZHdBZAIuqrdGgswtJKvDAPTE32JdIhS9gCU1ATTN/OVoAEZqVkMfkqDFUpJ1WXkV7YLHa2a1LyfPGQp8mkoe02lHWYNYfau9HIe2ddY/e4kaBSY16qR9WIWDFpFAYuwoRxdh/jYaFvu1whB2BTSAbaNXI3ou0UN0g8ULbqhMKWM14KpRlhqHRrxJcoxGoSPEIMY0RRgL5KYZTGbEBZhmgOmLoLiDO0qDIMq27hYpYoNub2PH2ywOXacbSkgQYdC91wTAmTwGI7bKunOpsqYZxJN5HAOHVOnA1+F7a8qeNRNbwdR/mnjPlKmh17cEtYSlYEaG9he6YklE4geddCk7bzt4aiwIzoyz86Jzq0UTUJt04RMgn7RLCzaLjuB2UQAD/qUq0iJ7wTYkXBoEf5QDhbWmD3fPZPaq+EcKqYtvG6GnX2zIZHEXMVpH+zM5WsYrDPO6gLiV0zF0VLcB8iTFD+dWxioDcVJuA3Jnugyt26Im70F20mAgr4qQWyZR6zWBXdR8UiVEc6mP4CaqFvIpu/GnRFlPf0O5umEL3lR8q2kGH3MH0fhTZWAFT+BDclS9H/u5DifD/BFN1ZSJbxFgKyC5nVg7RofMHxJNkKs2QrMF4yCkpWwSRvrImOClIMt9tlxnvNISbJCw/9BQXpCAXlK5sBCFtNqendwOXfQ1sDxBeqeZKph93fmdBfeALImj6iXDBkIEhMMzhBUtW6S6zDpZz5aradpR3TufvtSaVDVetDgTrIsNHveuSSt7ese10TqplVexDDsya8UcFgRL6ioME8QnywJAVWEF0PUrq7aSjkG2IaKhJFOM36y5tZKR/eoixSws7DCOmMBUPmEnStcZ9jS1joKMIbonuEjBf2UJ5TYhF2sQvApkRnYsemi9uyMJM6Mej3q7owUSLBUx1Fk3O0HKvEXD1UuelrqD/ZjK9ZMZDHA158F4mckxifZ/BriV7JwOLQiuLulJxNlugjU4iwOyrIVBklLJq1oKhMUEL1SQrokn8WF+jgJ/6BRXzONkb/TDCKQRIZaCiEgGyvm0WKZHmwCrOXtjjMcLsuq8nPx+7OVxX8eZP+rNNmJpYgwU2EKLqFrC0GeOC5FUHFiPKembYJYLtsS59MkbS/WydCcY9vELKdzH4ddGsaWtv8y5RNhj8hxomIpsZtBNzOipqXMglPK4cNxKg+qaK1a0RoNSbQIHi9ZITJSFlet+lvV5u/Oyxgk8ZmS/SKVA0jBwalKhBCUiiKS5i7KWZfo0wedrTds31RapijRV53cyA1EjWHsayTm3PihGymAkgLpPOLByAFWwfEpLOysMbDE43UCk02a+K/ggCate4AqHyjfAisc5tQqYDRSFiaym8tFno2WtdcWfvRrL0FsfpHcNCUZyFdBD7jR7/8F6+lI5R2kkX6Qqu4i9Owh7yKU/JIkzx2eE8PmcCwRdGIeD+Aw3S6S6j+nFVpONBzOo/za+N7oB502LnccbSp5RLiWQlHcHL+rLPxGuxC2Mvp8PI/cXFyfdekbZgKeVB/Pi30b4DKWO1zKl9YmdRhjy5Wgd+YWaLg=="

// Sealed is a job as it goes onto the queue, as JSON.
type Sealed struct {
	Suite      string `json:"suite"`
	Recipient  []byte `json:"recipient"`  // the public key it is sealed to
	Enc        []byte `json:"enc"`        // HPKE's encapsulated key
	Ciphertext []byte `json:"ciphertext"` // ChaCha20-Poly1305, tag last
}

// Seal encrypts plaintext to recipient, an MLKEM768-X25519 public key, with
// HPKE in base mode: the standard library's ready-made hybrid KEM, then
// HKDF-SHA256 and ChaCha20-Poly1305.
func Seal(recipient, plaintext []byte) (*Sealed, error) {
	pk, err := hpke.MLKEM768X25519().NewPublicKey(recipient)
	if err != nil {
		return nil, err
	}
	enc, sender, err := hpke.NewSender(pk, hpke.HKDFSHA256(), hpke.ChaCha20Poly1305(), []byte(Info))
	if err != nil {
		return nil, err
	}
	ciphertext, err := sender.Seal(nil, plaintext)
	if err != nil {
		return nil, err
	}
	return &Sealed{Suite: Suite, Recipient: recipient, Enc: enc, Ciphertext: ciphertext}, nil
}

// Job is one SMS for the worker to send.
type Job struct {
	To       string    `json:"to"`
	Text     string    `json:"text"`
	From     string    `json:"from"`      // the host that queued it; SealJob sets it
	QueuedAt time.Time `json:"queued_at"` // SealJob sets it
}

// SealJob stamps job with this host and now, and seals it to the sender
// worker's key, SenderWorker.
func SealJob(job Job) (*Sealed, error) {
	recipient, err := base64.StdEncoding.DecodeString(SenderWorker)
	if err != nil {
		return nil, errors.New("SenderWorker is not base64")
	}
	job.From, _ = os.Hostname()
	job.QueuedAt = time.Now().UTC()
	b, err := json.Marshal(job)
	if err != nil {
		return nil, err
	}
	return Seal(recipient, b)
}
