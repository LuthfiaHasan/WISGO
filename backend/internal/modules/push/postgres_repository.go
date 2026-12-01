package push

import (
	"database/sql"
	"errors"
	"fmt"
	"log"
	"math"
	"strconv"
	"strings"
	"sync/atomic"
	"time"

	"github.com/lib/pq"
)

type postgresRepository struct {
	db  *sql.DB
	seq atomic.Uint64
}

// NewPostgresRepository membuat repositori push berbasis PostgreSQL + PostGIS
func NewPostgresRepository(db *sql.DB) Repository {
	repo := &postgresRepository{db: db}
	repo.ensureTables()
	return repo
}

func (r *postgresRepository) ensureTables() {
	if r.db == nil {
		return
	}

	stmts := []string{
		`CREATE EXTENSION IF NOT EXISTS postgis;`,
		`CREATE TABLE IF NOT EXISTS device_tokens (
			id VARCHAR(64) PRIMARY KEY,
			device_id VARCHAR(128) NOT NULL UNIQUE,
			user_id VARCHAR(64) NULL REFERENCES users(id) ON DELETE SET NULL,
			fcm_token TEXT NOT NULL,
			platform VARCHAR(20) NOT NULL DEFAULT 'android',
			last_lat DOUBLE PRECISION NULL,
			last_lng DOUBLE PRECISION NULL,
			geog GEOGRAPHY(Point, 4326) NULL,
			notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
			last_seen_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
			updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
		);`,
		`CREATE INDEX IF NOT EXISTS idx_device_tokens_geog ON device_tokens USING GIST (geog);`,
		`CREATE INDEX IF NOT EXISTS idx_device_tokens_active_platform ON device_tokens (platform, notifications_enabled) WHERE notifications_enabled = TRUE;`,
		`ALTER TABLE IF EXISTS destinations ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;`,
		`ALTER TABLE IF EXISTS destinations ADD COLUMN IF NOT EXISTS notification_sent_at TIMESTAMPTZ;`,
		`UPDATE destinations SET verified_at = LEAST(COALESCE(updated_at, created_at, NOW()), NOW() - INTERVAL '30 days'), notification_sent_at = COALESCE(notification_sent_at, NOW() - INTERVAL '30 days') WHERE verification_status = 'verified' AND verified_at IS NULL;`,
		`ALTER TABLE IF EXISTS notifikasi ALTER COLUMN user_id DROP NOT NULL;`,
		`ALTER TABLE IF EXISTS notifikasi ADD COLUMN IF NOT EXISTS target_scope VARCHAR(30) NOT NULL DEFAULT 'user';`,
		`ALTER TABLE IF EXISTS notifikasi ADD COLUMN IF NOT EXISTS target_lat DOUBLE PRECISION NULL;`,
		`ALTER TABLE IF EXISTS notifikasi ADD COLUMN IF NOT EXISTS target_lng DOUBLE PRECISION NULL;`,
		`ALTER TABLE IF EXISTS notifikasi ADD COLUMN IF NOT EXISTS radius_km DOUBLE PRECISION NULL;`,
		`CREATE TABLE IF NOT EXISTS app_settings (
			setting_key VARCHAR(100) PRIMARY KEY,
			setting_value TEXT NOT NULL,
			updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
		);`,
	}

	for _, stmt := range stmts {
		if _, err := r.db.Exec(stmt); err != nil {
			log.Printf("[Push WARN] Gagal memastikan DDL push: %v", err)
		}
	}
}

func (r *postgresRepository) UpsertDevice(d DeviceToken) (DeviceToken, error) {
	if r.db == nil {
		return DeviceToken{}, errors.New("koneksi database belum tersedia")
	}

	deviceID := strings.TrimSpace(d.DeviceID)
	fcmToken := strings.TrimSpace(d.FCMToken)
	if deviceID == "" || fcmToken == "" {
		return DeviceToken{}, errors.New("device_id dan fcm_token wajib diisi")
	}

	now := time.Now().UTC()
	id := strings.TrimSpace(d.ID)
	if id == "" {
		id = fmt.Sprintf("dev-%d-%d", now.UnixNano(), r.seq.Add(1))
	}

	var userArg interface{}
	userID := strings.TrimSpace(d.UserID)
	if userID != "" {
		var exists bool
		if err := r.db.QueryRow(`SELECT EXISTS(SELECT 1 FROM users WHERE id = $1);`, userID).Scan(&exists); err == nil && exists {
			userArg = userID
		}
	}

	var latArg, lngArg interface{}
	if d.LastLat != nil && d.LastLng != nil && hasValidCoordinates(*d.LastLat, *d.LastLng) {
		latArg = *d.LastLat
		lngArg = *d.LastLng
	}

	if _, err := r.db.Exec(
		`UPDATE device_tokens SET notifications_enabled = FALSE, updated_at = NOW() WHERE fcm_token = $1 AND device_id <> $2 AND notifications_enabled = TRUE;`,
		fcmToken,
		deviceID,
	); err != nil {
		log.Printf("[Push WARN] Gagal menonaktifkan token FCM duplikat lintas device_id: %v", err)
	}

	query := `
		INSERT INTO device_tokens (
			id, device_id, user_id, fcm_token, platform,
			last_lat, last_lng, geog, notifications_enabled,
			last_seen_at, updated_at
		) VALUES (
			$1, $2, $3, $4, $5,
			$6, $7,
			CASE WHEN $6::double precision IS NOT NULL AND $7::double precision IS NOT NULL
			     THEN ST_SetSRID(ST_MakePoint($7::double precision, $6::double precision), 4326)::geography
			     ELSE NULL
			END,
			$8, NOW(), NOW()
		)
		ON CONFLICT (device_id) DO UPDATE SET
			user_id = COALESCE(EXCLUDED.user_id, device_tokens.user_id),
			fcm_token = EXCLUDED.fcm_token,
			platform = EXCLUDED.platform,
			last_lat = COALESCE(EXCLUDED.last_lat, device_tokens.last_lat),
			last_lng = COALESCE(EXCLUDED.last_lng, device_tokens.last_lng),
			geog = COALESCE(EXCLUDED.geog, device_tokens.geog),
			notifications_enabled = EXCLUDED.notifications_enabled,
			last_seen_at = NOW(),
			updated_at = NOW()
		RETURNING
			id, device_id, COALESCE(user_id, ''), fcm_token, platform,
			last_lat, last_lng, notifications_enabled, last_seen_at, updated_at;
	`

	var saved DeviceToken
	var lastLat, lastLng sql.NullFloat64
	err := r.db.QueryRow(
		query,
		id,
		deviceID,
		userArg,
		fcmToken,
		normalizePlatform(d.Platform),
		latArg,
		lngArg,
		d.NotificationsEnabled,
	).Scan(
		&saved.ID,
		&saved.DeviceID,
		&saved.UserID,
		&saved.FCMToken,
		&saved.Platform,
		&lastLat,
		&lastLng,
		&saved.NotificationsEnabled,
		&saved.LastSeenAt,
		&saved.UpdatedAt,
	)
	if err != nil {
		return DeviceToken{}, err
	}

	if lastLat.Valid && lastLng.Valid && hasValidCoordinates(lastLat.Float64, lastLng.Float64) {
		latVal := lastLat.Float64
		lngVal := lastLng.Float64
		saved.LastLat = &latVal
		saved.LastLng = &lngVal
	}
	return saved, nil
}

func (r *postgresRepository) FindActiveAndroidWithinRadius(lat, lng, radiusKm float64) ([]DeviceTarget, error) {
	if r.db == nil {
		return nil, errors.New("koneksi database belum tersedia")
	}
	if radiusKm <= 0 || !isFiniteCoordinate(lat, lng) {
		return []DeviceTarget{}, nil
	}

	query := `
		SELECT
			device_id,
			COALESCE(user_id, ''),
			fcm_token,
			platform,
			ST_Distance(
				geog,
				ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography
			) / 1000.0 AS distance_km
		FROM device_tokens
		WHERE LOWER(platform) = 'android'
		  AND notifications_enabled = TRUE
		  AND TRIM(fcm_token) <> ''
		  AND geog IS NOT NULL
		  AND ST_DWithin(
			  geog,
			  ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography,
			  $3 * 1000.0
		  )
		ORDER BY distance_km ASC, device_id ASC;
	`

	rows, err := r.db.Query(query, lat, lng, radiusKm)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	targets := make([]DeviceTarget, 0)
	for rows.Next() {
		var t DeviceTarget
		if err := rows.Scan(&t.DeviceID, &t.UserID, &t.FCMToken, &t.Platform, &t.DistanceKm); err != nil {
			return nil, err
		}
		t.DistanceKm = math.Round(t.DistanceKm*100) / 100
		targets = append(targets, t)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return targets, nil
}

func (r *postgresRepository) DisableTokens(tokens []string) error {
	if r.db == nil {
		return errors.New("koneksi database belum tersedia")
	}

	clean := make([]string, 0, len(tokens))
	for _, tok := range tokens {
		tok = strings.TrimSpace(tok)
		if tok != "" {
			clean = append(clean, tok)
		}
	}
	if len(clean) == 0 {
		return nil
	}

	_, err := r.db.Exec(
		`UPDATE device_tokens SET notifications_enabled = FALSE, updated_at = NOW() WHERE fcm_token = ANY($1);`,
		pq.Array(clean),
	)
	return err
}

func (r *postgresRepository) SaveRadiusBroadcast(rec RadiusNotificationRecord) error {
	if r.db == nil {
		return errors.New("koneksi database belum tersedia")
	}

	now := time.Now().UTC()
	id := strings.TrimSpace(rec.ID)
	if id == "" {
		id = fmt.Sprintf("ntf-rad-%d-%d", now.UnixNano(), r.seq.Add(1))
	}
	notifType := strings.TrimSpace(rec.NotificationType)
	if notifType == "" {
		notifType = "NEW_DESTINATION"
	}
	targetScope := strings.TrimSpace(rec.TargetScope)
	if targetScope == "" {
		targetScope = "radius_broadcast"
	}
	createdAt := rec.CreatedAt
	if createdAt.IsZero() {
		createdAt = now
	}

	query := `
		INSERT INTO notifikasi (
			id, user_id, notification_type, title, message, reference_id,
			is_read, created_at, target_scope, target_lat, target_lng, radius_km
		) VALUES (
			$1, NULL, $2, $3, $4, NULLIF($5, ''),
			FALSE, $6, $7, $8, $9, $10
		);
	`
	_, err := r.db.Exec(
		query,
		id,
		notifType,
		rec.Title,
		rec.Message,
		strings.TrimSpace(rec.ReferenceID),
		createdAt,
		targetScope,
		rec.TargetLat,
		rec.TargetLng,
		rec.RadiusKm,
	)
	return err
}

const listRadiusBroadcastsGPSQuery = `
	SELECT
		id,
		notification_type,
		title,
		message,
		COALESCE(reference_id, ''),
		COALESCE(target_scope, 'radius_broadcast'),
		COALESCE(target_lat, 0),
		COALESCE(target_lng, 0),
		CASE WHEN $3::double precision > 0 THEN $3::double precision ELSE COALESCE(radius_km, 100.0) END,
		ST_Distance(
			ST_SetSRID(ST_MakePoint(target_lng, target_lat), 4326)::geography,
			ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography
		) / 1000.0 AS distance_km,
		created_at
	FROM notifikasi
	WHERE target_scope = 'radius_broadcast'
	  AND target_lat IS NOT NULL
	  AND target_lng IS NOT NULL
	  AND ST_DWithin(
		  ST_SetSRID(ST_MakePoint(target_lng, target_lat), 4326)::geography,
		  ST_SetSRID(ST_MakePoint($2, $1), 4326)::geography,
		  (CASE WHEN $3::double precision > 0 THEN $3::double precision ELSE COALESCE(radius_km, 100.0) END) * 1000.0
	  )
	ORDER BY created_at DESC
	LIMIT 20;
`

func (r *postgresRepository) ListRadiusBroadcasts(lat, lng float64, hasGPS bool, globalRadiusKm float64) ([]RadiusNotificationRecord, error) {
	if r.db == nil {
		return nil, errors.New("koneksi database belum tersedia")
	}

	var (
		rows *sql.Rows
		err  error
	)

	if hasGPS && hasValidCoordinates(lat, lng) {
		rows, err = r.db.Query(listRadiusBroadcastsGPSQuery, lat, lng, globalRadiusKm)
	} else {
		query := `
			SELECT
				id,
				notification_type,
				title,
				message,
				COALESCE(reference_id, ''),
				COALESCE(target_scope, 'radius_broadcast'),
				COALESCE(target_lat, 0),
				COALESCE(target_lng, 0),
				COALESCE(radius_km, 100.0),
				0.0 AS distance_km,
				created_at
			FROM notifikasi
			WHERE target_scope = 'radius_broadcast'
			ORDER BY created_at DESC
			LIMIT 20;
		`
		rows, err = r.db.Query(query)
	}
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	list := make([]RadiusNotificationRecord, 0)
	for rows.Next() {
		var rec RadiusNotificationRecord
		if err := rows.Scan(
			&rec.ID,
			&rec.NotificationType,
			&rec.Title,
			&rec.Message,
			&rec.ReferenceID,
			&rec.TargetScope,
			&rec.TargetLat,
			&rec.TargetLng,
			&rec.RadiusKm,
			&rec.DistanceKm,
			&rec.CreatedAt,
		); err != nil {
			return nil, err
		}
		rec.DistanceKm = math.Round(rec.DistanceKm*100) / 100
		list = append(list, rec)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return list, nil
}

func (r *postgresRepository) RecordUserNotification(userID, notifType, title, message, referenceID string) error {
	if r.db == nil {
		return errors.New("koneksi database belum tersedia")
	}

	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil
	}

	var exists bool
	if err := r.db.QueryRow(`SELECT EXISTS(SELECT 1 FROM users WHERE id = $1);`, uid).Scan(&exists); err != nil {
		return err
	}
	if !exists {
		return nil
	}

	now := time.Now().UTC()
	id := fmt.Sprintf("ntf-usr-%d-%d", now.UnixNano(), r.seq.Add(1))
	nt := strings.TrimSpace(notifType)
	if nt == "" {
		nt = "HIDDEN_GEM_STATUS"
	}

	_, err := r.db.Exec(`
		INSERT INTO notifikasi (
			id, user_id, notification_type, title, message, reference_id,
			is_read, target_scope, created_at
		) VALUES (
			$1, $2, $3, $4, $5, NULLIF($6, ''),
			FALSE, 'user', NOW()
		);
	`, id, uid, nt, strings.TrimSpace(title), strings.TrimSpace(message), strings.TrimSpace(referenceID))
	return err
}

func (r *postgresRepository) GetDiscoveryRadiusSetting() (float64, bool, error) {
	if r.db == nil {
		return 0, false, nil
	}
	var raw string
	err := r.db.QueryRow(`SELECT setting_value FROM app_settings WHERE setting_key = 'discovery_radius_km' LIMIT 1;`).Scan(&raw)
	if errors.Is(err, sql.ErrNoRows) {
		return 0, false, nil
	}
	if err != nil {
		return 0, false, err
	}
	parsed, parseErr := strconv.ParseFloat(strings.TrimSpace(raw), 64)
	if parseErr != nil || math.IsNaN(parsed) || math.IsInf(parsed, 0) || parsed <= 0 {
		return 0, false, nil
	}
	return parsed, true, nil
}

func (r *postgresRepository) SaveDiscoveryRadiusSetting(radiusKm float64) error {
	if r.db == nil {
		return errors.New("koneksi database belum tersedia")
	}
	_, err := r.db.Exec(`
		INSERT INTO app_settings (setting_key, setting_value, updated_at)
		VALUES ('discovery_radius_km', $1, NOW())
		ON CONFLICT (setting_key) DO UPDATE SET
			setting_value = EXCLUDED.setting_value,
			updated_at = NOW();
	`, strconv.FormatFloat(radiusKm, 'f', -1, 64))
	return err
}
