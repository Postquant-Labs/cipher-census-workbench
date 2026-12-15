package webhook

import (
	"crypto/rand"
	"encoding/json"
	"time"

	"github.com/cloudflare/circl/sign/dilithium/mode3"
)

// ReceiptScheme names how a Receipt is signed. Whoever verifies one checks it
// first.
const ReceiptScheme = "Dilithium3"

// Receipt is notify-svc's signed record that a subscriber's endpoint accepted
// a sealed event: which endpoint, when, what it answered, and a digest of the
// envelope it was sent. Deliverer.Send returns one for each delivered webhook.
type Receipt struct {
	Scheme         string    `json:"scheme"`
	Account        string    `json:"account"`
	URL            string    `json:"url"`
	EnvelopeSHA256 []byte    `json:"envelope_sha256"`
	Status         int       `json:"status"`
	DeliveredAt    time.Time `json:"delivered_at"`
	Signature      []byte    `json:"signature,omitempty"`
}

// ReceiptSigner signs receipts with notify-svc's receipt key, a post-quantum
// signing key made when notify-svc starts. Its public key is logged then.
type ReceiptSigner struct {
	key    *mode3.PrivateKey
	Public *mode3.PublicKey
}

// NewReceiptSigner makes a receipt key.
func NewReceiptSigner() (*ReceiptSigner, error) {
	pub, key, err := mode3.GenerateKey(rand.Reader)
	if err != nil {
		return nil, err
	}
	return &ReceiptSigner{key: key, Public: pub}, nil
}

// Sign signs r: its fields as JSON, with the scheme set and no signature.
func (s *ReceiptSigner) Sign(r *Receipt) error {
	r.Scheme = ReceiptScheme
	r.Signature = nil
	msg, err := json.Marshal(r)
	if err != nil {
		return err
	}
	sig := make([]byte, mode3.SignatureSize)
	mode3.SignTo(s.key, msg, sig)
	r.Signature = sig
	return nil
}
