package community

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
	maxKYCFileBytes        = 512 * 1024 // 512 KB (selaras batas 250 KB FE dengan margin aman)
	defaultPrivateKYCDir   = "./private_uploads/kyc"
	defaultSupabaseKYCBkt  = "open-trip-kyc"
)

var (
	ErrKYCFileEmpty       = errors.New("File dokumen KYC wajib diunggah")
	ErrKYCFileTooLarge    = errors.New("Ukuran file dokumen KYC melebihi batas maksimal 512 KB")
	ErrKYCFileInvalidType = errors.New("Format file KYC tidak valid (gunakan JPG, PNG, atau WEBP)")
	ErrKYCDocTypeInvalid  = errors.New("doc_type tidak valid (gunakan 'ktp' atau 'license')")
)

func detectKYCImageExt(data []byte) (string, string, error) {
	mime := http.DetectContentType(data)
	switch mime {
	case "image/jpeg":
		return mime, ".jpg", nil
	case "image/png":
		return mime, ".png", nil
	case "image/webp":
		return mime, ".webp", nil
	default:
		return "", "", ErrKYCFileInvalidType
	}
}

func sanitizePathSegment(raw string) string {
	cleaned := strings.TrimSpace(raw)
	if cleaned == "" {
		return "unknown"
	}
	var b strings.Builder
	for _, r := range cleaned {
		if (r >= 'a' && r <= 'z') || (r >= 'A' && r <= 'Z') || (r >= '0' && r <= '9') || r == '-' || r == '_' {
			b.WriteRune(r)
		}
	}
	if b.Len() == 0 {
		return "unknown"
	}
	return b.String()
}

// storeKYCDocument mengunggah file KTP/Lisensi ke Supabase Storage (jika env tersedia)
// atau fallback ke direktori lokal privat (hanya diakses melalui endpoint Admin RBAC).
func storeKYCDocument(userID, docType string, data []byte) (*UploadKYCDocumentResponse, error) {
	normType := strings.ToLower(strings.TrimSpace(docType))
	if normType != "ktp" && normType != "license" {
		return nil, ErrKYCDocTypeInvalid
	}
	if len(data) == 0 {
		return nil, ErrKYCFileEmpty
	}
	if len(data) > maxKYCFileBytes {
		return nil, ErrKYCFileTooLarge
	}

	// Re-encode & kompresi tajam dokumen KYC (<=1600px, Q86) untuk menghapus metadata EXIF & anti-polyglot
	cleanBytes, mime, ext, _, _, err := common.ValidateAndCompressPhoto(data, maxKYCFileBytes, common.DefaultMaxPhotoEdgePx, common.DefaultPhotoJPEGQuality)
	if err != nil {
		return nil, ErrKYCFileInvalidType
	}
	data = cleanBytes

	safeUser := sanitizePathSegment(userID)
	fileName := fmt.Sprintf("%s_%s%s", safeUser, generateID("kyc-"+normType), ext)
	nowStr := time.Now().UTC().Format(time.RFC3339)

	// 1. Jika SUPABASE_URL + SUPABASE_SERVICE_ROLE_KEY dikonfigurasi -> unggah ke Supabase Storage private bucket
	supaURL := strings.TrimRight(strings.TrimSpace(os.Getenv("SUPABASE_URL")), "/")
	supaKey := strings.TrimSpace(os.Getenv("SUPABASE_SERVICE_ROLE_KEY"))
	if supaURL != "" && supaKey != "" {
		bucket := strings.TrimSpace(os.Getenv("SUPABASE_KYC_BUCKET"))
		if bucket == "" {
			bucket = defaultSupabaseKYCBkt
		}
		objectPath := fmt.Sprintf("%s/%s", safeUser, fileName)
		uploadURL := fmt.Sprintf("%s/storage/v1/object/%s/%s", supaURL, bucket, objectPath)

		req, reqErr := http.NewRequest(http.MethodPost, uploadURL, bytes.NewReader(data))
		if reqErr != nil {
			return nil, fmt.Errorf("gagal membuat request Supabase Storage: %w", reqErr)
		}
		req.Header.Set("Authorization", "Bearer "+supaKey)
		req.Header.Set("apikey", supaKey)
		req.Header.Set("Content-Type", mime)
		req.Header.Set("x-upsert", "true")

		client := &http.Client{Timeout: 15 * time.Second}
		resp, doErr := client.Do(req)
		if doErr != nil {
			return nil, fmt.Errorf("gagal mengunggah dokumen KYC ke Supabase Storage: %w", doErr)
		}
		defer resp.Body.Close()
		if resp.StatusCode >= 200 && resp.StatusCode < 300 {
			return &UploadKYCDocumentResponse{
				URL:        fmt.Sprintf("%s/storage/v1/object/authenticated/%s/%s", supaURL, bucket, objectPath),
				DocType:    normType,
				Storage:    "supabase",
				UploadedAt: nowStr,
			}, nil
		}
		errBody, _ := io.ReadAll(io.LimitReader(resp.Body, 512))
		return nil, fmt.Errorf("Supabase Storage menolak unggahan (%d): %s", resp.StatusCode, strings.TrimSpace(string(errBody)))
	}

	// 2. Fallback lokal privat (di luar folder ./uploads publik)
	dir := strings.TrimSpace(os.Getenv("PRIVATE_KYC_UPLOAD_DIR"))
	if dir == "" {
		dir = defaultPrivateKYCDir
	}
	if mkErr := os.MkdirAll(dir, 0700); mkErr != nil {
		return nil, fmt.Errorf("gagal menyiapkan direktori penyimpanan KYC: %w", mkErr)
	}
	fullPath := filepath.Join(dir, fileName)
	if wErr := os.WriteFile(fullPath, data, 0600); wErr != nil {
		return nil, fmt.Errorf("gagal menyimpan file dokumen KYC: %w", wErr)
	}

	return &UploadKYCDocumentResponse{
		URL:        "/api/v1/admin/community/kyc-files/" + fileName,
		DocType:    normType,
		Storage:    "local_private",
		UploadedAt: nowStr,
	}, nil
}

func resolvePrivateKYCFilePath(fileName string) (string, error) {
	base := filepath.Base(strings.TrimSpace(fileName))
	if base == "" || base == "." || base == ".." || strings.ContainsAny(base, `/\`) {
		return "", errors.New("nama file tidak valid")
	}
	dir := strings.TrimSpace(os.Getenv("PRIVATE_KYC_UPLOAD_DIR"))
	if dir == "" {
		dir = defaultPrivateKYCDir
	}
	fullPath := filepath.Join(dir, base)
	if _, err := os.Stat(fullPath); err != nil {
		return "", err
	}
	return fullPath, nil
}
