package export

import (
	"bufio"
	"encoding/json"
	"errors"
	"io/fs"
	"os"
	"sync"
	"time"
)

// Entry is one line of the delivery log: an event notify-svc took from
// booking-api, or what became of one subscriber's copy of it.
type Entry struct {
	At      time.Time `json:"at"`
	Event   string    `json:"event"`
	Account string    `json:"account,omitempty"` // the subscriber, for a delivery
	Outcome string    `json:"outcome"`           // accepted, delivered, failed
	Detail  string    `json:"detail,omitempty"`
}

// Log is the delivery log, a file of JSON lines that only grows. notify-svc
// writes it as it works; an export reads it back.
type Log struct {
	Path string
	mu   sync.Mutex
}

// Append adds e to the log.
func (l *Log) Append(e Entry) error {
	b, err := json.Marshal(e)
	if err != nil {
		return err
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	f, err := os.OpenFile(l.Path, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
	if err != nil {
		return err
	}
	if _, err := f.Write(append(b, '\n')); err != nil {
		f.Close()
		return err
	}
	return f.Close()
}

// Entries reads the whole log; a log not yet written has none.
func (l *Log) Entries() ([]Entry, error) {
	f, err := os.Open(l.Path)
	if errors.Is(err, fs.ErrNotExist) {
		return []Entry{}, nil
	}
	if err != nil {
		return nil, err
	}
	defer f.Close()
	entries := []Entry{}
	lines := bufio.NewScanner(f)
	for lines.Scan() {
		var e Entry
		if err := json.Unmarshal(lines.Bytes(), &e); err != nil {
			return nil, err
		}
		entries = append(entries, e)
	}
	return entries, lines.Err()
}

// Export is what the operations team opens: the delivery log, who asked for
// it and why, and where and when it was taken.
type Export struct {
	Service    string    `json:"service"`
	Host       string    `json:"host"`
	Ticket     string    `json:"ticket"`
	ExportedAt time.Time `json:"exported_at"`
	Entries    []Entry   `json:"entries"`
}

// SealedExport reads the log into an export for ticket, sealed for the
// operations team (SealForOps).
func (l *Log) SealedExport(ticket string) (*Sealed, error) {
	entries, err := l.Entries()
	if err != nil {
		return nil, err
	}
	host, _ := os.Hostname()
	b, err := json.Marshal(Export{Service: "notify-svc", Host: host, Ticket: ticket,
		ExportedAt: time.Now().UTC(), Entries: entries})
	if err != nil {
		return nil, err
	}
	return SealForOps(b)
}
