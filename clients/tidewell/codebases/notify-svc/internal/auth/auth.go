// Package auth verifies the session tokens booking-api issues, which it sends
// on every call to notify-svc.
package auth

import (
	"crypto/rsa"
	"crypto/x509"
	"encoding/pem"
	"errors"
	"fmt"
	"net/http"
	"os"
	"strings"
	"time"

	"github.com/go-jose/go-jose/v4"
	"github.com/go-jose/go-jose/v4/jwt"
)

// Verifier checks a session token's signature with booking-api's public key,
// and its issuer and lifetime.
type Verifier struct {
	Key    *rsa.PublicKey
	Issuer string
}

// NewVerifier reads booking-api's public key (PEM, SubjectPublicKeyInfo).
func NewVerifier(publicKeyFile, issuer string) (*Verifier, error) {
	b, err := os.ReadFile(publicKeyFile)
	if err != nil {
		return nil, err
	}
	block, _ := pem.Decode(b)
	if block == nil {
		return nil, fmt.Errorf("%s: no PEM block", publicKeyFile)
	}
	pub, err := x509.ParsePKIXPublicKey(block.Bytes)
	if err != nil {
		return nil, fmt.Errorf("%s: %w", publicKeyFile, err)
	}
	key, ok := pub.(*rsa.PublicKey)
	if !ok {
		return nil, fmt.Errorf("%s: not an RSA public key", publicKeyFile)
	}
	return &Verifier{Key: key, Issuer: issuer}, nil
}

// FromRequest verifies the request's bearer token and returns its claims.
func (v *Verifier) FromRequest(r *http.Request) (*jwt.Claims, error) {
	raw, ok := strings.CutPrefix(r.Header.Get("Authorization"), "Bearer ")
	if !ok {
		return nil, errors.New("no bearer token")
	}
	// booking-api signs with RS256 (its src/auth/tokens.js); nothing else is
	// accepted.
	tok, err := jwt.ParseSigned(raw, []jose.SignatureAlgorithm{jose.RS256})
	if err != nil {
		return nil, err
	}
	var claims jwt.Claims
	if err := tok.Claims(v.Key, &claims); err != nil {
		return nil, err
	}
	if err := claims.Validate(jwt.Expected{Issuer: v.Issuer, Time: time.Now()}); err != nil {
		return nil, err
	}
	return &claims, nil
}
