package config

import (
	"bufio"
	"math"
	"os"
	"strconv"
	"strings"
)

type Config struct {
	Port                  string
	DatabaseURL           string
	JWTSecret             string
	Environment           string
	FCMCredentialsJSON    string
	FCMCredentialsFile    string
	DefaultNotifyRadiusKm float64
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

func LoadConfig() *Config {
	// Coba baca .env dari root backend atau root proyek
	loadDotEnv(".env")
	loadDotEnv("backend/.env")
	loadDotEnv("../.env")

	port := os.Getenv("PORT")
	if port == "" {
		port = "8080"
	}

	dbURL := os.Getenv("DATABASE_URL")
	if dbURL == "" {
		dbURL = "postgres://postgres:postgres@localhost:5432/wisgo_db?sslmode=disable"
	}

	jwtSecret := os.Getenv("JWT_SECRET")
	if jwtSecret == "" {
		jwtSecret = "wisgo-rancak-in-secret-key-2026"
	}

	env := os.Getenv("APP_ENV")
	if env == "" {
		env = "development"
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

	return &Config{
		Port:                  port,
		DatabaseURL:           dbURL,
		JWTSecret:             jwtSecret,
		Environment:           env,
		FCMCredentialsJSON:    fcmCredsJSON,
		FCMCredentialsFile:    fcmCredsFile,
		DefaultNotifyRadiusKm: defaultNotifyRadiusKm,
	}
}

