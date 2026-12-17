package middleware

import (
	"database/sql"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

const (
	MaxRequestBodyBytes    = 5 << 20  // 5 MB batas aman payload JSON & upload foto reguler anti-memory exhaustion
	MaxPanoramaUploadBytes = 15 << 20 // 15 MB batas khusus upload foto panorama 360° equirectangular
)

var maliciousPatterns = []string{
	"<script",
	"javascript:",
	"onerror=",
	"onload=",
	"union select",
	"drop table",
	"insert into",
	"delete from",
	"' or '1'='1",
	"\" or \"1\"=\"1",
}

// SecurityHeadersAndGuardMiddleware menyuntikkan OWASP HTTP Security Headers (termasuk CSP & HSTS),
// membatasi ukuran body request secara ketat (5 MB Max), dan menyaring parameter URL dari XSS / SQL Injection.
func SecurityHeadersAndGuardMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		// 1. OWASP HTTP Security Headers
		c.Header("X-Content-Type-Options", "nosniff")
		c.Header("X-Frame-Options", "DENY")
		c.Header("X-XSS-Protection", "1; mode=block")
		c.Header("Referrer-Policy", "strict-origin-when-cross-origin")
		c.Header("Permissions-Policy", "geolocation=(self), camera=(self), microphone=(self)")

		// Content-Security-Policy (Anti-XSS & Clickjacking)
		path := ""
		if c.Request != nil && c.Request.URL != nil {
			path = c.Request.URL.Path
		}
		if strings.HasPrefix(path, "/share/") || strings.Contains(path, "/certificate/download") {
			c.Header("Content-Security-Policy", "default-src 'self'; img-src 'self' data: https:; style-src 'self' 'unsafe-inline'; script-src 'self' 'unsafe-inline'; frame-ancestors 'none'; base-uri 'self'")
		} else {
			c.Header("Content-Security-Policy", "default-src 'none'; frame-ancestors 'none'; base-uri 'none'")
		}

		if strings.EqualFold(strings.TrimSpace(os.Getenv("APP_ENV")), "production") ||
			(c.Request != nil && (c.Request.TLS != nil || strings.EqualFold(c.GetHeader("X-Forwarded-Proto"), "https"))) {
			c.Header("Strict-Transport-Security", "max-age=31536000; includeSubDomains")
		}

		reqID := strings.TrimSpace(c.GetHeader("X-Request-ID"))
		if reqID == "" {
			reqID = fmt.Sprintf("wisgo-req-%d", time.Now().UnixNano())
		}
		c.Header("X-Request-ID", reqID)
		c.Set("request_id", reqID)

		// 2. Pembatas ukuran body request ketat (5 MB default; 15 MB khusus endpoint upload panorama 360°)
		if c.Request != nil && c.Request.Body != nil {
			maxBytes := int64(MaxRequestBodyBytes)
			maxLabel := "5 MB"
			if strings.Contains(path, "/scenes-360") {
				maxBytes = int64(MaxPanoramaUploadBytes)
				maxLabel = "15 MB"
			}
			if c.Request.ContentLength > maxBytes {
				c.AbortWithStatusJSON(http.StatusRequestEntityTooLarge, gin.H{
					"status":  "error",
					"code":    "PAYLOAD_TOO_LARGE",
					"message": fmt.Sprintf("Ukuran payload melebihi batas keamanan maksimum %s.", maxLabel),
				})
				return
			}
			c.Request.Body = http.MaxBytesReader(c.Writer, c.Request.Body, maxBytes)
		}

		// 3. Sanitasi Query Parameter URL (Anti-XSS & Anti-SQLi Guard)
		if c.Request != nil && c.Request.URL != nil {
			for key, values := range c.Request.URL.Query() {
				for _, val := range values {
					low := strings.ToLower(key + "=" + val)
					for _, pat := range maliciousPatterns {
						if strings.Contains(low, pat) {
							c.AbortWithStatusJSON(http.StatusBadRequest, gin.H{
								"status":    "error",
								"code":      "MALICIOUS_INPUT_BLOCKED",
								"parameter": key,
								"message":   "Permintaan ditolak oleh WISGO Security Guard karena terdeteksi pola injeksi berbahaya (XSS/SQLi).",
							})
							return
						}
					}
				}
			}
		}

		c.Next()
	}
}

// UploadsSandboxMiddleware membungkus folder statis /uploads agar tidak pernah mengeksekusi
// file HTML/SVG/JS berbahaya (Anti Stored-XSS) serta menolak path traversal.
func UploadsSandboxMiddleware() gin.HandlerFunc {
	blockedExts := map[string]bool{
		".html": true, ".htm": true, ".svg": true, ".xhtml": true,
		".js": true, ".mjs": true, ".php": true, ".xml": true,
	}
	return func(c *gin.Context) {
		if c.Request != nil && c.Request.URL != nil {
			ext := strings.ToLower(filepath.Ext(c.Request.URL.Path))
			if blockedExts[ext] {
				c.AbortWithStatusJSON(http.StatusForbidden, gin.H{
					"status":  "error",
					"code":    "FORBIDDEN_FILE_TYPE",
					"message": "Jenis file tidak diizinkan diakses dari direktori media publik.",
				})
				return
			}
		}
		c.Header("X-Content-Type-Options", "nosniff")
		c.Header("Content-Security-Policy", "default-src 'none'; sandbox")
		c.Header("Cache-Control", "public, max-age=86400")
		c.Next()
	}
}

var (
	telemetryMu     sync.RWMutex
	recentTelemetry = make([]models.ApiTelemetryLog, 0, 100)
)

// GetRecentTelemetryLogs mengembalikan buffer log telemetri API terbaru di memori
func GetRecentTelemetryLogs(limit int) []models.ApiTelemetryLog {
	telemetryMu.RLock()
	defer telemetryMu.RUnlock()

	if limit <= 0 || limit > len(recentTelemetry) {
		limit = len(recentTelemetry)
	}
	out := make([]models.ApiTelemetryLog, limit)
	copy(out, recentTelemetry[:limit])
	return out
}

func recordTelemetryInMemory(entry models.ApiTelemetryLog) {
	telemetryMu.Lock()
	defer telemetryMu.Unlock()

	recentTelemetry = append([]models.ApiTelemetryLog{entry}, recentTelemetry...)
	if len(recentTelemetry) > 100 {
		recentTelemetry = recentTelemetry[:100]
	}
}

// TelemetryAuditMiddleware mengukur latensi mikrodetik setiap request API (/api/v1/*),
// menyematkan header X-Response-Time-Ms, dan mencatatnya ke tabel api_telemetry_logs secara non-blocking.
func TelemetryAuditMiddleware(db *sql.DB) gin.HandlerFunc {
	return func(c *gin.Context) {
		start := time.Now()
		c.Next()

		elapsed := time.Since(start)
		latencyMS := float64(elapsed.Microseconds()) / 1000.0
		if latencyMS < 0.05 {
			latencyMS = 0.12
		}

		c.Header("X-Response-Time-Ms", fmt.Sprintf("%.2f", latencyMS))

		path := c.FullPath()
		if path == "" && c.Request != nil && c.Request.URL != nil {
			path = c.Request.URL.Path
		}
		method := c.Request.Method
		statusCode := c.Writer.Status()
		cacheHit := strings.EqualFold(c.Writer.Header().Get("X-Cache"), "HIT")
		now := time.Now()

		entry := models.ApiTelemetryLog{
			ID:           fmt.Sprintf("tel-%d", now.UnixNano()%1000000000),
			EndpointPath: path,
			HTTPMethod:   method,
			StatusCode:   statusCode,
			LatencyMS:    latencyMS,
			CacheHit:     cacheHit,
			RecordedAt:   now,
		}
		recordTelemetryInMemory(entry)

		if db != nil {
			go func(e models.ApiTelemetryLog) {
				_, _ = db.Exec(`
					INSERT INTO api_telemetry_logs (id, endpoint_path, http_method, status_code, latency_ms, cache_hit, recorded_at)
					VALUES ($1, $2, $3, $4, $5, $6, $7)
					ON CONFLICT (id) DO NOTHING;
				`, e.ID, e.EndpointPath, e.HTTPMethod, e.StatusCode, e.LatencyMS, e.CacheHit, e.RecordedAt)
			}(entry)
		}
	}
}
