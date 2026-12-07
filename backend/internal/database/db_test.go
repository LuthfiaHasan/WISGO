package database

import (
	"context"
	"database/sql"
	"database/sql/driver"
	"net/url"
	"strings"
	"sync/atomic"
	"testing"
	"time"
)

func TestNormalizePostgresDSN(t *testing.T) {
	tests := []struct {
		name      string
		input     string
		wantParam string
	}{
		{
			name:      "supabase transaction pooler URL with sslmode",
			input:     "postgresql://user:pass@aws-0-ap-southeast-1.pooler.supabase.com:6543/postgres?sslmode=require",
			wantParam: "yes",
		},
		{
			name:      "postgres URL without query string",
			input:     "postgres://postgres:postgres@localhost:5432/wisgo_db",
			wantParam: "yes",
		},
		{
			name:      "respects explicit binary_parameters=no",
			input:     "postgresql://user:pass@localhost:5432/wisgo_db?sslmode=disable&binary_parameters=no",
			wantParam: "no",
		},
	}

	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := NormalizePostgresDSN(tc.input)
			parsed, err := url.Parse(got)
			if err != nil {
				t.Fatalf("url.Parse(%q) unexpected error: %v", got, err)
			}
			if parsed.Query().Get("binary_parameters") != tc.wantParam {
				t.Fatalf("expected binary_parameters=%q, got %q (dsn=%s)", tc.wantParam, parsed.Query().Get("binary_parameters"), got)
			}
		})
	}

	kv := NormalizePostgresDSN("host=localhost port=5432 user=postgres sslmode=disable")
	if !strings.Contains(kv, "binary_parameters=yes") {
		t.Fatalf("expected key-value DSN to contain binary_parameters=yes, got %q", kv)
	}

	if empty := NormalizePostgresDSN("   "); empty != "   " {
		t.Fatalf("expected blank DSN unchanged, got %q", empty)
	}
}

type pingCountDriver struct {
	pings *int64
}

func (d *pingCountDriver) Open(name string) (driver.Conn, error) {
	return &pingCountConn{pings: d.pings}, nil
}

type pingCountConn struct {
	pings *int64
}

func (c *pingCountConn) Prepare(query string) (driver.Stmt, error) { return nil, driver.ErrSkip }
func (c *pingCountConn) Close() error                              { return nil }
func (c *pingCountConn) Begin() (driver.Tx, error)                 { return nil, driver.ErrSkip }
func (c *pingCountConn) Ping(ctx context.Context) error {
	atomic.AddInt64(c.pings, 1)
	return nil
}

func TestIsConnected_CachesPingWithinTTL(t *testing.T) {
	var pings int64
	driverName := "wisgo_ping_counter_test"
	sql.Register(driverName, &pingCountDriver{pings: &pings})

	testDB, err := sql.Open(driverName, "")
	if err != nil {
		t.Fatalf("gagal buka test DB: %v", err)
	}
	defer testDB.Close()

	// Simpan state global lalu pulihkan selesai test
	mu.Lock()
	origDB := DB
	origConnected := isConnected
	origLastPingAt := lastPingAt
	origLastPingOK := lastPingOK
	origTTL := healthCheckTTL

	DB = testDB
	isConnected = true
	lastPingAt = time.Time{}
	lastPingOK = false
	healthCheckTTL = 15 * time.Second
	mu.Unlock()

	defer func() {
		mu.Lock()
		DB = origDB
		isConnected = origConnected
		lastPingAt = origLastPingAt
		lastPingOK = origLastPingOK
		healthCheckTTL = origTTL
		mu.Unlock()
	}()

	for i := 0; i < 25; i++ {
		if !IsConnected() {
			t.Fatalf("iterasi %d: diharapkan IsConnected() == true", i)
		}
	}

	if got := atomic.LoadInt64(&pings); got != 1 {
		t.Fatalf("diharapkan tepat 1 DB.Ping() dalam jendela TTL 15 detik, namun terjadi %d ping", got)
	}
}
