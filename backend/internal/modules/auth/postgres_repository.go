package auth

import (
	"database/sql"
	"errors"
	"fmt"
	"log"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db       *sql.DB
	mu       sync.RWMutex
	otpStore map[string]OTPEntry // OTP disimpan in-memory aman bertenggat waktu (TTL 300s)
}

// NewPostgresRepository membuat instance repository berbasis PostgreSQL (Supabase)
func NewPostgresRepository(db *sql.DB) Repository {
	repo := &postgresRepository{
		db:       db,
		otpStore: make(map[string]OTPEntry),
	}
	repo.ensureUserProfileColumns()
	go repo.startCleanupTicker(5 * time.Minute)
	return repo
}

func (r *postgresRepository) ensureUserProfileColumns() {
	if r.db == nil {
		return
	}
	stmts := []string{
		`ALTER TABLE IF EXISTS users
			ADD COLUMN IF NOT EXISTS origin VARCHAR(255) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS origin_province_id VARCHAR(16) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS origin_province_name VARCHAR(120) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS origin_city_id VARCHAR(16) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS origin_city_name VARCHAR(150) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS email VARCHAR(255) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS emergency_contact_name VARCHAR(150) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS emergency_contact_phone VARCHAR(50) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS avatar_url TEXT NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS is_profile_complete BOOLEAN NOT NULL DEFAULT FALSE;`,
		`UPDATE users
		 SET is_profile_complete = TRUE
		 WHERE is_profile_complete = FALSE
		   AND TRIM(COALESCE(full_name, '')) <> ''
		   AND LOWER(TRIM(full_name)) NOT IN (
		       'wisatawan',
		       'wisatawan wisgo',
		       'wisatawan ranah minang',
		       'vendor event ranah minang'
		   );`,
	}
	for _, stmt := range stmts {
		if _, err := r.db.Exec(stmt); err != nil {
			log.Printf("[Auth WARN] Gagal memastikan kolom profil tabel users: %v", err)
		}
	}
}

func (r *postgresRepository) SaveOTP(phone string, code string, ttl time.Duration) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.otpStore[phone] = OTPEntry{
		Code:      code,
		ExpiresAt: time.Now().Add(ttl),
	}
	return nil
}

func (r *postgresRepository) GetOTP(phone string) (string, bool) {
	r.mu.Lock()
	defer r.mu.Unlock()
	entry, exists := r.otpStore[phone]
	if !exists {
		return "", false
	}
	if time.Now().After(entry.ExpiresAt) {
		delete(r.otpStore, phone)
		return "", false
	}
	return entry.Code, true
}

func (r *postgresRepository) DeleteOTP(phone string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.otpStore, phone)
	return nil
}

func (r *postgresRepository) startCleanupTicker(interval time.Duration) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()
	for range ticker.C {
		r.mu.Lock()
		now := time.Now()
		for phone, entry := range r.otpStore {
			if now.After(entry.ExpiresAt) {
				delete(r.otpStore, phone)
			}
		}
		r.mu.Unlock()
	}
}

const userSelectColumns = `
	id, phone_number, full_name, role,
	COALESCE(origin, ''),
	COALESCE(origin_province_id, ''), COALESCE(origin_province_name, ''),
	COALESCE(origin_city_id, ''), COALESCE(origin_city_name, ''),
	COALESCE(email, ''),
	COALESCE(emergency_contact_name, ''), COALESCE(emergency_contact_phone, ''),
	COALESCE(avatar_url, ''), COALESCE(is_profile_complete, FALSE),
	created_at
`

func scanUserRow(row *sql.Row) (*models.User, error) {
	var u models.User
	err := row.Scan(
		&u.ID, &u.PhoneNumber, &u.FullName, &u.Role,
		&u.Origin,
		&u.OriginProvinceID, &u.OriginProvinceName,
		&u.OriginCityID, &u.OriginCityName,
		&u.Email,
		&u.EmergencyContactName, &u.EmergencyContactPhone,
		&u.AvatarURL, &u.IsProfileComplete,
		&u.CreatedAt,
	)
	if err != nil {
		return nil, err
	}
	return &u, nil
}

func (r *postgresRepository) FindUserByPhone(phone string) (*models.User, bool) {
	u, err := scanUserRow(r.db.QueryRow(`SELECT `+userSelectColumns+` FROM users WHERE phone_number = $1;`, phone))
	if err != nil {
		return nil, false
	}
	return u, true
}

func (r *postgresRepository) FindUserByID(id string) (*models.User, bool) {
	u, err := scanUserRow(r.db.QueryRow(`SELECT `+userSelectColumns+` FROM users WHERE id = $1;`, id))
	if err != nil {
		return nil, false
	}
	return u, true
}

func (r *postgresRepository) CreateUser(user models.User) error {
	query := `
		INSERT INTO users (
			id, phone_number, full_name, role,
			origin, origin_province_id, origin_province_name, origin_city_id, origin_city_name,
			email, emergency_contact_name, emergency_contact_phone,
			avatar_url, is_profile_complete, created_at
		)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15)
		ON CONFLICT (id) DO UPDATE SET
			full_name = EXCLUDED.full_name,
			role = EXCLUDED.role,
			is_profile_complete = users.is_profile_complete OR EXCLUDED.is_profile_complete;
	`
	now := time.Now()
	if user.CreatedAt.IsZero() {
		user.CreatedAt = now
	}
	_, err := r.db.Exec(
		query,
		user.ID, user.PhoneNumber, user.FullName, user.Role,
		user.Origin, user.OriginProvinceID, user.OriginProvinceName, user.OriginCityID, user.OriginCityName,
		user.Email, user.EmergencyContactName, user.EmergencyContactPhone,
		user.AvatarURL, user.IsProfileComplete, user.CreatedAt,
	)
	return err
}

func trimmedPtr(p *string) sql.NullString {
	if p == nil {
		return sql.NullString{}
	}
	return sql.NullString{String: strings.TrimSpace(*p), Valid: true}
}

func (r *postgresRepository) UpdateUserProfile(userID string, req UpdateProfileRequest) (*models.User, error) {
	var completeArg sql.NullBool
	if req.IsProfileComplete != nil {
		completeArg = sql.NullBool{Bool: *req.IsProfileComplete, Valid: true}
	}

	u, err := scanUserRow(r.db.QueryRow(`
		UPDATE users
		SET full_name = COALESCE(NULLIF($2, ''), full_name),
		    origin = COALESCE($3, origin),
		    origin_province_id = COALESCE($4, origin_province_id),
		    origin_province_name = COALESCE($5, origin_province_name),
		    origin_city_id = COALESCE($6, origin_city_id),
		    origin_city_name = COALESCE($7, origin_city_name),
		    email = COALESCE($8, email),
		    emergency_contact_name = COALESCE($9, emergency_contact_name),
		    emergency_contact_phone = COALESCE($10, emergency_contact_phone),
		    avatar_url = COALESCE($11, avatar_url),
		    is_profile_complete = CASE
		        WHEN $12::boolean IS NOT NULL THEN $12::boolean
		        ELSE (is_profile_complete OR NULLIF($2, '') IS NOT NULL)
		    END
		WHERE id = $1
		RETURNING `+userSelectColumns+`;
	`,
		userID,
		strings.TrimSpace(req.FullName),
		trimmedPtr(req.Origin),
		trimmedPtr(req.OriginProvinceID),
		trimmedPtr(req.OriginProvinceName),
		trimmedPtr(req.OriginCityID),
		trimmedPtr(req.OriginCityName),
		trimmedPtr(req.Email),
		trimmedPtr(req.EmergencyContactName),
		trimmedPtr(req.EmergencyContactPhone),
		trimmedPtr(req.AvatarURL),
		completeArg,
	))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrUserNotFound
		}
		return nil, err
	}
	return u, nil
}

func (r *postgresRepository) GetSavedPlaces(userID string) ([]models.SavedPlace, error) {
	query := `
		SELECT id, user_id, destination_id, created_at
		FROM saved_places
		WHERE user_id = $1
		ORDER BY created_at DESC;
	`
	rows, err := r.db.Query(query, userID)
	if err != nil {
		return []models.SavedPlace{}, err
	}
	defer rows.Close()

	results := make([]models.SavedPlace, 0)
	for rows.Next() {
		var sp models.SavedPlace
		if err := rows.Scan(&sp.ID, &sp.UserID, &sp.DestinationID, &sp.CreatedAt); err == nil {
			results = append(results, sp)
		}
	}
	return results, nil
}

func (r *postgresRepository) ToggleSavedPlace(userID, destinationID string) (bool, int, error) {
	// 1. Cek apakah sudah pernah disimpan
	var existingID string
	err := r.db.QueryRow(`
		SELECT id FROM saved_places
		WHERE user_id = $1 AND destination_id = $2;
	`, userID, destinationID).Scan(&existingID)

	if err == nil && existingID != "" {
		// Hapus bookmark
		_, delErr := r.db.Exec(`DELETE FROM saved_places WHERE id = $1;`, existingID)
		if delErr != nil {
			return false, 0, delErr
		}
		var total int
		_ = r.db.QueryRow(`SELECT COUNT(*) FROM saved_places WHERE user_id = $1;`, userID).Scan(&total)
		return false, total, nil
	}

	// 2. Tambah bookmark baru
	newID := fmt.Sprintf("sp-%d", time.Now().UnixNano()%1000000)
	_, insErr := r.db.Exec(`
		INSERT INTO saved_places (id, user_id, destination_id, created_at)
		VALUES ($1, $2, $3, $4);
	`, newID, userID, destinationID, time.Now())
	if insErr != nil {
		return false, 0, insErr
	}

	var total int
	_ = r.db.QueryRow(`SELECT COUNT(*) FROM saved_places WHERE user_id = $1;`, userID).Scan(&total)
	return true, total, nil
}
