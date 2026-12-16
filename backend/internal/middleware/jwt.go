package middleware

import (
	"crypto/hmac"
	"crypto/rand"
	"crypto/sha256"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"net/http"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/gin-gonic/gin"
)

const (
	AdminSessionCookieName = "wisgo_admin_session"
	RefreshTokenCookieName = "wisgo_refresh_token"
)

var (
	ephemeralJWTSecret string

	revocationMu      sync.RWMutex
	revokedJTIs       = make(map[string]int64) // jti -> exp unix
	revocationChecker func(jti string) bool

	// Token preset pengujian yang ditandatangani secara kriptografis (HMAC-SHA256) saat inisialisasi.
	// Tidak lagi memakai signature palsu atau bypass string statis.
	TokenAdminDispar string
	TokenPokdarwis   string
	TokenTourist     string
	TokenVendor      string
)

func init() {
	raw := make([]byte, 32)
	if _, err := rand.Read(raw); err == nil {
		ephemeralJWTSecret = hex.EncodeToString(raw)
	} else {
		ephemeralJWTSecret = fmt.Sprintf("ephemeral-%d", time.Now().UnixNano())
	}
	RefreshTestPresetTokens()
}

// RefreshTestPresetTokens menandatangani ulang preset token pengujian dengan JWT_SECRET aktif.
// Pada environment production, seluruh preset token dikosongkan agar tidak pernah aktif.
func RefreshTestPresetTokens() {
	if strings.EqualFold(strings.TrimSpace(os.Getenv("APP_ENV")), "production") {
		TokenAdminDispar = ""
		TokenPokdarwis = ""
		TokenTourist = ""
		TokenVendor = ""
		return
	}
	now := time.Now()
	exp := now.Add(24 * time.Hour).Unix()
	TokenAdminDispar, _ = SignHMACToken(map[string]interface{}{
		"sub":  "user-admin-dispar-01",
		"name": "Admin Dispar Sumbar (FS-1)",
		"role": "admin_dispar",
		"jti":  "preset-admin-dispar-01",
		"iat":  now.Unix(),
		"exp":  exp,
	}, "")
	TokenPokdarwis, _ = SignHMACToken(map[string]interface{}{
		"sub":  "user-pokdarwis-01",
		"name": "Uda Zul (Pokdarwis Nagari)",
		"role": "pokdarwis",
		"jti":  "preset-pokdarwis-01",
		"iat":  now.Unix(),
		"exp":  exp,
	}, "")
	TokenTourist, _ = SignHMACToken(map[string]interface{}{
		"sub":  "user-tourist-01",
		"name": "Rizky Pratama (Wisatawan)",
		"role": "tourist",
		"jti":  "preset-tourist-01",
		"iat":  now.Unix(),
		"exp":  exp,
	}, "")
	TokenVendor, _ = SignHMACToken(map[string]interface{}{
		"sub":  "user-vendor-01",
		"name": "Sanggar Budaya Minang (Vendor)",
		"role": "vendor",
		"jti":  "preset-vendor-01",
		"iat":  now.Unix(),
		"exp":  exp,
	}, "")
}

func getJWTSecret() string {
	if s := strings.TrimSpace(os.Getenv("JWT_SECRET")); s != "" {
		return s
	}
	return ephemeralJWTSecret
}

// SetTokenRevocationChecker mendaftarkan callback pengecekan revokasi JTI ke database (user_sessions).
func SetTokenRevocationChecker(fn func(jti string) bool) {
	revocationMu.Lock()
	defer revocationMu.Unlock()
	revocationChecker = fn
}

// RevokeTokenJTI memasukkan JTI ke daftar revokasi memori segera saat logout/reset password.
func RevokeTokenJTI(jti string, expUnix int64) {
	jti = strings.TrimSpace(jti)
	if jti == "" {
		return
	}
	if expUnix <= 0 {
		expUnix = time.Now().Add(24 * time.Hour).Unix()
	}
	revocationMu.Lock()
	defer revocationMu.Unlock()
	now := time.Now().Unix()
	// Pembersihan entri kedaluwarsa secara malas
	for k, v := range revokedJTIs {
		if v < now {
			delete(revokedJTIs, k)
		}
	}
	revokedJTIs[jti] = expUnix
}

// IsTokenRevoked memeriksa apakah JTI telah dicabut (server-side sign-out).
func IsTokenRevoked(jti string) bool {
	jti = strings.TrimSpace(jti)
	if jti == "" {
		return false
	}
	revocationMu.RLock()
	exp, inMem := revokedJTIs[jti]
	checker := revocationChecker
	revocationMu.RUnlock()

	if inMem && exp >= time.Now().Unix() {
		return true
	}
	if checker != nil && checker(jti) {
		return true
	}
	return false
}

// GenerateTokenJTI membuat ID token unik (JTI) untuk pelacakan & revokasi sesi.
func GenerateTokenJTI() string {
	b := make([]byte, 16)
	_, _ = rand.Read(b)
	return "jti-" + hex.EncodeToString(b)
}

// SignHMACToken menandatangani klaim JWT menggunakan algoritma standar HMAC-SHA256 (HS256).
func SignHMACToken(claims map[string]interface{}, secret string) (string, error) {
	if strings.TrimSpace(secret) == "" {
		secret = getJWTSecret()
	}
	headerBytes, _ := json.Marshal(map[string]string{"alg": "HS256", "typ": "JWT"})
	payloadBytes, err := json.Marshal(claims)
	if err != nil {
		return "", err
	}
	headerSeg := base64.RawURLEncoding.EncodeToString(headerBytes)
	payloadSeg := base64.RawURLEncoding.EncodeToString(payloadBytes)
	signingInput := headerSeg + "." + payloadSeg

	mac := hmac.New(sha256.New, []byte(secret))
	_, _ = mac.Write([]byte(signingInput))
	sigSeg := base64.RawURLEncoding.EncodeToString(mac.Sum(nil))
	return fmt.Sprintf("%s.%s", signingInput, sigSeg), nil
}

func verifyHMACSignature(signingInput, sigSegment, secret string) bool {
	if strings.TrimSpace(secret) == "" {
		secret = getJWTSecret()
	}
	mac := hmac.New(sha256.New, []byte(secret))
	_, _ = mac.Write([]byte(signingInput))
	expectedSig := mac.Sum(nil)

	actualSig, err := decodeBase64Segment(sigSegment)
	if err != nil {
		return false
	}
	return hmac.Equal(actualSig, expectedSig)
}

func decodeBase64Segment(seg string) ([]byte, error) {
	if b, err := base64.RawURLEncoding.DecodeString(seg); err == nil {
		return b, nil
	}
	if b, err := base64.URLEncoding.DecodeString(seg); err == nil {
		return b, nil
	}
	if b, err := base64.RawStdEncoding.DecodeString(seg); err == nil {
		return b, nil
	}
	return base64.StdEncoding.DecodeString(seg)
}

func normalizeRole(r string) string {
	switch strings.ToLower(strings.TrimSpace(r)) {
	case "admin_utama", "admin_dispar", "admin", "superadmin":
		return "admin_dispar"
	case "pokdarwis":
		return "pokdarwis"
	case "vendor", "mitra":
		return "vendor"
	case "tourist", "wisatawan", "user":
		return "tourist"
	default:
		return strings.TrimSpace(r)
	}
}

// ResolveTokenClaims memvalidasi JWT secara ketat:
// - Wajib 3 segmen valid dengan header alg == "HS256"
// - Wajib lolos verifikasi kriptografi HMAC-SHA256 (tidak ada bypass signature statis/prefix)
// - Wajib memiliki klaim exp yang belum kedaluwarsa
// - Wajib tidak berada dalam daftar revokasi server-side (JTI)
func ResolveTokenClaims(token string) (role string, userID string, jti string, expUnix int64, valid bool) {
	token = strings.TrimSpace(token)
	if token == "" {
		return "", "", "", 0, false
	}

	parts := strings.Split(token, ".")
	if len(parts) != 3 {
		return "", "", "", 0, false
	}

	// 1. Validasi Header: wajib alg == HS256 (anti alg:none & algorithm confusion)
	headerBytes, err := decodeBase64Segment(parts[0])
	if err != nil {
		return "", "", "", 0, false
	}
	var header struct {
		Alg string `json:"alg"`
		Typ string `json:"typ"`
	}
	if err := json.Unmarshal(headerBytes, &header); err != nil || header.Alg != "HS256" {
		return "", "", "", 0, false
	}

	// 2. Verifikasi tanda tangan kriptografi HMAC-SHA256 secara constant-time
	signingInput := parts[0] + "." + parts[1]
	if !verifyHMACSignature(signingInput, parts[2], getJWTSecret()) {
		return "", "", "", 0, false
	}

	// 3. Parse payload & validasi klaim wajib
	payloadBytes, err := decodeBase64Segment(parts[1])
	if err != nil {
		return "", "", "", 0, false
	}
	var claims map[string]interface{}
	if err := json.Unmarshal(payloadBytes, &claims); err != nil {
		return "", "", "", 0, false
	}

	// Wajib memiliki klaim exp dan belum kedaluwarsa
	expVal, hasExp := claims["exp"]
	if !hasExp {
		return "", "", "", 0, false
	}
	expFloat, ok := expVal.(float64)
	if !ok || expFloat <= 0 || int64(expFloat) < time.Now().Unix() {
		return "", "", "", 0, false
	}
	expUnix = int64(expFloat)

	// Periksa revokasi server-side berdasarkan JTI
	jti, _ = claims["jti"].(string)
	jti = strings.TrimSpace(jti)
	if jti != "" && IsTokenRevoked(jti) {
		return "", "", "", 0, false
	}

	r, _ := claims["role"].(string)
	sub, _ := claims["sub"].(string)
	r = strings.TrimSpace(r)
	sub = strings.TrimSpace(sub)
	if r == "" {
		return "", "", "", 0, false
	}

	return normalizeRole(r), sub, jti, expUnix, true
}

// ResolveTokenRole memvalidasi JWT ketat dan mengembalikan (role, userID, valid).
func ResolveTokenRole(token string) (role string, userID string, valid bool) {
	r, sub, _, _, ok := ResolveTokenClaims(token)
	return r, sub, ok
}

// ExtractBearerOrCookieToken mengekstrak JWT dari header Authorization Bearer atau HttpOnly cookie sesi admin.
func ExtractBearerOrCookieToken(c *gin.Context) string {
	if c == nil {
		return ""
	}
	authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
	if strings.HasPrefix(authHeader, "Bearer ") {
		if tok := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer ")); tok != "" {
			return tok
		}
	}
	if cookieVal, err := c.Cookie(AdminSessionCookieName); err == nil {
		if tok := strings.TrimSpace(cookieVal); tok != "" {
			return tok
		}
	}
	return ""
}

// RequireAuth memastikan permintaan membawa JWT HS256 yang sah, belum kedaluwarsa, dan belum dicabut.
func RequireAuth() gin.HandlerFunc {
	return func(c *gin.Context) {
		token := ExtractBearerOrCookieToken(c)
		if token == "" {
			common.Error(c, http.StatusUnauthorized, "Autentikasi diperlukan: sertakan Authorization Bearer token yang sah.", gin.H{
				"code": "UNAUTHORIZED_MISSING_TOKEN",
			})
			c.Abort()
			return
		}

		role, userID, jti, expUnix, ok := ResolveTokenClaims(token)
		if !ok || userID == "" {
			common.Error(c, http.StatusUnauthorized, "Token tidak valid, kedaluwarsa, atau sesi telah berakhir.", gin.H{
				"code": "UNAUTHORIZED_INVALID_TOKEN",
			})
			c.Abort()
			return
		}

		c.Set("user_role", role)
		c.Set("user_id", userID)
		c.Set("token_jti", jti)
		c.Set("token_exp", expUnix)
		c.Next()
	}
}

// RequireRoles memvalidasi JWT HS256 (Bearer atau HttpOnly Cookie) dan memeriksa peran (RBAC).
func RequireRoles(allowedRoles ...string) gin.HandlerFunc {
	return func(c *gin.Context) {
		token := ExtractBearerOrCookieToken(c)
		if token == "" {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan untuk operasi Admin CMS.", gin.H{
				"code": "UNAUTHORIZED_MISSING_TOKEN",
			})
			c.Abort()
			return
		}

		role, userID, jti, expUnix, exists := ResolveTokenClaims(token)
		if !exists {
			common.Error(c, http.StatusUnauthorized, "Token JWT tidak valid, telah kedaluwarsa, atau sesi sudah logout.", gin.H{
				"code": "UNAUTHORIZED_INVALID_TOKEN",
			})
			c.Abort()
			return
		}

		allowed := false
		for _, allowedRole := range allowedRoles {
			if role == normalizeRole(allowedRole) {
				allowed = true
				break
			}
		}

		if !allowed {
			common.Error(c, http.StatusForbidden, "Akses ditolak: Role Anda tidak memiliki izin untuk operasi ini.", gin.H{
				"code":           "FORBIDDEN_INSUFFICIENT_ROLE",
				"current_role":   role,
				"required_roles": allowedRoles,
			})
			c.Abort()
			return
		}

		c.Set("user_role", role)
		if userID != "" {
			c.Set("user_id", userID)
		}
		if jti != "" {
			c.Set("token_jti", jti)
		}
		if expUnix > 0 {
			c.Set("token_exp", expUnix)
		}
		c.Next()
	}
}
