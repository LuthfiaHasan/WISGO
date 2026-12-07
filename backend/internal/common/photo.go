package common

import (
	"bytes"
	"crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"
)

// DefaultMaxPhotoDataURILen batas panjang maksimal data URI foto (~2 MB binary setelah Base64)
const (
	DefaultMaxPhotoDataURILen = 3 * 1024 * 1024
	MaxPublicPhotoBytes       = 2 * 1024 * 1024 // 2 MB
	defaultPublicUploadDir    = "./uploads"
	defaultSupabasePublicBkt  = "destination-photos"
)

var (
	ErrPhotoEmpty         = errors.New("foto wajib diisi")
	ErrPhotoInvalidFormat = errors.New("format foto tidak valid")
	ErrPhotoTooLarge      = errors.New("ukuran foto melebihi batas maksimal")
)

var allowedImageDataURIPrefixes = []string{
	"data:image/jpeg;base64,",
	"data:image/png;base64,",
	"data:image/webp;base64,",
}

// ValidatePhotoURL memvalidasi URL publik (http/https/relative) atau Data URI gambar Base64
// disertai pengecekan magic-byte konten asli (anti SVG/HTML polyglot XSS).
func ValidatePhotoURL(photoURL string, maxDataURILen int, allowEmpty bool) error {
	trimmed := strings.TrimSpace(photoURL)
	if trimmed == "" {
		if allowEmpty {
			return nil
		}
		return ErrPhotoEmpty
	}

	lower := strings.ToLower(trimmed)
	if strings.HasPrefix(lower, "http://") ||
		strings.HasPrefix(lower, "https://") ||
		(strings.HasPrefix(lower, "/") && !strings.HasPrefix(lower, "//")) {
		if err := ValidateSafeMediaURL(trimmed); err != nil {
			return ErrPhotoInvalidFormat
		}
		return nil
	}

	if maxDataURILen <= 0 {
		maxDataURILen = DefaultMaxPhotoDataURILen
	}

	for _, prefix := range allowedImageDataURIPrefixes {
		if strings.HasPrefix(lower, prefix) {
			if len(trimmed) > maxDataURILen {
				return ErrPhotoTooLarge
			}
			encoded := strings.TrimSpace(trimmed[len(prefix):])
			if encoded == "" {
				return ErrPhotoInvalidFormat
			}
			decoded, err := base64.StdEncoding.DecodeString(encoded)
			if err != nil || len(decoded) < 12 {
				return ErrPhotoInvalidFormat
			}
			// Verifikasi magic bytes asli (menolak SVG/HTML/JS yang menyamar jadi data:image/png)
			detected := strings.ToLower(http.DetectContentType(decoded))
			if detected != "image/jpeg" && detected != "image/png" && detected != "image/webp" {
				return ErrPhotoInvalidFormat
			}
			return nil
		}
	}

	return ErrPhotoInvalidFormat
}

func detectPublicImageType(data []byte) (string, string, error) {
	mime := http.DetectContentType(data)
	switch mime {
	case "image/jpeg":
		return mime, ".jpg", nil
	case "image/png":
		return mime, ".png", nil
	case "image/webp":
		return mime, ".webp", nil
	default:
		return "", "", ErrPhotoInvalidFormat
	}
}

func sanitizeSubDir(raw string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(strings.TrimSpace(raw)) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			b.WriteRune(r)
		}
	}
	if b.Len() == 0 {
		return "media"
	}
	return b.String()
}

// StorePublicPhoto menyimpan file gambar publik ke Supabase Storage (jika env dikonfigurasi)
// atau fallback ke folder lokal `./uploads/<subDir>/` dan mengembalikan URL publik yang ringan.
func StorePublicPhoto(subDir string, rawBytes []byte) (url string, storage string, err error) {
	if len(rawBytes) == 0 {
		return "", "", ErrPhotoEmpty
	}
	if len(rawBytes) > MaxPublicPhotoBytes {
		return "", "", ErrPhotoTooLarge
	}

	mime, ext, err := detectPublicImageType(rawBytes)
	if err != nil {
		return "", "", err
	}

	cleanSub := sanitizeSubDir(subDir)
	randBuf := make([]byte, 6)
	_, _ = rand.Read(randBuf)
	fileName := fmt.Sprintf("%s-%d-%s%s", cleanSub, time.Now().UnixNano()/1e6, hex.EncodeToString(randBuf), ext)

	supaURL := strings.TrimRight(strings.TrimSpace(os.Getenv("SUPABASE_URL")), "/")
	supaKey := strings.TrimSpace(os.Getenv("SUPABASE_SERVICE_ROLE_KEY"))
	if supaURL != "" && supaKey != "" {
		bucket := strings.TrimSpace(os.Getenv("SUPABASE_PUBLIC_BUCKET"))
		if bucket == "" {
			bucket = defaultSupabasePublicBkt
		}
		objectPath := fmt.Sprintf("%s/%s", cleanSub, fileName)
		uploadURL := fmt.Sprintf("%s/storage/v1/object/%s/%s", supaURL, bucket, objectPath)

		req, reqErr := http.NewRequest(http.MethodPost, uploadURL, bytes.NewReader(rawBytes))
		if reqErr != nil {
			return "", "", fmt.Errorf("gagal membuat request Supabase Storage: %w", reqErr)
		}
		req.Header.Set("Authorization", "Bearer "+supaKey)
		req.Header.Set("apikey", supaKey)
		req.Header.Set("Content-Type", mime)
		req.Header.Set("x-upsert", "true")

		client := &http.Client{Timeout: 15 * time.Second}
		resp, doErr := client.Do(req)
		if doErr != nil {
			return "", "", fmt.Errorf("gagal mengunggah foto ke Supabase Storage: %w", doErr)
		}
		defer resp.Body.Close()
		if resp.StatusCode >= 200 && resp.StatusCode < 300 {
			return fmt.Sprintf("%s/storage/v1/object/public/%s/%s", supaURL, bucket, objectPath), "supabase", nil
		}
		errBody, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
		return "", "", fmt.Errorf("Supabase Storage menolak unggahan (%d): %s", resp.StatusCode, strings.TrimSpace(string(errBody)))
	}

	rootDir := strings.TrimSpace(os.Getenv("PUBLIC_UPLOAD_DIR"))
	if rootDir == "" {
		rootDir = defaultPublicUploadDir
	}
	targetDir := filepath.Join(rootDir, cleanSub)
	if mkErr := os.MkdirAll(targetDir, 0o755); mkErr != nil {
		return "", "", fmt.Errorf("gagal menyiapkan direktori upload publik: %w", mkErr)
	}
	fullPath := filepath.Join(targetDir, fileName)
	if wErr := os.WriteFile(fullPath, rawBytes, 0o644); wErr != nil {
		return "", "", fmt.Errorf("gagal menyimpan file foto publik: %w", wErr)
	}

	// Prefix /api/v1/uploads bekerja di Mobile (ApiConfig.resolveMediaUrl) maupun Web Admin (Vite proxy /api)
	return fmt.Sprintf("/api/v1/uploads/%s/%s", cleanSub, fileName), "local_public", nil
}

// ExternalizePhotoDataURI mengubah nilai foto berbentuk Base64 Data URI menjadi file fisik
// di storage dan mengembalikan URL pendek. Jika sudah berupa URL/path, dikembalikan apa adanya.
func ExternalizePhotoDataURI(subDir, photoURL string) (string, error) {
	trimmed := strings.TrimSpace(photoURL)
	if trimmed == "" {
		return "", nil
	}
	lower := strings.ToLower(trimmed)
	if !strings.HasPrefix(lower, "data:image/") {
		return trimmed, nil
	}
	for _, prefix := range allowedImageDataURIPrefixes {
		if strings.HasPrefix(lower, prefix) {
			encoded := strings.TrimSpace(trimmed[len(prefix):])
			if encoded == "" {
				return "", ErrPhotoInvalidFormat
			}
			decoded, err := base64.StdEncoding.DecodeString(encoded)
			if err != nil || len(decoded) == 0 {
				return "", ErrPhotoInvalidFormat
			}
			storedURL, _, err := StorePublicPhoto(subDir, decoded)
			if err != nil {
				return "", err
			}
			return storedURL, nil
		}
	}
	return "", ErrPhotoInvalidFormat
}
