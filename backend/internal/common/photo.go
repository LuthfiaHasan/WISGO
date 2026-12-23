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

// DefaultMaxPhotoDataURILen batas panjang maksimal data URI foto (~5 MB binary setelah Base64)
const (
	DefaultMaxPhotoDataURILen = 7 * 1024 * 1024
	MaxPublicPhotoBytes       = DefaultMaxPhotoBytes // 5 MB seragam seluruh foto publik (Mobile, Web Admin & Backend)
	defaultPublicUploadDir    = "./uploads"
	defaultSupabasePublicBkt  = "destination-photos"
	defaultSupabaseAvatarBkt  = "avatars"
	defaultSupabaseKYCBkt     = "open-trip-kyc"
)

// IsCloudMediaStorageConfigured mengembalikan true bila SUPABASE_URL dan
// SUPABASE_SERVICE_ROLE_KEY telah diisi sehingga upload media tersimpan ke Cloud Storage.
func IsCloudMediaStorageConfigured() bool {
	return strings.TrimSpace(os.Getenv("SUPABASE_URL")) != "" &&
		strings.TrimSpace(os.Getenv("SUPABASE_SERVICE_ROLE_KEY")) != ""
}

// CloudMediaStorageStatus mengembalikan status konfigurasi Supabase Storage beserta nama bucket aktif.
func CloudMediaStorageStatus() (configured bool, publicBucket, avatarBucket, kycBucket string) {
	configured = IsCloudMediaStorageConfigured()
	publicBucket = strings.TrimSpace(os.Getenv("SUPABASE_PUBLIC_BUCKET"))
	if publicBucket == "" {
		publicBucket = defaultSupabasePublicBkt
	}
	avatarBucket = strings.TrimSpace(os.Getenv("SUPABASE_AVATAR_BUCKET"))
	if avatarBucket == "" {
		avatarBucket = defaultSupabaseAvatarBkt
	}
	kycBucket = strings.TrimSpace(os.Getenv("SUPABASE_KYC_BUCKET"))
	if kycBucket == "" {
		kycBucket = defaultSupabaseKYCBkt
	}
	return configured, publicBucket, avatarBucket, kycBucket
}

var (
	ErrPhotoEmpty         = errors.New("foto wajib diisi")
	ErrPhotoInvalidFormat = errors.New("format foto tidak didukung; gunakan file JPG, PNG, atau WEBP")
	ErrPhotoTooLarge      = errors.New("ukuran foto melebihi batas maksimal 5 MB")
	ErrPanoramaTooLarge   = errors.New("ukuran foto 360° melebihi batas maksimal 15 MB")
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
			// Pindai isi file Base64 terhadap malware/polyglot/skrip tersembunyi
			if scanErr := ScanUploadedFile(decoded); scanErr != nil {
				return fmt.Errorf("%w: %w", ErrPhotoInvalidFormat, scanErr)
			}
			if detected == "image/webp" {
				if webpErr := ValidateWebPStructure(decoded); webpErr != nil {
					return fmt.Errorf("%w: %w", ErrPhotoInvalidFormat, webpErr)
				}
			}
			return nil
		}
	}

	return ErrPhotoInvalidFormat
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

// StorePublicPhoto memvalidasi & mengompresi gambar publik (maks 5 MB, resize proporsional Catmull-Rom <=1920px,
// hapus EXIF/GPS, tolak polyglot/SVG/bomb) lalu menyimpannya ke Supabase Storage atau `./uploads/<subDir>/`.
func StorePublicPhoto(subDir string, rawBytes []byte) (url string, storage string, err error) {
	if len(rawBytes) == 0 {
		return "", "", ErrPhotoEmpty
	}

	cleanBytes, mime, ext, _, _, valErr := ValidateAndCompressPhoto(
		rawBytes,
		MaxPublicPhotoBytes,
		DefaultMaxPhotoEdgePx,
		DefaultPhotoJPEGQuality,
	)
	if valErr != nil {
		if errors.Is(valErr, ErrMediaEmpty) {
			return "", "", ErrPhotoEmpty
		}
		if errors.Is(valErr, ErrMediaTooLarge) {
			return "", "", ErrPhotoTooLarge
		}
		if errors.Is(valErr, ErrMediaScannerUnavailable) {
			return "", "", valErr
		}
		if errors.Is(valErr, ErrMediaThreatDetected) {
			return "", "", fmt.Errorf("%w: %w", ErrPhotoInvalidFormat, valErr)
		}
		return "", "", ErrPhotoInvalidFormat
	}

	return storePublicMediaBytes(subDir, cleanBytes, mime, ext)
}

// StorePanorama360Photo memvalidasi & mengompresi foto panorama 360° equirectangular
// (maks 15 MB, resize Catmull-Rom <=4096px JPEG Q88) lalu menyimpannya ke Supabase Storage atau `./uploads/<subDir>/`.
func StorePanorama360Photo(subDir string, rawBytes []byte) (url string, storage string, err error) {
	if len(rawBytes) == 0 {
		return "", "", ErrPhotoEmpty
	}

	cleanBytes, mime, ext, _, _, valErr := ValidateAndCompressPanorama360(rawBytes)
	if valErr != nil {
		if errors.Is(valErr, ErrMediaEmpty) {
			return "", "", ErrPhotoEmpty
		}
		if errors.Is(valErr, ErrMediaTooLarge) {
			return "", "", ErrPanoramaTooLarge
		}
		if errors.Is(valErr, ErrMediaScannerUnavailable) {
			return "", "", valErr
		}
		if errors.Is(valErr, ErrMediaThreatDetected) {
			return "", "", fmt.Errorf("%w: %w", ErrPhotoInvalidFormat, valErr)
		}
		return "", "", ErrPhotoInvalidFormat
	}

	return storePublicMediaBytes(subDir, cleanBytes, mime, ext)
}

func storePublicMediaBytes(subDir string, cleanBytes []byte, mime, ext string) (url string, storage string, err error) {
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

		req, reqErr := http.NewRequest(http.MethodPost, uploadURL, bytes.NewReader(cleanBytes))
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
	if wErr := os.WriteFile(fullPath, cleanBytes, 0o644); wErr != nil {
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

// ExternalizePanorama360DataURI mengubah foto panorama 360° berbentuk Base64 Data URI menjadi file fisik
// (maks 15 MB, 4K equirectangular) dan mengembalikan URL pendek. Jika sudah URL/path, dikembalikan apa adanya.
func ExternalizePanorama360DataURI(subDir, photoURL string) (string, error) {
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
			storedURL, _, err := StorePanorama360Photo(subDir, decoded)
			if err != nil {
				return "", err
			}
			return storedURL, nil
		}
	}
	return "", ErrPhotoInvalidFormat
}
