package database

import (
	"context"
	"database/sql"
	"fmt"
	"log"
	"net/url"
	"strings"
	"sync"
	"time"

	_ "github.com/lib/pq"

	"github.com/LuthfiaHasan/WISGO/backend/internal/config"
)

var (
	// DB instance koneksi global ke PostgreSQL
	DB             *sql.DB
	isConnected    bool
	lastPingAt     time.Time
	lastPingOK     bool
	healthCheckTTL = 15 * time.Second
	failedCheckTTL = 2 * time.Second
	pingTimeout    = 4 * time.Second
	mu             sync.RWMutex
)

// NormalizePostgresDSN menambahkan binary_parameters=yes bila belum ada
// agar lib/pq aman melewati PgBouncer Transaction Pooler (Supabase port 6543)
// tanpa error "pq: unnamed prepared statement does not exist (26000)".
func NormalizePostgresDSN(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return raw
	}

	lower := strings.ToLower(trimmed)
	if strings.HasPrefix(lower, "postgres://") || strings.HasPrefix(lower, "postgresql://") {
		parsed, err := url.Parse(trimmed)
		if err != nil {
			if strings.Contains(lower, "binary_parameters=") {
				return trimmed
			}
			sep := "?"
			if strings.Contains(trimmed, "?") {
				sep = "&"
			}
			return trimmed + sep + "binary_parameters=yes"
		}
		q := parsed.Query()
		if !q.Has("binary_parameters") {
			q.Set("binary_parameters", "yes")
			parsed.RawQuery = q.Encode()
		}
		return parsed.String()
	}

	if strings.Contains(lower, "binary_parameters=") {
		return trimmed
	}
	return trimmed + " binary_parameters=yes"
}

// InitDB menginisialisasi koneksi PostgreSQL + PostGIS ke Supabase
func InitDB(cfg *config.Config) (*sql.DB, error) {
	mu.Lock()
	defer mu.Unlock()

	dsn := NormalizePostgresDSN(cfg.DatabaseURL)
	log.Printf("[Database] Menghubungkan ke PostgreSQL: %s ...", maskURL(dsn))

	db, err := sql.Open("postgres", dsn)
	if err != nil {
		isConnected = false
		lastPingOK = false
		log.Printf("[Database ERROR] Gagal membuka driver PostgreSQL: %v", err)
		return nil, err
	}

	db.SetConnMaxLifetime(3 * time.Minute)
	db.SetConnMaxIdleTime(30 * time.Second)
	db.SetMaxOpenConns(15)
	db.SetMaxIdleConns(5)

	if err := db.Ping(); err != nil {
		isConnected = false
		lastPingOK = false
		log.Printf("[Database ERROR] Koneksi database GAGAL / Offline: %v", err)
		return nil, fmt.Errorf("database offline: %w", err)
	}

	DB = db
	isConnected = true
	lastPingOK = true
	lastPingAt = time.Now()
	log.Println("[Database] KONEKSI SUKSES: Terhubung ke PostgreSQL (Supabase Cloud). Database terpusat AKTIF!")
	return DB, nil
}

// IsConnected memeriksa apakah status koneksi database saat ini aktif.
// Status sehat di-cache selama healthCheckTTL (15 detik), sedangkan status gagal
// hanya di-cache selama failedCheckTTL (2 detik) dan diberi 1x retry agar stale
// idle connection dari PgBouncer Supabase otomatis pulih tanpa melempar HTTP 503.
func IsConnected() bool {
	mu.RLock()
	if !isConnected || DB == nil {
		mu.RUnlock()
		return false
	}
	ttl := healthCheckTTL
	if !lastPingOK {
		ttl = failedCheckTTL
	}
	if !lastPingAt.IsZero() && time.Since(lastPingAt) < ttl {
		ok := lastPingOK
		mu.RUnlock()
		return ok
	}
	mu.RUnlock()

	mu.Lock()
	defer mu.Unlock()
	if !isConnected || DB == nil {
		return false
	}
	ttl = healthCheckTTL
	if !lastPingOK {
		ttl = failedCheckTTL
	}
	if !lastPingAt.IsZero() && time.Since(lastPingAt) < ttl {
		return lastPingOK
	}

	err := pingWithRetry(DB)
	if err != nil {
		log.Printf("[Database WARN] Ping database gagal setelah retry: %v", err)
	}
	lastPingAt = time.Now()
	lastPingOK = err == nil
	return lastPingOK
}

func pingWithRetry(db *sql.DB) error {
	ctx1, cancel1 := context.WithTimeout(context.Background(), pingTimeout)
	err := db.PingContext(ctx1)
	cancel1()
	if err == nil {
		return nil
	}

	ctx2, cancel2 := context.WithTimeout(context.Background(), pingTimeout)
	err2 := db.PingContext(ctx2)
	cancel2()
	return err2
}

// GetDB mengembalikan instance *sql.DB yang aktif
func GetDB() *sql.DB {
	mu.RLock()
	defer mu.RUnlock()
	return DB
}

func maskURL(url string) string {
	if len(url) < 15 {
		return "***"
	}
	return url[:12] + "..." + url[len(url)-10:]
}
