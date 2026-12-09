package auth

import (
	"bytes"
	"errors"
	"fmt"
	"io"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
)

const (
	maxAvatarUploadBytes = 2 * 1024 * 1024 // 2 MB
	maxAvatarEdgePx      = 800             // 800px tajam untuk avatar Retina & hemat storage
	defaultAvatarBucket  = "avatars"
)

var (
	avatarLocalDir          = filepath.Join("uploads", "avatars")
	ErrAvatarFileTooLarge   = errors.New("ukuran foto profil melebihi batas maksimal 2 MB")
	ErrAvatarInvalidImage   = errors.New("format foto profil harus berupa gambar JPG, PNG, atau WEBP")
	ErrAvatarStorageFailure = errors.New("gagal menyimpan foto profil ke penyimpanan")
)

// storeProfileAvatar memvalidasi magic-bytes, mengompresi/membersihkan EXIF via ValidateAndCompressPhoto,
// dan menyimpannya ke Supabase Storage atau fallback ke ./uploads/avatars/.
func storeProfileAvatar(userID string, data []byte) (string, error) {
	if len(data) == 0 {
		return "", ErrAvatarInvalidImage
	}
	if len(data) > maxAvatarUploadBytes {
		return "", ErrAvatarFileTooLarge
	}

	cleanBytes, mimeType, ext, _, _, err := common.ValidateAndCompressPhoto(
		data,
		maxAvatarUploadBytes,
		maxAvatarEdgePx,
		common.DefaultPhotoJPEGQuality,
	)
	if err != nil {
		if errors.Is(err, common.ErrMediaTooLarge) {
			return "", ErrAvatarFileTooLarge
		}
		return "", ErrAvatarInvalidImage
	}

	safeUser := sanitizeAvatarFileSegment(userID)
	fileName := fmt.Sprintf("avatar_%s_%d%s", safeUser, time.Now().UnixNano(), ext)

	supabaseURL := strings.TrimRight(strings.TrimSpace(os.Getenv("SUPABASE_URL")), "/")
	serviceKey := strings.TrimSpace(os.Getenv("SUPABASE_SERVICE_ROLE_KEY"))
	if supabaseURL != "" && serviceKey != "" {
		bucket := strings.TrimSpace(os.Getenv("SUPABASE_AVATAR_BUCKET"))
		if bucket == "" {
			bucket = defaultAvatarBucket
		}
		objectPath := fmt.Sprintf("%s/%s", safeUser, fileName)
		uploadEndpoint := fmt.Sprintf("%s/storage/v1/object/%s/%s", supabaseURL, bucket, objectPath)

		req, err := http.NewRequest(http.MethodPost, uploadEndpoint, bytes.NewReader(cleanBytes))
		if err != nil {
			return "", fmt.Errorf("%w: %v", ErrAvatarStorageFailure, err)
		}
		req.Header.Set("Authorization", "Bearer "+serviceKey)
		req.Header.Set("apikey", serviceKey)
		req.Header.Set("Content-Type", mimeType)
		req.Header.Set("x-upsert", "true")

		client := &http.Client{Timeout: 15 * time.Second}
		resp, err := client.Do(req)
		if err != nil {
			return "", fmt.Errorf("%w: %v", ErrAvatarStorageFailure, err)
		}
		defer resp.Body.Close()
		if resp.StatusCode < 200 || resp.StatusCode >= 300 {
			errBody, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
			return "", fmt.Errorf("%w: supabase status %d (%s)", ErrAvatarStorageFailure, resp.StatusCode, strings.TrimSpace(string(errBody)))
		}
		return fmt.Sprintf("%s/storage/v1/object/public/%s/%s", supabaseURL, bucket, objectPath), nil
	}

	if err := os.MkdirAll(avatarLocalDir, 0755); err != nil {
		return "", fmt.Errorf("%w: %v", ErrAvatarStorageFailure, err)
	}
	destPath := filepath.Join(avatarLocalDir, fileName)
	if err := os.WriteFile(destPath, cleanBytes, 0644); err != nil {
		return "", fmt.Errorf("%w: %v", ErrAvatarStorageFailure, err)
	}
	return "/uploads/avatars/" + fileName, nil
}

func sanitizeAvatarFileSegment(raw string) string {
	var b strings.Builder
	for _, r := range strings.TrimSpace(raw) {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			b.WriteRune(r)
		}
	}
	if b.Len() == 0 {
		return "user"
	}
	return b.String()
}
