package webhook

import (
	"bytes"
	"context"
	"crypto/sha256"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"time"
)

// Subscription is a customer's webhook endpoint: where to send which events,
// and the public key to encrypt them to.
type Subscription struct {
	Account string   `json:"account"`
	URL     string   `json:"url"`
	Events  []string `json:"events"`
	Key     []byte   `json:"key"` // base64 in the file; see ParseRecipientKey
}

// LoadSubscriptions reads the subscriptions file (JSON, a list).
func LoadSubscriptions(path string) ([]Subscription, error) {
	b, err := os.ReadFile(path)
	if err != nil {
		return nil, err
	}
	var subs []Subscription
	if err := json.Unmarshal(b, &subs); err != nil {
		return nil, fmt.Errorf("%s: %w", path, err)
	}
	return subs, nil
}

// Wants reports whether s subscribes to events of type event.
func (s Subscription) Wants(event string) bool {
	for _, e := range s.Events {
		if e == event || e == "*" {
			return true
		}
	}
	return false
}

// Deliverer posts sealed events to subscribers, and signs a receipt for each
// one delivered.
type Deliverer struct {
	Client   *http.Client
	Receipts *ReceiptSigner
}

func NewDeliverer(receipts *ReceiptSigner) *Deliverer {
	return &Deliverer{Client: &http.Client{Timeout: 10 * time.Second}, Receipts: receipts}
}

// Send seals payload to s's key and posts the envelope to s's endpoint. It
// returns the signed receipt for the delivery.
func (d *Deliverer) Send(ctx context.Context, s Subscription, payload []byte) (*Receipt, error) {
	key, err := ParseRecipientKey(s.Key)
	if err != nil {
		return nil, fmt.Errorf("subscription %s: %w", s.URL, err)
	}
	env, err := Seal(key, payload)
	if err != nil {
		return nil, err
	}
	body, err := json.Marshal(env)
	if err != nil {
		return nil, err
	}
	req, err := http.NewRequestWithContext(ctx, http.MethodPost, s.URL, bytes.NewReader(body))
	if err != nil {
		return nil, err
	}
	req.Header.Set("Content-Type", "application/json")
	resp, err := d.Client.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	if resp.StatusCode/100 != 2 {
		return nil, fmt.Errorf("%s answered %s", s.URL, resp.Status)
	}
	digest := sha256.Sum256(body)
	r := &Receipt{
		Account:        s.Account,
		URL:            s.URL,
		EnvelopeSHA256: digest[:],
		Status:         resp.StatusCode,
		DeliveredAt:    time.Now().UTC(),
	}
	if err := d.Receipts.Sign(r); err != nil {
		return nil, fmt.Errorf("signing the receipt: %w", err)
	}
	return r, nil
}
