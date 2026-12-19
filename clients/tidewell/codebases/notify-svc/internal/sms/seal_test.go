package sms

import (
	"crypto/hpke"
	"encoding/base64"
	"encoding/json"
	"testing"
)

// The sender worker's side: what it does with a job it takes off the queue.
func open(t *testing.T, k hpke.PrivateKey, s *Sealed) []byte {
	t.Helper()
	r, err := hpke.NewRecipient(s.Enc, k, hpke.HKDFSHA256(), hpke.ChaCha20Poly1305(), []byte(Info))
	if err != nil {
		t.Fatalf("the worker cannot take the encapsulated key: %v", err)
	}
	plaintext, err := r.Open(nil, s.Ciphertext)
	if err != nil {
		t.Fatalf("the worker cannot open the job: %v", err)
	}
	return plaintext
}

func TestASealedJobOpensWithTheWorkersKeyOnly(t *testing.T) {
	worker, err := hpke.MLKEM768X25519().GenerateKey()
	if err != nil {
		t.Fatal(err)
	}
	s, err := Seal(worker.PublicKey().Bytes(), []byte("your booking is tomorrow at 10:00"))
	if err != nil {
		t.Fatal(err)
	}
	if got := string(open(t, worker, s)); got != "your booking is tomorrow at 10:00" {
		t.Errorf("opened %q", got)
	}
	// ML-KEM-768's ciphertext (1088 bytes), then X25519's one-time public key (32).
	if len(s.Enc) != 1120 {
		t.Errorf("the encapsulated key is %d bytes, not an MLKEM768-X25519 one's 1120", len(s.Enc))
	}
	if s.Suite != "HPKE MLKEM768-X25519 HKDF-SHA256 ChaCha20Poly1305" {
		t.Errorf("Suite is %q", s.Suite)
	}

	other, err := hpke.MLKEM768X25519().GenerateKey()
	if err != nil {
		t.Fatal(err)
	}
	if r, err := hpke.NewRecipient(s.Enc, other, hpke.HKDFSHA256(), hpke.ChaCha20Poly1305(), []byte(Info)); err == nil {
		if _, err := r.Open(nil, s.Ciphertext); err == nil {
			t.Error("the job also opens with another key")
		}
	}
}

func TestSealRefusesAKeyThatIsNotMLKEM768X25519(t *testing.T) {
	if _, err := Seal(make([]byte, 32), []byte("x")); err == nil {
		t.Error("sealed to a 32-byte key")
	}
}

func TestSealJobSealsToTheSenderWorker(t *testing.T) {
	s, err := SealJob(Job{To: "+15555550100", Text: "Reminder: your booking is tomorrow"})
	if err != nil {
		t.Fatal(err)
	}
	if got := base64.StdEncoding.EncodeToString(s.Recipient); got != SenderWorker {
		t.Errorf("sealed to %s, not SenderWorker", got)
	}
	b, err := json.Marshal(s)
	if err != nil {
		t.Fatal(err)
	}
	var fields map[string]any
	if err := json.Unmarshal(b, &fields); err != nil {
		t.Fatal(err)
	}
	for _, f := range []string{"suite", "recipient", "enc", "ciphertext"} {
		if _, ok := fields[f]; !ok {
			t.Errorf("a sealed job has no %q: %s", f, b)
		}
	}
}
