package auth

import (
	"database/sql"
	"errors"
	"fmt"
	"log"
	"os"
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
	// Runtime DDL hanya diizinkan bila eksplisit diminta agar role aplikasi least-privilege tidak gagal
	if strings.EqualFold(strings.TrimSpace(os.Getenv("ALLOW_RUNTIME_DDL")), "true") {
		repo.ensureUserProfileColumns()
	}
	go func() {
		if finalized := repo.FinalizeExpiredAccountDeletions(); finalized > 0 {
			log.Printf("[Auth] Finalisasi otomatis %d akun yang melewati masa tenggang 7 hari", finalized)
		}
	}()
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
			ADD COLUMN IF NOT EXISTS google_sub VARCHAR(128) NOT NULL DEFAULT '',
			ADD COLUMN IF NOT EXISTS is_profile_complete BOOLEAN NOT NULL DEFAULT FALSE,
			ADD COLUMN IF NOT EXISTS deletion_scheduled_at TIMESTAMPTZ NULL,
			ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;`,
		`ALTER TABLE IF EXISTS users DROP CONSTRAINT IF EXISTS users_phone_number_key;`,
		`DROP INDEX IF EXISTS users_phone_number_key;`,
		`CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone_unique_nonempty
			ON users (phone_number)
			WHERE TRIM(COALESCE(phone_number, '')) <> '' AND deleted_at IS NULL;`,
		`CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub_unique
			ON users (google_sub)
			WHERE TRIM(COALESCE(google_sub, '')) <> '' AND deleted_at IS NULL;`,
		`CREATE INDEX IF NOT EXISTS idx_users_deletion_scheduled
			ON users (deletion_scheduled_at)
			WHERE deletion_scheduled_at IS NOT NULL AND deleted_at IS NULL;`,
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
		_ = r.FinalizeExpiredAccountDeletions()
	}
}

const userSelectColumns = `
	id, phone_number, full_name, role,
	COALESCE(origin, ''),
	COALESCE(origin_province_id, ''), COALESCE(origin_province_name, ''),
	COALESCE(origin_city_id, ''), COALESCE(origin_city_name, ''),
	COALESCE(email, ''),
	COALESCE(emergency_contact_name, ''), COALESCE(emergency_contact_phone, ''),
	COALESCE(avatar_url, ''), COALESCE(google_sub, ''), COALESCE(is_profile_complete, FALSE),
	deletion_scheduled_at, deleted_at,
	created_at
`

func scanUserRow(row *sql.Row) (*models.User, error) {
	var u models.User
	var deletionScheduledAt, deletedAt sql.NullTime
	err := row.Scan(
		&u.ID, &u.PhoneNumber, &u.FullName, &u.Role,
		&u.Origin,
		&u.OriginProvinceID, &u.OriginProvinceName,
		&u.OriginCityID, &u.OriginCityName,
		&u.Email,
		&u.EmergencyContactName, &u.EmergencyContactPhone,
		&u.AvatarURL, &u.GoogleSub, &u.IsProfileComplete,
		&deletionScheduledAt, &deletedAt,
		&u.CreatedAt,
	)
	if err != nil {
		return nil, err
	}
	if deletionScheduledAt.Valid {
		ts := deletionScheduledAt.Time.UTC()
		u.DeletionScheduledAt = &ts
	}
	if deletedAt.Valid {
		ts := deletedAt.Time.UTC()
		u.DeletedAt = &ts
	}
	return &u, nil
}

func (r *postgresRepository) FindUserByPhone(phone string) (*models.User, bool) {
	u, err := scanUserRow(r.db.QueryRow(`SELECT `+userSelectColumns+` FROM users WHERE phone_number = $1 AND deleted_at IS NULL;`, phone))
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

func (r *postgresRepository) FindUserByGoogleSub(sub string) (*models.User, bool) {
	trimmed := strings.TrimSpace(sub)
	if trimmed == "" {
		return nil, false
	}
	u, err := scanUserRow(r.db.QueryRow(`SELECT `+userSelectColumns+` FROM users WHERE google_sub = $1 AND deleted_at IS NULL LIMIT 1;`, trimmed))
	if err != nil {
		return nil, false
	}
	return u, true
}

func (r *postgresRepository) FindUserCredentialsByEmail(email string) (*UserAuthCredentials, bool) {
	trimmed := strings.ToLower(strings.TrimSpace(email))
	if trimmed == "" {
		return nil, false
	}
	var cred UserAuthCredentials
	var deletionScheduledAt, deletedAt, lockedUntil sql.NullTime
	err := r.db.QueryRow(`
		SELECT `+userSelectColumns+`,
			COALESCE(password_hash, ''),
			COALESCE(failed_login_attempts, 0),
			locked_until
		FROM users
		WHERE LOWER(TRIM(COALESCE(email, ''))) = $1
		  AND deleted_at IS NULL
		LIMIT 1;
	`, trimmed).Scan(
		&cred.User.ID, &cred.User.PhoneNumber, &cred.User.FullName, &cred.User.Role,
		&cred.User.Origin,
		&cred.User.OriginProvinceID, &cred.User.OriginProvinceName,
		&cred.User.OriginCityID, &cred.User.OriginCityName,
		&cred.User.Email,
		&cred.User.EmergencyContactName, &cred.User.EmergencyContactPhone,
		&cred.User.AvatarURL, &cred.User.GoogleSub, &cred.User.IsProfileComplete,
		&deletionScheduledAt, &deletedAt,
		&cred.User.CreatedAt,
		&cred.PasswordHash, &cred.FailedLoginAttempts, &lockedUntil,
	)
	if err != nil {
		if !errors.Is(err, sql.ErrNoRows) {
			log.Printf("[Auth WARN] FindUserCredentialsByEmail error: %v", err)
		}
		return nil, false
	}
	if deletionScheduledAt.Valid {
		t := deletionScheduledAt.Time.UTC()
		cred.User.DeletionScheduledAt = &t
	}
	if deletedAt.Valid {
		t := deletedAt.Time.UTC()
		cred.User.DeletedAt = &t
	}
	if lockedUntil.Valid {
		t := lockedUntil.Time
		cred.LockedUntil = &t
	}
	return &cred, true
}

func (r *postgresRepository) CreateUser(user models.User) error {
	query := `
		INSERT INTO users (
			id, phone_number, full_name, role,
			origin, origin_province_id, origin_province_name, origin_city_id, origin_city_name,
			email, emergency_contact_name, emergency_contact_phone,
			avatar_url, google_sub, is_profile_complete, created_at
		)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16)
		ON CONFLICT (id) DO UPDATE SET
			full_name = EXCLUDED.full_name,
			role = EXCLUDED.role,
			email = COALESCE(NULLIF(EXCLUDED.email, ''), users.email),
			avatar_url = COALESCE(NULLIF(EXCLUDED.avatar_url, ''), users.avatar_url),
			google_sub = COALESCE(NULLIF(EXCLUDED.google_sub, ''), users.google_sub),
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
		user.AvatarURL, user.GoogleSub, user.IsProfileComplete, user.CreatedAt,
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
		    phone_number = COALESCE($13, phone_number),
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
		trimmedPtr(req.PhoneNumber),
	))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrUserNotFound
		}
		return nil, err
	}
	return u, nil
}

func (r *postgresRepository) SetUserPasswordHash(userID, passwordHash string) error {
	res, err := r.db.Exec(`
		UPDATE users
		SET password_hash = $2,
		    failed_login_attempts = 0,
		    locked_until = NULL,
		    password_updated_at = NOW()
		WHERE id = $1;
	`, userID, passwordHash)
	if err != nil {
		return err
	}
	if rows, _ := res.RowsAffected(); rows == 0 {
		return ErrUserNotFound
	}
	return nil
}

func (r *postgresRepository) RecordFailedLogin(userID string, maxAttempts int, lockDuration time.Duration) (int, *time.Time, error) {
	var attempts int
	var lockedUntil sql.NullTime
	lockTarget := time.Now().Add(lockDuration)
	err := r.db.QueryRow(`
		UPDATE users
		SET failed_login_attempts = COALESCE(failed_login_attempts, 0) + 1,
		    locked_until = CASE
		        WHEN COALESCE(failed_login_attempts, 0) + 1 >= $2 THEN $3
		        ELSE locked_until
		    END
		WHERE id = $1
		RETURNING failed_login_attempts, locked_until;
	`, userID, maxAttempts, lockTarget).Scan(&attempts, &lockedUntil)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return 0, nil, ErrUserNotFound
		}
		return 0, nil, err
	}
	var locked *time.Time
	if lockedUntil.Valid {
		t := lockedUntil.Time
		locked = &t
	}
	return attempts, locked, nil
}

func (r *postgresRepository) ResetFailedLogins(userID string) error {
	_, err := r.db.Exec(`
		UPDATE users
		SET failed_login_attempts = 0,
		    locked_until = NULL
		WHERE id = $1;
	`, userID)
	return err
}

func (r *postgresRepository) CreateSession(sess UserSessionRecord) error {
	if sess.CreatedAt.IsZero() {
		sess.CreatedAt = time.Now()
	}
	_, err := r.db.Exec(`
		INSERT INTO user_sessions (id, user_id, token_jti, refresh_token_hash, user_agent, ip_address, expires_at, created_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8);
	`, sess.ID, sess.UserID, sess.TokenJTI, sess.RefreshTokenHash, sess.UserAgent, sess.IPAddress, sess.ExpiresAt, sess.CreatedAt)
	return err
}

func (r *postgresRepository) FindSessionByRefreshHash(refreshHash string) (*UserSessionRecord, bool) {
	var s UserSessionRecord
	var revokedAt sql.NullTime
	err := r.db.QueryRow(`
		SELECT id, user_id, token_jti, refresh_token_hash, user_agent, ip_address, expires_at, revoked_at, created_at
		FROM user_sessions
		WHERE refresh_token_hash = $1
		LIMIT 1;
	`, refreshHash).Scan(
		&s.ID, &s.UserID, &s.TokenJTI, &s.RefreshTokenHash,
		&s.UserAgent, &s.IPAddress, &s.ExpiresAt, &revokedAt, &s.CreatedAt,
	)
	if err != nil {
		return nil, false
	}
	if revokedAt.Valid {
		t := revokedAt.Time
		s.RevokedAt = &t
	}
	return &s, true
}

func (r *postgresRepository) RevokeSessionByJTI(jti string) error {
	_, err := r.db.Exec(`
		UPDATE user_sessions
		SET revoked_at = COALESCE(revoked_at, NOW())
		WHERE token_jti = $1;
	`, jti)
	return err
}

func (r *postgresRepository) RevokeSessionByRefreshHash(refreshHash string) error {
	_, err := r.db.Exec(`
		UPDATE user_sessions
		SET revoked_at = COALESCE(revoked_at, NOW())
		WHERE refresh_token_hash = $1;
	`, refreshHash)
	return err
}

func (r *postgresRepository) RevokeAllUserSessions(userID string) ([]string, error) {
	rows, err := r.db.Query(`
		UPDATE user_sessions
		SET revoked_at = NOW()
		WHERE user_id = $1 AND revoked_at IS NULL
		RETURNING token_jti;
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	jtis := make([]string, 0)
	for rows.Next() {
		var jti string
		if err := rows.Scan(&jti); err == nil && jti != "" {
			jtis = append(jtis, jti)
		}
	}
	return jtis, nil
}

func (r *postgresRepository) IsSessionJTIRevoked(jti string) bool {
	var revoked bool
	err := r.db.QueryRow(`
		SELECT revoked_at IS NOT NULL
		FROM user_sessions
		WHERE token_jti = $1
		LIMIT 1;
	`, jti).Scan(&revoked)
	if err != nil {
		return false
	}
	return revoked
}

func (r *postgresRepository) CreatePasswordResetToken(rec PasswordResetTokenRecord) error {
	if rec.CreatedAt.IsZero() {
		rec.CreatedAt = time.Now()
	}
	_, err := r.db.Exec(`
		INSERT INTO password_reset_tokens (id, user_id, token_hash, expires_at, requested_ip, created_at)
		VALUES ($1, $2, $3, $4, $5, $6);
	`, rec.ID, rec.UserID, rec.TokenHash, rec.ExpiresAt, rec.RequestedIP, rec.CreatedAt)
	return err
}

func (r *postgresRepository) ConsumePasswordResetToken(tokenHash string) (*PasswordResetTokenRecord, error) {
	var rec PasswordResetTokenRecord
	var usedAt sql.NullTime
	err := r.db.QueryRow(`
		UPDATE password_reset_tokens
		SET used_at = NOW()
		WHERE token_hash = $1
		  AND used_at IS NULL
		  AND expires_at > NOW()
		RETURNING id, user_id, token_hash, expires_at, used_at, requested_ip, created_at;
	`, tokenHash).Scan(
		&rec.ID, &rec.UserID, &rec.TokenHash, &rec.ExpiresAt,
		&usedAt, &rec.RequestedIP, &rec.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrResetTokenInvalid
		}
		return nil, err
	}
	if usedAt.Valid {
		t := usedAt.Time
		rec.UsedAt = &t
	}
	return &rec, nil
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
	var existingID string
	err := r.db.QueryRow(`
		SELECT id FROM saved_places
		WHERE user_id = $1 AND destination_id = $2;
	`, userID, destinationID).Scan(&existingID)

	if err == nil && existingID != "" {
		_, delErr := r.db.Exec(`DELETE FROM saved_places WHERE id = $1;`, existingID)
		if delErr != nil {
			return false, 0, delErr
		}
		var total int
		_ = r.db.QueryRow(`SELECT COUNT(*) FROM saved_places WHERE user_id = $1;`, userID).Scan(&total)
		return false, total, nil
	}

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

func (r *postgresRepository) ScheduleAccountDeletion(userID string, scheduledAt time.Time) (*models.User, error) {
	res, err := r.db.Exec(`
		UPDATE users
		SET deletion_scheduled_at = $1
		WHERE id = $2 AND deleted_at IS NULL;
	`, scheduledAt.UTC(), userID)
	if err != nil {
		return nil, err
	}
	if affected, _ := res.RowsAffected(); affected == 0 {
		return nil, ErrUserNotFound
	}
	u, ok := r.FindUserByID(userID)
	if !ok {
		return nil, ErrUserNotFound
	}
	return u, nil
}

func (r *postgresRepository) CancelAccountDeletion(userID string) (*models.User, error) {
	res, err := r.db.Exec(`
		UPDATE users
		SET deletion_scheduled_at = NULL
		WHERE id = $1 AND deleted_at IS NULL;
	`, userID)
	if err != nil {
		return nil, err
	}
	if affected, _ := res.RowsAffected(); affected == 0 {
		return nil, ErrUserNotFound
	}
	u, ok := r.FindUserByID(userID)
	if !ok {
		return nil, ErrUserNotFound
	}
	return u, nil
}

func (r *postgresRepository) HasActiveEscrowObligations(userID string) (bool, error) {
	var count int
	err := r.db.QueryRow(`
		SELECT COUNT(*)
		FROM open_trip_payments p
		WHERE p.status = 'ESCROW_LOCKED'
		  AND (
			p.user_id = $1
			OR EXISTS (
				SELECT 1 FROM open_trips t
				WHERE t.id = p.trip_id AND t.user_id = $1
			)
		  );
	`, userID).Scan(&count)
	if err != nil {
		// Graceful fallback jika tabel open_trip_payments belum ada di environment pengujian minimal
		if strings.Contains(strings.ToLower(err.Error()), "does not exist") {
			return false, nil
		}
		return false, err
	}
	return count > 0, nil
}

func (r *postgresRepository) FinalizeAccountDeletion(userID string) error {
	tx, err := r.db.Begin()
	if err != nil {
		return err
	}
	defer func() { _ = tx.Rollback() }()

	anonymizedPhone := "deleted_" + userID
	res, err := tx.Exec(`
		UPDATE users
		SET phone_number = $1,
			full_name = 'Pengguna Dihapus',
			email = '',
			origin = '',
			origin_province_id = '',
			origin_province_name = '',
			origin_city_id = '',
			origin_city_name = '',
			emergency_contact_name = '',
			emergency_contact_phone = '',
			avatar_url = '',
			google_sub = '',
			password_hash = '',
			is_profile_complete = FALSE,
			deletion_scheduled_at = NULL,
			deleted_at = NOW()
		WHERE id = $2 AND deleted_at IS NULL;
	`, anonymizedPhone, userID)
	if err != nil {
		return err
	}
	if affected, _ := res.RowsAffected(); affected == 0 {
		return nil
	}

	// Bersihkan data personal murni tanpa menyentuh ledger Escrow atau konten publik (new_tour)
	for _, stmt := range []string{
		`DELETE FROM saved_places WHERE user_id = $1;`,
		`DELETE FROM device_tokens WHERE user_id = $1;`,
		`DELETE FROM notifikasi WHERE user_id = $1;`,
		`UPDATE user_sessions SET revoked_at = NOW() WHERE user_id = $1 AND revoked_at IS NULL;`,
	} {
		if _, execErr := tx.Exec(stmt, userID); execErr != nil {
			// Abaikan bila tabel opsional belum tersedia di skema DB tertentu
			if !strings.Contains(strings.ToLower(execErr.Error()), "does not exist") {
				return execErr
			}
		}
	}

	return tx.Commit()
}

func (r *postgresRepository) FinalizeExpiredAccountDeletions() int {
	if r.db == nil {
		return 0
	}
	rows, err := r.db.Query(`
		SELECT id
		FROM users
		WHERE deletion_scheduled_at IS NOT NULL
		  AND deletion_scheduled_at <= NOW()
		  AND deleted_at IS NULL
		LIMIT 100;
	`)
	if err != nil {
		return 0
	}
	var ids []string
	for rows.Next() {
		var id string
		if scanErr := rows.Scan(&id); scanErr == nil && id != "" {
			ids = append(ids, id)
		}
	}
	rows.Close()

	count := 0
	for _, id := range ids {
		if err := r.FinalizeAccountDeletion(id); err == nil {
			count++
		}
	}
	return count
}
