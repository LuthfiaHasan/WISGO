package middleware

import (
	"net/http"
	"os"
	"strings"

	"github.com/gin-gonic/gin"
)

func getAllowedCORSOrigins() []string {
	raw := strings.TrimSpace(os.Getenv("CORS_ALLOWED_ORIGINS"))
	if raw == "" {
		return []string{
			"http://localhost:5173",
			"http://localhost:3000",
			"http://127.0.0.1:5173",
			"http://127.0.0.1:3000",
		}
	}
	parts := strings.Split(raw, ",")
	out := make([]string, 0, len(parts))
	for _, p := range parts {
		if trimmed := strings.TrimSpace(p); trimmed != "" {
			out = append(out, trimmed)
		}
	}
	return out
}

func isOriginAllowed(origin string, allowlist []string, isProd bool) bool {
	if origin == "" {
		return false
	}
	for _, allowed := range allowlist {
		if allowed == "*" && !isProd {
			return true
		}
		if strings.EqualFold(origin, allowed) {
			return true
		}
	}
	// Di development/non-prod, izinkan port localhost Flutter Web / Vite secara fleksibel
	if !isProd {
		low := strings.ToLower(origin)
		if strings.HasPrefix(low, "http://localhost:") || strings.HasPrefix(low, "http://127.0.0.1:") {
			return true
		}
	}
	return false
}

// CORSMiddleware menerapkan CORS allowlist yang aman untuk Web Admin (HttpOnly cookie credentials)
// dan aplikasi klien, tanpa wildcard '*' di lingkungan produksi.
func CORSMiddleware() gin.HandlerFunc {
	return func(c *gin.Context) {
		isProd := strings.EqualFold(strings.TrimSpace(os.Getenv("APP_ENV")), "production")
		origin := strings.TrimSpace(c.GetHeader("Origin"))
		allowlist := getAllowedCORSOrigins()

		if origin != "" && isOriginAllowed(origin, allowlist, isProd) {
			c.Writer.Header().Set("Access-Control-Allow-Origin", origin)
			c.Writer.Header().Set("Access-Control-Allow-Credentials", "true")
			c.Writer.Header().Set("Vary", "Origin")
		} else if origin == "" && !isProd {
			c.Writer.Header().Set("Access-Control-Allow-Origin", "*")
		}

		c.Writer.Header().Set("Access-Control-Allow-Methods", "GET, POST, PUT, PATCH, DELETE, OPTIONS")
		c.Writer.Header().Set("Access-Control-Allow-Headers", "Content-Type, Authorization, X-Requested-With, Origin, Accept, X-Request-ID")
		c.Writer.Header().Set("Access-Control-Max-Age", "3600")

		if c.Request.Method == http.MethodOptions {
			c.AbortWithStatus(http.StatusNoContent)
			return
		}

		c.Next()
	}
}
