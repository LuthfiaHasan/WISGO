package database

import (
	"net/url"
	"strings"
	"testing"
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
