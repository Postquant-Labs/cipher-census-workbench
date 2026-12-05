// Package webhook sends booking events to the webhook endpoints Tidewell's
// customers register. Every payload is encrypted to the subscriber's public
// key, so only the subscriber can read it, whatever relays it on the way.
package webhook

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/ecdh"
	"crypto/hkdf"
	"crypto/rand"
	"crypto/sha256"
	"fmt"
)

// Scheme names how an Envelope is sealed. Subscribers' libraries check it
// before they open one.
const Scheme = "ECDH-P256+HKDF-SHA256+A256GCM"

// RecipientKey is a subscriber's public key, registered with its endpoint.
type RecipientKey struct {
	ECDH *ecdh.PublicKey
}

// Envelope is what a subscriber receives, as JSON.
type Envelope struct {
	Scheme     string `json:"scheme"`
	Ephemeral  []byte `json:"ephemeral"` // the one-time public key
	Nonce      []byte `json:"nonce"`
	Ciphertext []byte `json:"ciphertext"` // the payload, AES-256-GCM
}

// Seal encrypts payload to the subscriber's key. A one-time key pair agrees a
// secret with the subscriber's key (ECDH), HKDF derives an AES-256-GCM key
// from it, and the payload is sealed with that. The subscriber agrees the
// same secret from the one-time public key and its own private key.
func Seal(to RecipientKey, payload []byte) (*Envelope, error) {
	ephemeral, err := ecdh.P256().GenerateKey(rand.Reader)
	if err != nil {
		return nil, err
	}
	secret, err := ephemeral.ECDH(to.ECDH)
	if err != nil {
		return nil, fmt.Errorf("agreeing a key: %w", err)
	}
	env := &Envelope{Scheme: Scheme, Ephemeral: ephemeral.PublicKey().Bytes()}
	key, err := hkdf.Key(sha256.New, secret, env.Ephemeral, Scheme, 32)
	if err != nil {
		return nil, err
	}
	return env, seal(env, key, payload)
}

// seal encrypts payload into env with AES-256-GCM under key, binding the
// scheme's name as additional data.
func seal(env *Envelope, key, payload []byte) error {
	block, err := aes.NewCipher(key)
	if err != nil {
		return err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return err
	}
	env.Nonce = make([]byte, gcm.NonceSize())
	if _, err := rand.Read(env.Nonce); err != nil {
		return err
	}
	env.Ciphertext = gcm.Seal(nil, env.Nonce, payload, []byte(env.Scheme))
	return nil
}

// ParseRecipientKey parses the key a subscriber registers: a P-256 public
// key, as an uncompressed point (65 bytes).
func ParseRecipientKey(b []byte) (RecipientKey, error) {
	k, err := ecdh.P256().NewPublicKey(b)
	if err != nil {
		return RecipientKey{}, fmt.Errorf("not a P-256 public key: %w", err)
	}
	return RecipientKey{ECDH: k}, nil
}
