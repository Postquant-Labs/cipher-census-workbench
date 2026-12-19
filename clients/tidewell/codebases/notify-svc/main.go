// notify-svc sends Tidewell Scheduling's booking events to the webhook
// endpoints its customers register. booking-api calls it inside the cluster,
// over mutual TLS, with the session token of whoever made the change.
//
// `notify-svc export-deliveries TICKET` prints the delivery log, sealed for
// the operations team (internal/export), for a support ticket.
// `notify-svc sms-job TO TEXT` prints an SMS job sealed for the SMS sender
// worker (internal/sms), as it goes onto the worker's queue, to send one by
// hand.
package main

import (
	"context"
	"crypto/tls"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"time"

	"github.com/tidewell/notify-svc/internal/auth"
	"github.com/tidewell/notify-svc/internal/export"
	"github.com/tidewell/notify-svc/internal/sms"
	"github.com/tidewell/notify-svc/internal/webhook"
)

func env(name, fallback string) string {
	if v := os.Getenv(name); v != "" {
		return v
	}
	return fallback
}

func main() {
	deliveries := &export.Log{Path: env("DELIVERY_LOG", "/var/lib/notify/deliveries.jsonl")}
	if len(os.Args) > 1 && os.Args[1] == "export-deliveries" {
		if len(os.Args) != 3 || os.Args[2] == "" {
			fmt.Fprintln(os.Stderr, "usage: notify-svc export-deliveries TICKET")
			os.Exit(2)
		}
		sealed, err := deliveries.SealedExport(os.Args[2])
		if err != nil {
			log.Fatal(err)
		}
		if err := json.NewEncoder(os.Stdout).Encode(sealed); err != nil {
			log.Fatal(err)
		}
		return
	}
	if len(os.Args) > 1 && os.Args[1] == "sms-job" {
		if len(os.Args) != 4 || os.Args[2] == "" || os.Args[3] == "" {
			fmt.Fprintln(os.Stderr, "usage: notify-svc sms-job TO TEXT")
			os.Exit(2)
		}
		sealed, err := sms.SealJob(sms.Job{To: os.Args[2], Text: os.Args[3]})
		if err != nil {
			log.Fatal(err)
		}
		if err := json.NewEncoder(os.Stdout).Encode(sealed); err != nil {
			log.Fatal(err)
		}
		return
	}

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
		log.Printf("%s from %s", event.Type, claims.Subject)
		record(deliveries, export.Entry{Event: event.Type, Outcome: "accepted", Detail: "from " + claims.Subject})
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
					record(deliveries, export.Entry{Event: event.Type, Account: s.Account, Outcome: "failed", Detail: err.Error()})
					return
				}
				b, _ := json.Marshal(receipt)
				log.Printf("%s for %s: delivered, receipt %s", event.Type, s.Account, b)
				record(deliveries, export.Entry{Event: event.Type, Account: s.Account, Outcome: "delivered", Detail: string(b)})
			}(s)
		}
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

// record adds e to the delivery log, stamped now; a log that cannot be
// written is logged, and the delivery goes on.
func record(l *export.Log, e export.Entry) {
	e.At = time.Now().UTC()
	if err := l.Append(e); err != nil {
		log.Printf("delivery log: %v", err)
	}
}
