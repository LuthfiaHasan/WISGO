package common

import (
	"encoding/base64"
	"errors"
	"os"
	"path/filepath"
	"strings"
	"testing"
)

func TestValidatePhotoURL(t *testing.T) {
	validPNG := "data:image/png;base64," + base64.StdEncoding.EncodeToString([]byte{0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a, 0x00, 0x00, 0x00, 0x0d})

	if err := ValidatePhotoURL("", DefaultMaxPhotoDataURILen, true); err != nil {
		t.Fatalf("expected nil when allowEmpty=true, got %v", err)
	}
	if err := ValidatePhotoURL("  ", DefaultMaxPhotoDataURILen, false); !errors.Is(err, ErrPhotoEmpty) {
		t.Fatalf("expected ErrPhotoEmpty when allowEmpty=false, got %v", err)
	}
	if err := ValidatePhotoURL("https://example.com/foto.jpg", DefaultMaxPhotoDataURILen, false); err != nil {
		t.Fatalf("expected valid https url, got %v", err)
	}
	if err := ValidatePhotoURL("/uploads/foto.webp", DefaultMaxPhotoDataURILen, false); err != nil {
		t.Fatalf("expected valid relative url, got %v", err)
	}
	if err := ValidatePhotoURL(validPNG, DefaultMaxPhotoDataURILen, false); err != nil {
		t.Fatalf("expected valid PNG data uri, got %v", err)
	}
	if err := ValidatePhotoURL("data:text/plain;base64,aGVsbG8=", DefaultMaxPhotoDataURILen, false); !errors.Is(err, ErrPhotoInvalidFormat) {
		t.Fatalf("expected ErrPhotoInvalidFormat for non-image mime, got %v", err)
	}
	if err := ValidatePhotoURL("data:image/jpeg;base64,!!!not-base64!!!", DefaultMaxPhotoDataURILen, false); !errors.Is(err, ErrPhotoInvalidFormat) {
		t.Fatalf("expected ErrPhotoInvalidFormat for corrupt base64, got %v", err)
	}
	oversized := "data:image/jpeg;base64," + strings.Repeat("A", 128)
	if err := ValidatePhotoURL(oversized, 64, false); !errors.Is(err, ErrPhotoTooLarge) {
		t.Fatalf("expected ErrPhotoTooLarge, got %v", err)
	}
}

func TestStorePublicPhotoAndExternalize(t *testing.T) {
	tmpDir := t.TempDir()
	t.Setenv("PUBLIC_UPLOAD_DIR", tmpDir)
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")

	// 1x1 PNG bytes
	pngBytes, _ := base64.StdEncoding.DecodeString("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")
	url, storage, err := StorePublicPhoto("destinations", pngBytes)
	if err != nil {
		t.Fatalf("StorePublicPhoto failed: %v", err)
	}
	if storage != "local_public" || !strings.HasPrefix(url, "/api/v1/uploads/destinations/") || !strings.HasSuffix(url, ".png") {
		t.Fatalf("unexpected url/storage: %q / %q", url, storage)
	}
	rel := strings.TrimPrefix(url, "/api/v1/uploads/")
	if _, statErr := os.Stat(filepath.Join(tmpDir, filepath.FromSlash(rel))); statErr != nil {
		t.Fatalf("expected stored file on disk: %v", statErr)
	}

	// Externalize Data URI -> short URL
	dataURI := "data:image/png;base64," + base64.StdEncoding.EncodeToString(pngBytes)
	extURL, err := ExternalizePhotoDataURI("destinations", dataURI)
	if err != nil {
		t.Fatalf("ExternalizePhotoDataURI failed: %v", err)
	}
	if !strings.HasPrefix(extURL, "/api/v1/uploads/destinations/") {
		t.Fatalf("expected externalized URL, got %q", extURL)
	}

	// Externalize already-URL -> unchanged
	unchanged, err := ExternalizePhotoDataURI("destinations", "https://cdn.wisgo.id/harau.jpg")
	if err != nil || unchanged != "https://cdn.wisgo.id/harau.jpg" {
		t.Fatalf("expected URL unchanged, got %q (err=%v)", unchanged, err)
	}
}
