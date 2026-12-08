package common

import (
	"encoding/base64"
	"errors"
	"net/http"
	"strings"
)

// DefaultMaxPhotoDataURILen batas panjang maksimal data URI foto (~2 MB binary setelah Base64)
const DefaultMaxPhotoDataURILen = 3 * 1024 * 1024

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
