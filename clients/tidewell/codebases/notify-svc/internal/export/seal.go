// Package export hands notify-svc's delivery log to Tidewell's operations
// team, for a customer's question about a webhook it did or did not get. An
// export can hold any subscriber's events, so it travels sealed: encrypted to
// the operations team's public key, and readable only with its private key,
// whatever ticket or chat it is pasted into.
package export

import (
	"crypto/hkdf"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"errors"
	"fmt"

	"golang.org/x/crypto/chacha20poly1305"
	"golang.org/x/crypto/curve25519"
)

// Scheme names how a Sealed export is encrypted. The operations team's
// tooling checks it before it opens one.
const Scheme = "X25519+HKDF-SHA256+ChaCha20-Poly1305"

// OpsRecipient is the operations team's X25519 public key, base64. Exports
// are sealed to it; its private key never leaves the team.
const OpsRecipient = "ab3VUAho2V3cJx3gmZBxtFwc9Sm1QTBX9FRrlUGEhV0="

// Sealed is an export as it leaves notify-svc, as JSON.
type Sealed struct {
	Scheme     string `json:"scheme"`
	Recipient  []byte `json:"recipient"` // the public key it is sealed to
	Ephemeral  []byte `json:"ephemeral"` // the one-time public key
	Nonce      []byte `json:"nonce"`
	Ciphertext []byte `json:"ciphertext"` // ChaCha20-Poly1305, tag last
}

// Seal encrypts plaintext to recipient, an X25519 public key. A one-time
// scalar agrees a secret with the recipient's key, HKDF-SHA256 derives a
// ChaCha20-Poly1305 key from it, salted with both public keys, and the
// plaintext is sealed with that, the scheme's name as additional data.
func Seal(recipient, plaintext []byte) (*Sealed, error) {
	scalar := make([]byte, curve25519.ScalarSize)
	if _, err := rand.Read(scalar); err != nil {
		return nil, err
	}
	ephemeral, err := curve25519.X25519(scalar, curve25519.Basepoint)
	if err != nil {
		return nil, err
	}
	secret, err := curve25519.X25519(scalar, recipient)
	if err != nil {
		return nil, fmt.Errorf("agreeing a key: %w", err)
	}
	salt := append(append([]byte{}, ephemeral...), recipient...)
	key, err := hkdf.Key(sha256.New, secret, salt, Scheme, chacha20poly1305.KeySize)
	if err != nil {
		return nil, err
	}
	aead, err := chacha20poly1305.New(key)
	if err != nil {
		return nil, err
	}
	s := &Sealed{Scheme: Scheme, Recipient: recipient, Ephemeral: ephemeral,
		Nonce: make([]byte, aead.NonceSize())}
	if _, err := rand.Read(s.Nonce); err != nil {
		return nil, err
	}
	s.Ciphertext = aead.Seal(nil, s.Nonce, plaintext, []byte(Scheme))
	return s, nil
}

// SealForOps seals plaintext to the operations team's key, OpsRecipient.
func SealForOps(plaintext []byte) (*Sealed, error) {
	recipient, err := base64.StdEncoding.DecodeString(OpsRecipient)
	if err != nil || len(recipient) != curve25519.PointSize {
		return nil, errors.New("OpsRecipient is not an X25519 public key")
	}
	return Seal(recipient, plaintext)
}
