// notify-svc sends Tidewell Scheduling's booking events to the webhook
// endpoints its customers register. booking-api calls it inside the cluster,
// over mutual TLS, with the session token of whoever made the change.
package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"io"
	"log"
	"net/http"
	"os"
	"time"

	"github.com/tidewell/notify-svc/internal/auth"
	"github.com/tidewell/notify-svc/internal/webhook"
)

func env(name, fallback string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return fallback
}

func main() {
	verifier, err := auth.NewVerifier(
		env("BOOKING_JWT_PUBLIC_KEY_FILE", "/etc/booking-jwt/public.pem"),
		env("JWT_ISSUER", "https://app.tidewell.test"))
	if err != nil {
		log.Fatal(err)
	}
	subs, err := webhook.LoadSubscriptions(env("SUBSCRIPTIONS_FILE", "/etc/notify/subscriptions.json"))
	if err != nil {
		log.Fatal(err)
	}
	receipts, err := webhook.NewReceiptSigner()
	if err != nil {
		log.Fatal(err)
	}
	log.Printf("receipt key (%s): %s", webhook.ReceiptScheme, base64.StdEncoding.EncodeToString(receipts.Public.Bytes()))
	deliverer := webhook.NewDeliverer(receipts)

	mux := http.NewServeMux()
	mux.HandleFunc("GET /healthz", func(w http.ResponseWriter, r *http.Request) {
		io.WriteString(w, "ok\n")
	})
	mux.HandleFunc("POST /events", func(w http.ResponseWriter, r *http.Request) {
		claims, err := verifier.FromRequest(r)
		if err != nil {
			http.Error(w, "invalid session token", http.StatusUnauthorized)
			return
		}
		payload, err := io.ReadAll(io.LimitReader(r.Body, 1<<20))
		var event struct {
			Type string `json:"type"`
		}
		if err != nil || json.Unmarshal(payload, &event) != nil || event.Type == "" {
			http.Error(w, "not an event", http.StatusBadRequest)
			return
		}
		for _, s := range subs {
			if !s.Wants(event.Type) {
				continue
			}
			go func(s webhook.Subscription) {
				ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
				defer cancel()
				receipt, err := deliverer.Send(ctx, s, payload)
				if err != nil {
					log.Printf("%s for %s: %v", event.Type, s.Account, err)
					return
				}
				b, _ := json.Marshal(receipt)
				log.Printf("%s for %s: delivered, receipt %s", event.Type, s.Account, b)
			}(s)
		}
		log.Printf("%s from %s", event.Type, claims.Subject)
		w.WriteHeader(http.StatusAccepted)
	})

	// The notify-mtls Secret: notify-svc's certificate and key, and the CA
	// its callers' client certificates must chain to.
	dir := env("MTLS_DIR", "/etc/notify-mtls")
	ca, err := os.ReadFile(dir + "/ca.crt")
	if err != nil {
		log.Fatal(err)
	}
	callers := x509.NewCertPool()
	if !callers.AppendCertsFromPEM(ca) {
		log.Fatalf("%s/ca.crt: no certificates", dir)
	}
	srv := &http.Server{
		Addr:    env("LISTEN", ":8443"),
		Handler: mux,
		TLSConfig: &tls.Config{
			MinVersion: tls.VersionTLS13,
			ClientAuth: tls.RequireAndVerifyClientCert,
			ClientCAs:  callers,
		},
		ReadHeaderTimeout: 10 * time.Second,
	}
	log.Printf("notify-svc listening on %s", srv.Addr)
	log.Fatal(srv.ListenAndServeTLS(dir+"/tls.crt", dir+"/tls.key"))
}
