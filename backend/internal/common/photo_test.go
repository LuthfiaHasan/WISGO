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

	// Batas seragam 5 MB untuk foto reguler
	if MaxPublicPhotoBytes != 5<<20 {
		t.Fatalf("expected MaxPublicPhotoBytes=5MB, got %d", MaxPublicPhotoBytes)
	}
	if _, _, err := StorePublicPhoto("destinations", make([]byte, MaxPublicPhotoBytes+1)); !errors.Is(err, ErrPhotoTooLarge) || !strings.Contains(err.Error(), "5 MB") {
		t.Fatalf("expected ErrPhotoTooLarge (5 MB), got %v", err)
	}

	// Panorama 360° batas 15 MB
	panoURL, panoStorage, err := StorePanorama360Photo("scenes-360", pngBytes)
	if err != nil || panoStorage != "local_public" || !strings.HasPrefix(panoURL, "/api/v1/uploads/scenes-360/") {
		t.Fatalf("StorePanorama360Photo failed: url=%q storage=%q err=%v", panoURL, panoStorage, err)
	}
	if _, _, err := StorePanorama360Photo("scenes-360", make([]byte, MaxPanorama360Bytes+1)); !errors.Is(err, ErrPanoramaTooLarge) || !strings.Contains(err.Error(), "15 MB") {
		t.Fatalf("expected ErrPanoramaTooLarge (15 MB), got %v", err)
	}
}

func TestCloudMediaStorageStatus(t *testing.T) {
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")
	t.Setenv("SUPABASE_PUBLIC_BUCKET", "")
	t.Setenv("SUPABASE_AVATAR_BUCKET", "")
	t.Setenv("SUPABASE_KYC_BUCKET", "")

	configured, pub, av, kyc := CloudMediaStorageStatus()
	if configured || IsCloudMediaStorageConfigured() {
		t.Fatal("expected cloud media storage to be unconfigured when env vars are empty")
	}
	if pub != "destination-photos" || av != "avatars" || kyc != "open-trip-kyc" {
		t.Fatalf("unexpected default bucket names: pub=%q av=%q kyc=%q", pub, av, kyc)
	}

	t.Setenv("SUPABASE_URL", "https://demo-project.supabase.co")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "service-role-test-key")
	t.Setenv("SUPABASE_PUBLIC_BUCKET", "custom-public")
	t.Setenv("SUPABASE_AVATAR_BUCKET", "custom-avatars")
	t.Setenv("SUPABASE_KYC_BUCKET", "custom-kyc")

	configured, pub, av, kyc = CloudMediaStorageStatus()
	if !configured || !IsCloudMediaStorageConfigured() {
		t.Fatal("expected cloud media storage to be configured when SUPABASE_URL and key are set")
	}
	if pub != "custom-public" || av != "custom-avatars" || kyc != "custom-kyc" {
		t.Fatalf("unexpected custom bucket names: pub=%q av=%q kyc=%q", pub, av, kyc)
	}
}
