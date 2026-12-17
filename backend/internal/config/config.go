package config

import (
	"bufio"
	"crypto/rand"
	"encoding/hex"
	"log"
	"math"
	"os"
	"strconv"
	"strings"
	"time"
)

type Config struct {
	Port                   string
	DatabaseURL            string
	JWTSecret              string
	LogEncryptionKey       string
	CORSAllowedOrigins     []string
	WeatherAPIKey          string
	Environment            string
	FCMCredentialsJSON     string
	FCMCredentialsFile     string
	DefaultNotifyRadiusKm  float64
	AccessTokenTTL         time.Duration
	RefreshTokenTTL        time.Duration
	AdminBootstrapEmail    string
	AdminBootstrapPassword string
	GoogleOAuthClientIDs   []string
}

// loadDotEnv memuat file .env jika ada di direktori kerja atau induk
func loadDotEnv(filepath string) {
	file, err := os.Open(filepath)
	if err != nil {
		return
	}
	defer file.Close()

	scanner := bufio.NewScanner(file)
	for scanner.Scan() {
		line := strings.TrimSpace(scanner.Text())
		if line == "" || strings.HasPrefix(line, "#") {
			continue
		}
		parts := strings.SplitN(line, "=", 2)
		if len(parts) == 2 {
			key := strings.TrimSpace(parts[0])
			val := strings.TrimSpace(parts[1])
			val = strings.Trim(val, `"'`)
			// Di lingkungan cloud (misal Render), hormati environment variables dari cloud dashboard
			if os.Getenv("RENDER") == "" || os.Getenv(key) == "" {
				os.Setenv(key, val)
			}
		}
	}
}

func generateEphemeralHexKey(bytesLen int) string {
	b := make([]byte, bytesLen)
	if _, err := rand.Read(b); err != nil {
		return "ephemeral-dev-only-key-do-not-use-in-production-0000"
	}
	return hex.EncodeToString(b)
}

func enforceRemoteSSLMode(dbURL string) string {
	trimmed := strings.TrimSpace(dbURL)
	if trimmed == "" {
		return trimmed
	}
	low := strings.ToLower(trimmed)
	isLocal := strings.Contains(low, "localhost") || strings.Contains(low, "127.0.0.1")
	if isLocal {
		return trimmed
	}
	if strings.Contains(low, "sslmode=disable") {
		return strings.ReplaceAll(trimmed, "sslmode=disable", "sslmode=require")
	}
	if !strings.Contains(low, "sslmode=") {
		sep := "?"
		if strings.Contains(trimmed, "?") {
			sep = "&"
		}
		return trimmed + sep + "sslmode=require"
	}
	return trimmed
}

func LoadConfig() *Config {
	// Coba baca .env dari root backend atau root proyek
	loadDotEnv(".env")
	loadDotEnv("backend/.env")
	loadDotEnv("../.env")

	env := strings.ToLower(strings.TrimSpace(os.Getenv("APP_ENV")))
	if env == "" {
		env = "development"
	}
	isProd := env == "production"

	port := strings.TrimSpace(os.Getenv("PORT"))
	if port == "" {
		port = "8080"
	}

	dbURL := strings.TrimSpace(os.Getenv("DATABASE_URL"))
	if dbURL == "" {
		if isProd {
			log.Fatal("[Config FATAL] DATABASE_URL wajib diset di environment production.")
		}
		dbURL = "postgres://postgres:postgres@localhost:5432/wisgo_db?sslmode=disable"
	} else {
		dbURL = enforceRemoteSSLMode(dbURL)
	}

	jwtSecret := strings.TrimSpace(os.Getenv("JWT_SECRET"))
	if jwtSecret == "" || (isProd && len(jwtSecret) < 32) {
		if isProd {
			log.Fatal("[Config FATAL] JWT_SECRET wajib diset minimal 32 karakter di environment production.")
		}
		jwtSecret = generateEphemeralHexKey(32)
		_ = os.Setenv("JWT_SECRET", jwtSecret)
	}

	logEncKey := strings.TrimSpace(os.Getenv("LOG_ENCRYPTION_KEY"))
	if logEncKey == "" || (isProd && len(logEncKey) < 32) {
		if isProd {
			log.Fatal("[Config FATAL] LOG_ENCRYPTION_KEY wajib diset minimal 32 karakter di environment production.")
		}
		logEncKey = generateEphemeralHexKey(32)
		_ = os.Setenv("LOG_ENCRYPTION_KEY", logEncKey)
	}

	var allowedOrigins []string
	if rawOrigins := strings.TrimSpace(os.Getenv("CORS_ALLOWED_ORIGINS")); rawOrigins != "" {
		for _, item := range strings.Split(rawOrigins, ",") {
			if o := strings.TrimSpace(item); o != "" {
				allowedOrigins = append(allowedOrigins, o)
			}
		}
	}

	accessTTL := 30 * time.Minute
	if mins, err := strconv.Atoi(strings.TrimSpace(os.Getenv("ACCESS_TOKEN_TTL_MINUTES"))); err == nil && mins >= 5 && mins <= 1440 {
		accessTTL = time.Duration(mins) * time.Minute
	}
	refreshTTL := 7 * 24 * time.Hour
	if days, err := strconv.Atoi(strings.TrimSpace(os.Getenv("REFRESH_TOKEN_TTL_DAYS"))); err == nil && days >= 1 && days <= 90 {
		refreshTTL = time.Duration(days) * 24 * time.Hour
	}

	fcmCredsJSON := strings.TrimSpace(os.Getenv("FCM_CREDENTIALS_JSON"))
	fcmCredsFile := strings.TrimSpace(os.Getenv("FCM_CREDENTIALS_FILE"))

	defaultNotifyRadiusKm := 100.0
	if rawRadius := strings.TrimSpace(os.Getenv("DEFAULT_NOTIFY_RADIUS_KM")); rawRadius != "" {
		if parsed, err := strconv.ParseFloat(rawRadius, 64); err == nil && !math.IsNaN(parsed) && !math.IsInf(parsed, 0) {
			if parsed < 10.0 {
				parsed = 10.0
			} else if parsed > 500.0 {
				parsed = 500.0
			}
			defaultNotifyRadiusKm = parsed
		}
	}

	var googleClientIDs []string
	if rawGoogleIDs := strings.TrimSpace(os.Getenv("GOOGLE_OAUTH_CLIENT_IDS")); rawGoogleIDs != "" {
		for _, item := range strings.Split(rawGoogleIDs, ",") {
			if cid := strings.TrimSpace(item); cid != "" {
				googleClientIDs = append(googleClientIDs, cid)
			}
		}
	}

	return &Config{
		Port:                   port,
		DatabaseURL:            dbURL,
		JWTSecret:              jwtSecret,
		LogEncryptionKey:       logEncKey,
		CORSAllowedOrigins:     allowedOrigins,
		WeatherAPIKey:          strings.TrimSpace(os.Getenv("WEATHER_API_KEY")),
		Environment:            env,
		FCMCredentialsJSON:     fcmCredsJSON,
		FCMCredentialsFile:     fcmCredsFile,
		DefaultNotifyRadiusKm:  defaultNotifyRadiusKm,
		AccessTokenTTL:         accessTTL,
		RefreshTokenTTL:        refreshTTL,
		AdminBootstrapEmail:    strings.TrimSpace(os.Getenv("ADMIN_BOOTSTRAP_EMAIL")),
		AdminBootstrapPassword: strings.TrimSpace(os.Getenv("ADMIN_BOOTSTRAP_PASSWORD")),
		GoogleOAuthClientIDs:   googleClientIDs,
	}
}

