package common

import (
	"encoding/base64"
	"errors"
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
