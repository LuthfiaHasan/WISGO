package common

import (
	"encoding/base64"
	"errors"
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
		strings.HasPrefix(lower, "/") {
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
			if err != nil || len(decoded) == 0 {
				return ErrPhotoInvalidFormat
			}
			return nil
		}
	}

	return ErrPhotoInvalidFormat
}
