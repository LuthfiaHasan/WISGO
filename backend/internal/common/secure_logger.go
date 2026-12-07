package common

import (
	"crypto/aes"
	"crypto/cipher"
	"crypto/rand"
	"crypto/sha256"
	"database/sql"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"log"
	"net/http"
	"os"
	"path/filepath"
	"regexp"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
)

const encryptedLogPrefix = "enc_v1:"

var (
	secureLogMu    sync.RWMutex
	secureLogDB    *sql.DB
	secureLogKey   []byte
	secureLogFile  string

	reBearerToken  = regexp.MustCompile(`(?i)bearer\s+[A-Za-z0-9\-_\.=]+`)
	rePostgresURL  = regexp.MustCompile(`(?i)postgres(?:ql)?://[^\s"']+`)
	rePhoneID      = regexp.MustCompile(`\b(?:62|0)8[1-9][0-9]{7,11}\b`)
	rePasswordKV   = regexp.MustCompile(`(?i)(password|passwd|secret|api_key|token)\s*[:=]\s*["']?[^\s"',}]+["']?`)
)

// EncryptedErrorRecord mewakili struktur detail error internal sebelum dienkripsi AES-256-GCM.
type EncryptedErrorRecord struct {
	ErrorRef   string `json:"error_ref"`
	Timestamp  string `json:"timestamp"`
	Method     string `json:"method"`
	Endpoint   string `json:"endpoint"`
	ClientIP   string `json:"client_ip"`
	UserID     string `json:"user_id,omitempty"`
	Detail     string `json:"detail"`
	StatusCode int    `json:"status_code"`
}

// ConfigureSecureLogger mengatur kunci enkripsi AES-256-GCM (derived SHA-256 -> 32 byte),
// koneksi DB opsional (tabel encrypted_error_logs), dan path file log terenkripsi.
func ConfigureSecureLogger(rawKey string, db *sql.DB, logFilePath string) {
	secureLogMu.Lock()
	defer secureLogMu.Unlock()

	trimmed := strings.TrimSpace(rawKey)
	if trimmed != "" {
		sum := sha256.Sum256([]byte(trimmed))
		secureLogKey = sum[:]
	}
	secureLogDB = db
	if strings.TrimSpace(logFilePath) != "" {
		secureLogFile = strings.TrimSpace(logFilePath)
	}
}

func getActiveLogKey() []byte {
	secureLogMu.RLock()
	if len(secureLogKey) == 32 {
		k := make([]byte, 32)
		copy(k, secureLogKey)
		secureLogMu.RUnlock()
		return k
	}
	secureLogMu.RUnlock()

	envKey := strings.TrimSpace(os.Getenv("LOG_ENCRYPTION_KEY"))
	if envKey == "" {
		envKey = strings.TrimSpace(os.Getenv("JWT_SECRET"))
	}
	if envKey == "" {
		envKey = "ephemeral-fallback-log-key-dev-only"
	}
	sum := sha256.Sum256([]byte(envKey))
	return sum[:]
}

// RedactSensitive menyamarkan PII dan kredensial sensitif (token Bearer, DSN DB, nomor HP, password)
// agar tidak pernah bocor dalam teks polos.
func RedactSensitive(raw string) string {
	s := reBearerToken.ReplaceAllString(raw, "Bearer [REDACTED]")
	s = rePostgresURL.ReplaceAllString(s, "postgres://[REDACTED]")
	s = rePasswordKV.ReplaceAllString(s, "$1=[REDACTED]")
	s = rePhoneID.ReplaceAllStringFunc(s, func(m string) string {
		if len(m) <= 6 {
			return "[PHONE_REDACTED]"
		}
		return m[:4] + strings.Repeat("*", len(m)-6) + m[len(m)-2:]
	})
	return s
}

// EncryptLogPayload mengenkripsi payload log dengan AES-256-GCM + nonce acak 12 byte.
func EncryptLogPayload(plaintext []byte, keyOverride ...[]byte) (string, error) {
	key := getActiveLogKey()
	if len(keyOverride) > 0 && len(keyOverride[0]) > 0 {
		sum := sha256.Sum256(keyOverride[0])
		key = sum[:]
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return "", err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return "", err
	}
	nonce := make([]byte, gcm.NonceSize())
	if _, err := io.ReadFull(rand.Reader, nonce); err != nil {
		return "", err
	}
	sealed := gcm.Seal(nonce, nonce, plaintext, nil)
	return encryptedLogPrefix + base64.StdEncoding.EncodeToString(sealed), nil
}

// DecryptLogPayload mendekripsi kembali log AES-256-GCM (hanya untuk investigasi admin dengan kunci valid).
func DecryptLogPayload(encrypted string, keyOverride ...[]byte) ([]byte, error) {
	if !strings.HasPrefix(encrypted, encryptedLogPrefix) {
		return nil, errors.New("format log terenkripsi tidak valid")
	}
	raw, err := base64.StdEncoding.DecodeString(strings.TrimPrefix(encrypted, encryptedLogPrefix))
	if err != nil {
		return nil, err
	}
	key := getActiveLogKey()
	if len(keyOverride) > 0 && len(keyOverride[0]) > 0 {
		sum := sha256.Sum256(keyOverride[0])
		key = sum[:]
	}
	block, err := aes.NewCipher(key)
	if err != nil {
		return nil, err
	}
	gcm, err := cipher.NewGCM(block)
	if err != nil {
		return nil, err
	}
	ns := gcm.NonceSize()
	if len(raw) < ns {
		return nil, errors.New("ciphertext terlalu pendek")
	}
	return gcm.Open(nil, raw[:ns], raw[ns:], nil)
}

func generateErrorRef() string {
	b := make([]byte, 3)
	_, _ = rand.Read(b)
	return fmt.Sprintf("ERR-%s-%s", time.Now().UTC().Format("20060102"), strings.ToUpper(hex.EncodeToString(b)))
}

// RecordEncryptedError mengenkripsi error internal dan menyimpannya ke DB (encrypted_error_logs)
// serta log terenkripsi tanpa pernah mencetak detail sensitif dalam teks polos.
func RecordEncryptedError(c *gin.Context, statusCode int, internalErr error) string {
	ref := generateErrorRef()
	detail := "internal_error"
	if internalErr != nil {
		detail = RedactSensitive(internalErr.Error())
	}

	rec := EncryptedErrorRecord{
		ErrorRef:   ref,
		Timestamp:  time.Now().UTC().Format(time.RFC3339),
		StatusCode: statusCode,
		Detail:     detail,
	}
	if c != nil {
		if c.Request != nil {
			rec.Method = c.Request.Method
			if c.FullPath() != "" {
				rec.Endpoint = c.FullPath()
			} else if c.Request.URL != nil {
				rec.Endpoint = c.Request.URL.Path
			}
		}
		rec.ClientIP = c.ClientIP()
		if uid := c.GetString("user_id"); uid != "" {
			rec.UserID = uid
		}
	}

	plainBytes, _ := json.Marshal(rec)
	encPayload, encErr := EncryptLogPayload(plainBytes)
	if encErr != nil {
		log.Printf("[SEC-ERR ref=%s] status=%d (enkripsi gagal)", ref, statusCode)
		return ref
	}

	// Hanya cetak referensi & ciphertext (bukan error mentah SQL/internal!)
	log.Printf("[SEC-ERR ref=%s method=%s path=%s status=%d] %s", ref, rec.Method, rec.Endpoint, statusCode, encPayload)

	secureLogMu.RLock()
	db := secureLogDB
	logFile := secureLogFile
	secureLogMu.RUnlock()

	if db != nil {
		go func(r EncryptedErrorRecord, cipherText string) {
			_, _ = db.Exec(`
				INSERT INTO encrypted_error_logs (id, error_ref, endpoint, http_method, encrypted_payload, created_at)
				VALUES ($1, $2, $3, $4, $5, NOW())
				ON CONFLICT (id) DO NOTHING;
			`, r.ErrorRef, r.ErrorRef, r.Endpoint, r.Method, cipherText)
		}(rec, encPayload)
	}

	if logFile != "" {
		go func(line string) {
			_ = os.MkdirAll(filepath.Dir(logFile), 0o700)
			f, err := os.OpenFile(logFile, os.O_APPEND|os.O_CREATE|os.O_WRONLY, 0o600)
			if err == nil {
				defer f.Close()
				_, _ = f.WriteString(line + "\n")
			}
		}(fmt.Sprintf("%s %s %s", rec.Timestamp, ref, encPayload))
	}

	return ref
}

// LogAndRespondInternalError mencatat detail error secara terenkripsi (AES-256-GCM)
// dan hanya mengembalikan pesan ramah + error_ref ke client (anti kebocoran stack/SQL).
func LogAndRespondInternalError(c *gin.Context, publicMessage string, internalErr error) {
	if strings.TrimSpace(publicMessage) == "" {
		publicMessage = "Terjadi kesalahan internal pada server. Silakan coba beberapa saat lagi."
	}
	ref := RecordEncryptedError(c, http.StatusInternalServerError, internalErr)
	Error(c, http.StatusInternalServerError, publicMessage, gin.H{
		"code":      "INTERNAL_SERVER_ERROR",
		"error_ref": ref,
	})
}
