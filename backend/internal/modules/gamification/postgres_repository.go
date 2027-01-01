package gamification

import (
	"database/sql"
	"errors"
	"fmt"
	"log"
	"sort"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/lib/pq"
)

type postgresRepository struct {
	db *sql.DB
}

// NewPostgresRepository membuat instance repository berbasis PostgreSQL (Supabase)
func NewPostgresRepository(db *sql.DB) Repository {
	repo := &postgresRepository{
		db: db,
	}
	repo.ensureTables()
	return repo
}

const shareTemplatesEnsureDDL = `
	CREATE TABLE IF NOT EXISTS posting_share_templates (
		id VARCHAR(64) PRIMARY KEY,
		template_name VARCHAR(160) NOT NULL DEFAULT '',
		watermark_text VARCHAR(200) NOT NULL DEFAULT '',
		qr_download_url TEXT NOT NULL DEFAULT '',
		background_banner_url TEXT NOT NULL DEFAULT '',
		badge_placeholder_text VARCHAR(160) NOT NULL DEFAULT '',
		preview_mode VARCHAR(40) NOT NULL DEFAULT 'transparent_sticker',
		updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
	);
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS template_name VARCHAR(160) NOT NULL DEFAULT '';
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS watermark_text VARCHAR(200) NOT NULL DEFAULT '';
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS qr_download_url TEXT NOT NULL DEFAULT '';
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS background_banner_url TEXT NOT NULL DEFAULT '';
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS badge_placeholder_text VARCHAR(160) NOT NULL DEFAULT '';
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS preview_mode VARCHAR(40) NOT NULL DEFAULT 'transparent_sticker';
	ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
	INSERT INTO posting_share_templates (id, template_name, watermark_text, qr_download_url, background_banner_url, badge_placeholder_text, preview_mode)
	VALUES
		('tpl-transparent', 'Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)', 'Dijelajahi bersama WISGO', 'https://wisgo.sumbarprov.go.id/download', 'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1000&q=80', 'Stiker Tipografi 3-Blok Transparan + QR Unduh WISGO', 'transparent_sticker'),
		('tpl-fullcard', 'Jejak WISGO — Kartu Penuh (Full Card Feed Komunitas)', 'Dijelajahi bersama WISGO', 'https://wisgo.sumbarprov.go.id/download', 'https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=1000&q=80', 'Kartu Foto Destinasi + Lencana Paspor Digital Sumbar', 'full_card')
	ON CONFLICT (id) DO NOTHING;
`

func (r *postgresRepository) ensureTables() {
	if r.db == nil {
		return
	}

	ddlSteps := []struct {
		label string
		query string
	}{
		{
			label: "tabel passport_iconic_spots",
			query: `
				CREATE TABLE IF NOT EXISTS passport_iconic_spots (
					destination_id VARCHAR(64) PRIMARY KEY REFERENCES destinations(id) ON DELETE CASCADE,
					badge_name VARCHAR(120) NOT NULL,
					sort_order INT NOT NULL DEFAULT 0,
					xp_reward INT NOT NULL DEFAULT 50,
					is_active BOOLEAN NOT NULL DEFAULT TRUE,
					updated_by VARCHAR(64) NOT NULL DEFAULT 'admin',
					updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
				);
				ALTER TABLE passport_iconic_spots ADD COLUMN IF NOT EXISTS xp_reward INT NOT NULL DEFAULT 50;
				UPDATE passport_iconic_spots SET xp_reward = 50 WHERE xp_reward IS NULL OR xp_reward <= 0;
				DO $$
				BEGIN
					IF NOT EXISTS (
						SELECT 1 FROM pg_constraint
						WHERE conname = 'chk_passport_iconic_spots_xp_reward_positive'
						  AND conrelid = 'passport_iconic_spots'::regclass
					) THEN
						ALTER TABLE passport_iconic_spots
							ADD CONSTRAINT chk_passport_iconic_spots_xp_reward_positive CHECK (xp_reward > 0);
					END IF;
				END $$;
			`,
		},
		{
			label: "kolom kontrol check-in pada destinations",
			query: `
				ALTER TABLE IF EXISTS destinations ADD COLUMN IF NOT EXISTS checkin_enabled BOOLEAN NOT NULL DEFAULT FALSE;
				ALTER TABLE IF EXISTS destinations ADD COLUMN IF NOT EXISTS checkin_radius_m INT NOT NULL DEFAULT 200;
				ALTER TABLE IF EXISTS destinations ADD COLUMN IF NOT EXISTS checkin_points INT NOT NULL DEFAULT 50;
				ALTER TABLE IF EXISTS destinations ADD COLUMN IF NOT EXISTS closed_at TIMESTAMPTZ;
			`,
		},
		{
			label: "kolom snapshot xp_earned pada stemp_visit",
			query: `
				ALTER TABLE IF EXISTS stemp_visit ADD COLUMN IF NOT EXISTS xp_earned INT NOT NULL DEFAULT 50;
				DO $$
				BEGIN
					IF to_regclass('public.stemp_visit') IS NOT NULL THEN
						UPDATE stemp_visit SET xp_earned = 50 WHERE xp_earned IS NULL OR xp_earned <= 0;
						IF NOT EXISTS (
							SELECT 1 FROM pg_constraint
							WHERE conname = 'chk_stemp_visit_xp_earned_positive'
							  AND conrelid = 'stemp_visit'::regclass
						) THEN
							ALTER TABLE stemp_visit
								ADD CONSTRAINT chk_stemp_visit_xp_earned_positive CHECK (xp_earned > 0);
						END IF;
					END IF;
				END $$;
			`,
		},
		{
			label: "tabel governor_certificates",
			query: `
				CREATE TABLE IF NOT EXISTS governor_certificates (
					user_id VARCHAR(64) PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
					certificate_id VARCHAR(64) NOT NULL UNIQUE,
					recipient_name VARCHAR(160) NOT NULL,
					total_spots_visited INT NOT NULL DEFAULT 10,
					signatory_title VARCHAR(200) NOT NULL,
					signatory_name VARCHAR(200) NOT NULL,
					verification_url TEXT NOT NULL,
					qr_code_url TEXT NOT NULL,
					pdf_download_url TEXT NOT NULL,
					issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
				);
			`,
		},
		{
			label: "seed admin sistem users",
			query: `
				INSERT INTO users (id, phone_number, full_name, role)
				VALUES
					('usr-admin-01', '628110000001', 'Admin Dispar Sumbar', 'admin_dispar'),
					('user-admin-dispar-01', '628110000002', 'Operator Dispar Sumbar', 'admin_dispar'),
					('usr-admin-komando-01', '628110000003', 'Komando Pusat WISGO', 'admin_dispar')
				ON CONFLICT DO NOTHING;
			`,
		},
		{
			label: "tabel challenges",
			query: `
				CREATE TABLE IF NOT EXISTS challenges (
					id VARCHAR(64) PRIMARY KEY,
					created_by_admin_id VARCHAR(64) NOT NULL REFERENCES users(id),
					title VARCHAR(255) NOT NULL,
					description TEXT NOT NULL,
					target_destination_count INT NOT NULL,
					reward_title VARCHAR(255) NOT NULL,
					reward_type VARCHAR(100) NOT NULL,
					reward_points INT NOT NULL DEFAULT 0,
					is_active BOOLEAN NOT NULL DEFAULT TRUE,
					created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
					checkin_tagline VARCHAR(255) NOT NULL DEFAULT '',
					category VARCHAR(100) NOT NULL DEFAULT 'Alam & Geopark',
					duration_days INT NOT NULL DEFAULT 60,
					expires_at TIMESTAMPTZ
				);
				ALTER TABLE challenges ADD COLUMN IF NOT EXISTS checkin_tagline VARCHAR(255) NOT NULL DEFAULT '';
				ALTER TABLE challenges ADD COLUMN IF NOT EXISTS category VARCHAR(100) NOT NULL DEFAULT 'Alam & Geopark';
				ALTER TABLE challenges ADD COLUMN IF NOT EXISTS duration_days INT NOT NULL DEFAULT 60;
				ALTER TABLE challenges ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;
			`,
		},
		{
			label: "tabel challenge_destinations",
			query: `
				CREATE TABLE IF NOT EXISTS challenge_destinations (
					challenge_id VARCHAR(64) NOT NULL REFERENCES challenges(id) ON DELETE CASCADE,
					destination_id VARCHAR(64) NOT NULL REFERENCES destinations(id) ON DELETE CASCADE,
					sort_order INT NOT NULL DEFAULT 0,
					PRIMARY KEY (challenge_id, destination_id)
				);
				ALTER TABLE challenge_destinations ADD COLUMN IF NOT EXISTS sort_order INT NOT NULL DEFAULT 0;
				CREATE INDEX IF NOT EXISTS idx_challenge_destinations_order ON challenge_destinations (challenge_id, sort_order);
			`,
		},
		{
			label: "tabel user_challenge_rewards",
			query: `
				CREATE TABLE IF NOT EXISTS user_challenge_rewards (
					id VARCHAR(64) PRIMARY KEY,
					challenge_id VARCHAR(64) NOT NULL REFERENCES challenges(id) ON DELETE CASCADE,
					user_id VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
					progress_count INT NOT NULL DEFAULT 0,
					status VARCHAR(50) NOT NULL DEFAULT 'DALAM_PROGRES',
					jenis_reward VARCHAR(100) NOT NULL DEFAULT '',
					reward VARCHAR(255) NOT NULL DEFAULT '',
					certificate_code VARCHAR(100) UNIQUE,
					certificate_url TEXT,
					reward_notes TEXT NOT NULL DEFAULT '',
					claimed_at TIMESTAMPTZ,
					approved_at TIMESTAMPTZ,
					completed_at TIMESTAMPTZ
				);
				ALTER TABLE user_challenge_rewards ADD COLUMN IF NOT EXISTS reward_notes TEXT NOT NULL DEFAULT '';
				ALTER TABLE user_challenge_rewards ADD COLUMN IF NOT EXISTS claimed_at TIMESTAMPTZ;
				ALTER TABLE user_challenge_rewards ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;
				ALTER TABLE user_challenge_rewards ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;
				ALTER TABLE user_challenge_rewards ALTER COLUMN status SET DEFAULT 'DALAM_PROGRES';
				ALTER TABLE user_challenge_rewards DROP CONSTRAINT IF EXISTS user_challenge_rewards_status_check;
				UPDATE user_challenge_rewards SET status = 'DALAM_PROGRES' WHERE status = 'IN_PROGRESS';
				UPDATE user_challenge_rewards SET status = 'SIAP_KLAIM' WHERE status = 'COMPLETED';
				UPDATE user_challenge_rewards SET status = 'HADIAH_TERKIRIM' WHERE status = 'CLAIMED';
				ALTER TABLE user_challenge_rewards ADD CONSTRAINT user_challenge_rewards_status_check CHECK (status IN ('DALAM_PROGRES', 'SIAP_KLAIM', 'HADIAH_TERKIRIM'));
				DO $$
				BEGIN
					IF NOT EXISTS (
						SELECT 1 FROM pg_constraint
						WHERE conname = 'uq_user_challenge'
						  AND conrelid = 'user_challenge_rewards'::regclass
					) THEN
						ALTER TABLE user_challenge_rewards ADD CONSTRAINT uq_user_challenge UNIQUE (challenge_id, user_id);
					END IF;
				END $$;
				CREATE INDEX IF NOT EXISTS idx_rewards_challenge ON user_challenge_rewards (challenge_id);
				CREATE INDEX IF NOT EXISTS idx_rewards_status ON user_challenge_rewards (status);
			`,
		},
		{
			label: "tabel adventurer_levels",
			query: `
				CREATE TABLE IF NOT EXISTS adventurer_levels (
					level INT PRIMARY KEY CHECK (level BETWEEN 1 AND 5),
					name VARCHAR(60) NOT NULL,
					title VARCHAR(120) NOT NULL,
					min_trips INT NOT NULL DEFAULT 0,
					min_checkpoints INT NOT NULL DEFAULT 0,
					min_xp INT NOT NULL DEFAULT 0,
					max_xp INT NOT NULL DEFAULT 300,
					badge_icon VARCHAR(80) NOT NULL DEFAULT 'hiking',
					badge_color VARCHAR(20) NOT NULL DEFAULT '#767676',
					perk_description TEXT NOT NULL DEFAULT '',
					updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
				);
				INSERT INTO adventurer_levels (level, name, title, min_trips, min_checkpoints, min_xp, max_xp, badge_icon, badge_color, perk_description)
				VALUES
					(1, 'Beginner', 'Level 1 – Beginner', 1, 1, 0, 300, 'Compass', '#64748B', 'Akses Peta Wisata & Check-in GPS Pertama'),
					(2, 'Explorer', 'Level 2 – Explorer', 3, 5, 300, 700, 'MapPin', '#2563EB', 'Stempel Paspor Digital & Diskon Tiket Nagari 5%'),
					(3, 'Adventurer', 'Level 3 – Adventurer', 6, 12, 700, 1200, 'Mountain', '#16A34A', 'Kamus Budaya Audio & Lencana Khusus Geotourist'),
					(4, 'Trailblazer', 'Level 4 – Trailblazer', 12, 25, 1200, 2000, 'Flame', '#D97706', 'Tier Platinum Gaode Ranking & Rekomendasi Khusus Dispar'),
					(5, 'Wanderer', 'Level 5 – Wanderer', 20, 40, 2000, 3000, 'Award', '#8B5CF6', 'Apresiasi Pemprov Sumbar, Paspor Emas & Peringkat Elit')
				ON CONFLICT (level) DO NOTHING;
			`,
		},
		{
			label: "tabel user_xp_adjustments",
			query: `
				CREATE TABLE IF NOT EXISTS user_xp_adjustments (
					id VARCHAR(64) PRIMARY KEY,
					user_id VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
					destination_id VARCHAR(64) DEFAULT '',
					destination_name VARCHAR(200) NOT NULL,
					xp_delta INT NOT NULL,
					source VARCHAR(40) NOT NULL DEFAULT 'ADMIN_VERIFY',
					badge_title VARCHAR(160) DEFAULT '',
					notes TEXT DEFAULT '',
					verified_by VARCHAR(64) NOT NULL DEFAULT 'admin',
					created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
				);
				CREATE INDEX IF NOT EXISTS idx_user_xp_adjustments_user ON user_xp_adjustments (user_id, created_at DESC);
				CREATE UNIQUE INDEX IF NOT EXISTS uq_user_xp_adjustments_point_creator
					ON user_xp_adjustments (user_id, destination_id)
					WHERE source = 'POINT_CREATOR' AND destination_id <> '';
			`,
		},
		{
			label: "tabel posting_share_templates",
			query: shareTemplatesEnsureDDL,
		},
		{
			label: "seed starter challenges",
			query: `
				INSERT INTO challenges (id, created_by_admin_id, title, checkin_tagline, category, description, target_destination_count, reward_title, reward_type, reward_points, duration_days, is_active)
				VALUES
					('chl-10-destinasi', 'usr-admin-01', 'Tantangan 10 Destinasi Nagari', 'Kumpulkan 10 Stempel Paspor Digital Sumbar', 'Alam & Geopark', 'Lakukan check-in GPS (<500m) atau scan Plang Smart QR pada 10 destinasi resmi pilihan Dispar Sumbar untuk membuka E-Sertifikat Gubernur.', 10, '500 XP + E-Sertifikat Gubernur & Lencana Wanderer', 'Sertifikat & XP', 500, 90, TRUE),
					('chl-rute-geotourist', 'usr-admin-01', 'Rute Geotourist Lembah & Danau', 'Taklukkan 5 Ikon Geopark & Danau Vulkanik', 'Alam & Geopark', 'Selesaikan kunjungan terverifikasi di Lembah Harau, Kelok Sembilan, Danau Maninjau, Danau Singkarak, dan Lembah Anai.', 5, '350 XP + Lencana Khusus Geotourist Sumbar', 'Badge Khusus', 350, 60, TRUE),
					('chl-luhak-nan-tuo', 'usr-admin-01', 'Jejak Adat Luhak Nan Tuo', 'Jelajahi 3 Warisan Sejarah & Nagari Adat', 'Budaya & Nagari', 'Kunjungi Jam Gadang Bukittinggi, Istano Basa Pagaruyung, dan Nagari Tuo Pariangan.', 3, '300 XP + Voucher Tenun Nagari & Lencana Pariangan', 'Voucher', 300, 45, TRUE)
				ON CONFLICT (id) DO NOTHING;

				INSERT INTO challenge_destinations (challenge_id, destination_id, sort_order)
				SELECT c.id, d.id, v.sort_order
				FROM (
					VALUES
						('chl-10-destinasi', 'dest-001', 1),
						('chl-10-destinasi', 'dest-002', 2),
						('chl-10-destinasi', 'dest-003', 3),
						('chl-10-destinasi', 'dest-005', 4),
						('chl-10-destinasi', 'dest-006', 5),
						('chl-10-destinasi', 'dest-007', 6),
						('chl-10-destinasi', 'dest-009', 7),
						('chl-10-destinasi', 'dest-013', 8),
						('chl-10-destinasi', 'dest-018', 9),
						('chl-10-destinasi', 'dest-019', 10),
						('chl-rute-geotourist', 'dest-001', 1),
						('chl-rute-geotourist', 'dest-006', 2),
						('chl-rute-geotourist', 'dest-007', 3),
						('chl-rute-geotourist', 'dest-018', 4),
						('chl-rute-geotourist', 'dest-019', 5),
						('chl-luhak-nan-tuo', 'dest-002', 1),
						('chl-luhak-nan-tuo', 'dest-003', 2),
						('chl-luhak-nan-tuo', 'dest-013', 3)
				) AS v(challenge_id, destination_id, sort_order)
				INNER JOIN challenges c ON c.id = v.challenge_id
				INNER JOIN destinations d ON d.id = v.destination_id
				ON CONFLICT (challenge_id, destination_id) DO NOTHING;
			`,
		},
	}

	for _, step := range ddlSteps {
		if _, err := r.db.Exec(step.query); err != nil {
			log.Printf("[Gamification WARN] Gagal ensure %s: %v", step.label, err)
		}
	}
}

func (r *postgresRepository) GetIconicSpots() []models.IconicSpotItem {
	rows, err := r.db.Query(`
		SELECT d.id, d.name, COALESCE(d.city_regency, ''), d.latitude, d.longitude, p.badge_name, COALESCE(d.qr_placard_code, ''),
		       CASE WHEN COALESCE(p.xp_reward, 0) > 0 THEN p.xp_reward ELSE 50 END,
		       CASE WHEN COALESCE(d.checkin_radius_m, 0) BETWEEN 50 AND 2000 THEN d.checkin_radius_m ELSE 200 END
		FROM passport_iconic_spots p
		INNER JOIN destinations d ON d.id = p.destination_id
		WHERE p.is_active = TRUE
		  AND COALESCE(d.checkin_enabled, FALSE) = TRUE
		  AND COALESCE(d.verification_status, 'verified') = 'verified'
		  AND d.closed_at IS NULL
		ORDER BY p.sort_order ASC, d.id ASC;
	`)
	if err != nil {
		log.Printf("[Gamification WARN] GetIconicSpots gagal memuat dari DB: %v", err)
		return []models.IconicSpotItem{}
	}
	defer rows.Close()

	spots := make([]models.IconicSpotItem, 0, 10)
	for rows.Next() {
		var s models.IconicSpotItem
		if scanErr := rows.Scan(&s.ID, &s.Name, &s.Regency, &s.Latitude, &s.Longitude, &s.BadgeName, &s.QRPlacardCode, &s.XPReward, &s.CheckInRadiusM); scanErr == nil {
			s.XPReward = normalizeSpotXPReward(s.XPReward)
			s.CheckInRadiusM = normalizeCheckInRadiusM(s.CheckInRadiusM)
			spots = append(spots, s)
		}
	}
	return spots
}

func (r *postgresRepository) GetSpotByID(id string) (*models.IconicSpotItem, bool) {
	trimmed := strings.TrimSpace(id)
	if trimmed == "" {
		return nil, false
	}
	normID := normalizeSpotLookupID(trimmed)

	var s models.IconicSpotItem
	err := r.db.QueryRow(`
		SELECT d.id, d.name, COALESCE(d.city_regency, ''), d.latitude, d.longitude,
		       COALESCE(NULLIF(TRIM(p.badge_name), ''), 'Lencana ' || d.name),
		       COALESCE(d.qr_placard_code, ''),
		       CASE
		           WHEN COALESCE(p.is_active, FALSE) = TRUE AND COALESCE(p.xp_reward, 0) > 0 THEN p.xp_reward
		           WHEN COALESCE(d.checkin_points, 0) > 0 THEN d.checkin_points
		           ELSE 50
		       END,
		       CASE WHEN COALESCE(d.checkin_radius_m, 0) BETWEEN 50 AND 2000 THEN d.checkin_radius_m ELSE 200 END
		FROM destinations d
		LEFT JOIN passport_iconic_spots p ON p.destination_id = d.id
		WHERE COALESCE(d.verification_status, 'verified') = 'verified'
		  AND d.closed_at IS NULL
		  AND COALESCE(d.checkin_enabled, FALSE) = TRUE
		  AND (
		      LOWER(d.id) = $1
		      OR (COALESCE(d.qr_placard_code, '') <> '' AND LOWER(d.qr_placard_code) = LOWER($2))
		      OR LOWER(d.name) = LOWER($2)
		  )
		LIMIT 1;
	`, normID, trimmed).Scan(
		&s.ID, &s.Name, &s.Regency, &s.Latitude, &s.Longitude,
		&s.BadgeName, &s.QRPlacardCode, &s.XPReward, &s.CheckInRadiusM,
	)
	if err != nil {
		return nil, false
	}
	s.XPReward = normalizeSpotXPReward(s.XPReward)
	s.CheckInRadiusM = normalizeCheckInRadiusM(s.CheckInRadiusM)
	return &s, true
}

func (r *postgresRepository) SetIconicSpots(spots []AdminIconicSpotInput, updatedBy string) ([]models.IconicSpotItem, error) {
	actor := strings.TrimSpace(updatedBy)
	if actor == "" {
		actor = "admin"
	}

	tx, err := r.db.Begin()
	if err != nil {
		return nil, fmt.Errorf("gagal memulai transaksi database: %w", err)
	}
	defer func() {
		_ = tx.Rollback()
	}()

	if _, err := tx.Exec(`UPDATE passport_iconic_spots SET is_active = FALSE, updated_at = NOW();`); err != nil {
		return nil, fmt.Errorf("gagal mereset daftar destinasi ikonik: %w", err)
	}

	if len(spots) == 0 {
		if err := tx.Commit(); err != nil {
			return nil, fmt.Errorf("gagal commit daftar destinasi ikonik kosong: %w", err)
		}
		return []models.IconicSpotItem{}, nil
	}

	// 1. Normalisasi & deduplikasi ID terlebih dahulu
	type normalizedSpot struct {
		destID    string
		rawID     string
		badgeName string
		sortOrder int
		xpReward  sql.NullInt64
	}
	seen := make(map[string]struct{}, len(spots))
	ordered := make([]normalizedSpot, 0, len(spots))
	destIDs := make([]string, 0, len(spots))
	for i, in := range spots {
		destID := normalizeSpotLookupID(in.DestinationID)
		if destID == "" {
			return nil, fmt.Errorf("destination_id wajib diisi")
		}
		if _, dup := seen[destID]; dup {
			continue
		}
		seen[destID] = struct{}{}
		sortOrder := in.SortOrder
		if sortOrder <= 0 {
			sortOrder = i + 1
		}
		var xpReward sql.NullInt64
		if in.XPReward != nil {
			if *in.XPReward <= 0 {
				return nil, fmt.Errorf("xp_reward untuk destinasi '%s' harus lebih besar dari 0", in.DestinationID)
			}
			xpReward = sql.NullInt64{Int64: int64(*in.XPReward), Valid: true}
		}
		ordered = append(ordered, normalizedSpot{
			destID:    destID,
			rawID:     in.DestinationID,
			badgeName: strings.TrimSpace(in.BadgeName),
			sortOrder: sortOrder,
			xpReward:  xpReward,
		})
		destIDs = append(destIDs, destID)
	}

	// 2. Batch lookup destinasi & verifikasi status aktif/tidak ditutup bencana dalam 1 query (Anti N+1)
	type destLookupRow struct {
		name               string
		verificationStatus string
		isClosed           bool
	}
	destByID := make(map[string]destLookupRow, len(destIDs))
	if len(destIDs) > 0 {
		dRows, err := tx.Query(`
			SELECT id, name, COALESCE(verification_status, 'verified'), closed_at IS NOT NULL
			FROM destinations
			WHERE id = ANY($1);
		`, pq.Array(destIDs))
		if err != nil {
			return nil, fmt.Errorf("gagal memverifikasi daftar destinasi ikonik: %w", err)
		}
		for dRows.Next() {
			var id string
			var info destLookupRow
			if scanErr := dRows.Scan(&id, &info.name, &info.verificationStatus, &info.isClosed); scanErr == nil {
				destByID[id] = info
			}
		}
		_ = dRows.Close()
	}

	for _, item := range ordered {
		destInfo, exists := destByID[item.destID]
		if !exists {
			return nil, fmt.Errorf("destinasi '%s' tidak ditemukan di tabel destinations", item.rawID)
		}
		if !strings.EqualFold(strings.TrimSpace(destInfo.verificationStatus), "verified") || destInfo.isClosed {
			return nil, fmt.Errorf("destinasi '%s' belum terverifikasi atau sedang ditutup sehingga tidak dapat dijadikan spot check-in", item.rawID)
		}
		badge := item.badgeName
		if badge == "" {
			badge = fmt.Sprintf("Lencana %s", destInfo.name)
		}

		_, err := tx.Exec(`
			INSERT INTO passport_iconic_spots (destination_id, badge_name, sort_order, xp_reward, is_active, updated_by, updated_at)
			VALUES ($1, $2, $3, COALESCE($4::int, 50), TRUE, $5, NOW())
			ON CONFLICT (destination_id) DO UPDATE SET
				badge_name = EXCLUDED.badge_name,
				sort_order = EXCLUDED.sort_order,
				xp_reward = COALESCE($4::int, passport_iconic_spots.xp_reward),
				is_active = TRUE,
				updated_by = EXCLUDED.updated_by,
				updated_at = NOW();
		`, item.destID, badge, item.sortOrder, item.xpReward, actor)
		if err != nil {
			return nil, fmt.Errorf("gagal menyimpan destinasi ikonik '%s': %w", item.destID, err)
		}

		// Sinkronkan kontrol check-in destinasi: destinasi yang masuk spot aktif otomatis checkin_enabled = TRUE
		if _, syncErr := tx.Exec(`
			UPDATE destinations
			SET checkin_enabled = TRUE,
			    checkin_points = COALESCE($2::int, checkin_points),
			    updated_at = NOW()
			WHERE id = $1;
		`, item.destID, item.xpReward); syncErr != nil {
			return nil, fmt.Errorf("gagal menyinkronkan status check-in destinasi '%s': %w", item.destID, syncErr)
		}
	}

	if err := tx.Commit(); err != nil {
		return nil, fmt.Errorf("gagal commit destinasi ikonik: %w", err)
	}

	return r.GetIconicSpots(), nil
}

func (r *postgresRepository) AddPassportStamp(userID, spotID string, t time.Time, xpEarned int) (bool, error) {
	// Verifikasi user benar-benar terdaftar di tabel users (tanpa auto-insert akun fiktif)
	var exists int
	if err := r.db.QueryRow(`SELECT 1 FROM users WHERE id = $1;`, userID).Scan(&exists); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, fmt.Errorf("pengguna '%s' tidak ditemukan, silakan login terlebih dahulu", userID)
		}
		return false, fmt.Errorf("gagal memverifikasi akun pengguna di database: %w", err)
	}

	passID := fmt.Sprintf("pass-%d", time.Now().UnixNano())
	snapshotXP := normalizeSpotXPReward(xpEarned)
	var insertedID string
	err := r.db.QueryRow(`
		INSERT INTO stemp_visit (id, user_id, destination_id, checked_in_at, is_gps_valid, xp_earned)
		VALUES ($1, $2, $3, $4, TRUE, $5)
		ON CONFLICT (user_id, destination_id) DO NOTHING
		RETURNING id;
	`, passID, userID, spotID, t, snapshotXP).Scan(&insertedID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, nil
		}
		return false, fmt.Errorf("gagal menyimpan stempel kunjungan ke database: %w", err)
	}

	return true, nil
}

func (r *postgresRepository) GetUserPassportStamps(userID string) map[string]PassportStamp {
	result := make(map[string]PassportStamp)
	rows, err := r.db.Query(`
		SELECT destination_id, checked_in_at,
		       CASE WHEN COALESCE(xp_earned, 0) > 0 THEN xp_earned ELSE 50 END
		FROM stemp_visit
		WHERE user_id = $1;
	`, userID)
	if err != nil {
		log.Printf("[Gamification ERROR] GetUserPassportStamps(%s): %v", userID, err)
		return result
	}
	defer rows.Close()

	for rows.Next() {
		var spotID string
		var checkIn time.Time
		var xpEarned int
		if scanErr := rows.Scan(&spotID, &checkIn, &xpEarned); scanErr == nil {
			result[spotID] = PassportStamp{
				CheckedInAt: checkIn,
				XPEarned:    normalizeStampXP(xpEarned),
			}
		}
	}
	return result
}

func (r *postgresRepository) SaveCertificate(userID string, cert CertificateResponse) (bool, error) {
	res, err := r.db.Exec(`
		INSERT INTO governor_certificates (
			user_id, certificate_id, recipient_name, total_spots_visited,
			signatory_title, signatory_name, verification_url, qr_code_url, pdf_download_url, issued_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
		ON CONFLICT (user_id) DO NOTHING;
	`, userID, cert.CertificateID, cert.RecipientName, cert.TotalSpotsVisited,
		cert.SignatoryTitle, cert.SignatoryName, cert.VerificationURL,
		cert.QRCodeURL, cert.PDFDownloadURL, cert.IssuedAt)
	if err != nil {
		return false, fmt.Errorf("gagal menyimpan sertifikat gubernur: %w", err)
	}
	affected, _ := res.RowsAffected()
	return affected > 0, nil
}

func (r *postgresRepository) GetUserDisplayName(userID string) string {
	var name string
	if err := r.db.QueryRow(`SELECT COALESCE(NULLIF(TRIM(full_name), ''), '') FROM users WHERE id = $1;`, userID).Scan(&name); err != nil {
		return ""
	}
	return strings.TrimSpace(name)
}

func (r *postgresRepository) GetCertificate(userID string) (*CertificateResponse, bool) {
	var cert CertificateResponse
	err := r.db.QueryRow(`
		SELECT certificate_id, recipient_name, issued_at, total_spots_visited,
		       signatory_title, signatory_name, verification_url, qr_code_url, pdf_download_url
		FROM governor_certificates
		WHERE user_id = $1;
	`, userID).Scan(
		&cert.CertificateID, &cert.RecipientName, &cert.IssuedAt, &cert.TotalSpotsVisited,
		&cert.SignatoryTitle, &cert.SignatoryName, &cert.VerificationURL, &cert.QRCodeURL, &cert.PDFDownloadURL,
	)
	if err != nil {
		return nil, false
	}
	return &cert, true
}

func (r *postgresRepository) GetLeaderboard(limit int) ([]LeaderboardEntry, error) {
	if limit <= 0 {
		limit = 20
	}
	required := len(r.GetIconicSpots())

	rows, err := r.db.Query(`
		SELECT sv.user_id,
		       COALESCE(NULLIF(TRIM(u.full_name), ''), 'Penjelajah Ranah Minang') AS full_name,
		       COUNT(DISTINCT sv.destination_id) AS total_stamps,
		       MAX(sv.checked_in_at) AS last_checkin_at
		FROM stemp_visit sv
		LEFT JOIN users u ON u.id = sv.user_id
		GROUP BY sv.user_id, u.full_name
		ORDER BY total_stamps DESC, last_checkin_at ASC, sv.user_id ASC
		LIMIT $1;
	`, limit)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat papan peringkat penjelajah: %w", err)
	}
	defer rows.Close()

	entries := make([]LeaderboardEntry, 0, limit)
	rank := 1
	for rows.Next() {
		var e LeaderboardEntry
		if scanErr := rows.Scan(&e.UserID, &e.FullName, &e.TotalStamps, &e.LastCheckInAt); scanErr == nil {
			e.Rank = rank
			e.RequiredStamps = required
			e.GeodePoints = computeGeodePoints(e.TotalStamps, required)
			e.Tier = computeGeodeTier(e.TotalStamps, required)
			entries = append(entries, e)
			rank++
		}
	}
	return entries, nil
}

type challengeScanner interface {
	Scan(dest ...interface{}) error
}

func scanChallengeRow(scanner challengeScanner) (ChallengeItem, error) {
	var ch ChallengeItem
	var expiresAt sql.NullTime
	err := scanner.Scan(
		&ch.ID,
		&ch.CreatedByAdminID,
		&ch.Title,
		&ch.CheckinTagline,
		&ch.Category,
		&ch.Description,
		&ch.TargetDestinationCount,
		&ch.RewardTitle,
		&ch.RewardType,
		&ch.RewardPoints,
		&ch.DurationDays,
		&ch.IsActive,
		&ch.CreatedAt,
		&expiresAt,
		&ch.ParticipantCount,
		&ch.CompletedCount,
	)
	if err != nil {
		return ChallengeItem{}, err
	}
	ch.TargetDestinationIDs = make([]string, 0)
	ch.TargetDestinations = make([]string, 0)
	if expiresAt.Valid {
		t := expiresAt.Time
		ch.ExpiresAt = &t
	}
	return ch, nil
}

func scanUserChallengeRewardRow(scanner challengeScanner) (UserChallengeRewardItem, error) {
	var rw UserChallengeRewardItem
	var completedAt, claimedAt, approvedAt sql.NullTime
	err := scanner.Scan(
		&rw.ID,
		&rw.ChallengeID,
		&rw.ChallengeTitle,
		&rw.UserID,
		&rw.TouristName,
		&rw.TouristPhone,
		&rw.ProgressCount,
		&rw.TargetDestinationCount,
		&rw.Status,
		&rw.JenisReward,
		&rw.Reward,
		&rw.CertificateCode,
		&rw.CertificateURL,
		&completedAt,
		&claimedAt,
		&approvedAt,
		&rw.RewardNotes,
	)
	if err != nil {
		return UserChallengeRewardItem{}, err
	}
	if completedAt.Valid {
		t := completedAt.Time
		rw.CompletedAt = &t
	}
	if claimedAt.Valid {
		t := claimedAt.Time
		rw.ClaimedAt = &t
	}
	if approvedAt.Valid {
		t := approvedAt.Time
		rw.ApprovedAt = &t
	}
	return rw, nil
}

const challengeBaseSelect = `
	SELECT
		c.id,
		c.created_by_admin_id,
		c.title,
		COALESCE(c.checkin_tagline, ''),
		COALESCE(c.category, 'Alam & Geopark'),
		c.description,
		c.target_destination_count,
		c.reward_title,
		c.reward_type,
		c.reward_points,
		COALESCE(c.duration_days, 60),
		c.is_active,
		c.created_at,
		c.expires_at,
		COALESCE((SELECT COUNT(*) FROM user_challenge_rewards ucr WHERE ucr.challenge_id = c.id), 0) AS participant_count,
		COALESCE((SELECT COUNT(*) FROM user_challenge_rewards ucr WHERE ucr.challenge_id = c.id AND ucr.status IN ('SIAP_KLAIM', 'HADIAH_TERKIRIM')), 0) AS completed_count
	FROM challenges c
`

const challengeRewardBaseSelect = `
	SELECT
		ucr.id,
		ucr.challenge_id,
		COALESCE(c.title, ''),
		ucr.user_id,
		COALESCE(NULLIF(TRIM(u.full_name), ''), 'Penjelajah Ranah Minang'),
		COALESCE(u.phone_number, ''),
		ucr.progress_count,
		COALESCE(c.target_destination_count, 0),
		ucr.status,
		ucr.jenis_reward,
		ucr.reward,
		COALESCE(ucr.certificate_code, ''),
		COALESCE(ucr.certificate_url, ''),
		ucr.completed_at,
		ucr.claimed_at,
		ucr.approved_at,
		COALESCE(ucr.reward_notes, '')
	FROM user_challenge_rewards ucr
	INNER JOIN challenges c ON c.id = ucr.challenge_id
	LEFT JOIN users u ON u.id = ucr.user_id
`

func (r *postgresRepository) ensureAdminUserTx(tx *sql.Tx, adminID string) error {
	actor := strings.TrimSpace(adminID)
	if actor == "" {
		actor = "usr-admin-01"
	}

	var exists int
	err := tx.QueryRow(`SELECT 1 FROM users WHERE id = $1;`, actor).Scan(&exists)
	if err == nil {
		return nil
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return fmt.Errorf("gagal memeriksa akun admin '%s': %w", actor, err)
	}

	for attempt := 0; attempt < 3; attempt++ {
		uniquePhone := fmt.Sprintf("628%013d", (time.Now().UnixNano()+int64(attempt))%10000000000000)
		_, insErr := tx.Exec(`
			INSERT INTO users (id, phone_number, full_name, role)
			VALUES ($1, $2, 'Admin Dispar Sumbar', 'admin_dispar')
			ON CONFLICT DO NOTHING;
		`, actor, uniquePhone)
		if insErr != nil {
			return fmt.Errorf("gagal memastikan akun admin '%s': %w", actor, insErr)
		}
		if checkErr := tx.QueryRow(`SELECT 1 FROM users WHERE id = $1;`, actor).Scan(&exists); checkErr == nil {
			return nil
		}
	}
	return fmt.Errorf("gagal menyiapkan baris akun admin '%s' di tabel users", actor)
}

func (r *postgresRepository) replaceChallengeTargetsTx(tx *sql.Tx, challengeID string, targetIDs []string) error {
	if _, err := tx.Exec(`DELETE FROM challenge_destinations WHERE challenge_id = $1;`, challengeID); err != nil {
		return fmt.Errorf("gagal memperbarui destinasi target challenge: %w", err)
	}
	for idx, destID := range targetIDs {
		_, err := tx.Exec(`
			INSERT INTO challenge_destinations (challenge_id, destination_id, sort_order)
			VALUES ($1, $2, $3)
			ON CONFLICT (challenge_id, destination_id) DO UPDATE SET sort_order = EXCLUDED.sort_order;
		`, challengeID, destID, idx+1)
		if err != nil {
			return fmt.Errorf("gagal menyimpan destinasi target '%s': %w", destID, err)
		}
	}
	return nil
}

func (r *postgresRepository) ListChallenges(includeInactive bool) ([]ChallengeItem, error) {
	rows, err := r.db.Query(challengeBaseSelect+`
		WHERE ($1 = TRUE OR c.is_active = TRUE)
		ORDER BY c.created_at ASC, c.id ASC;
	`, includeInactive)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat daftar tantangan: %w", err)
	}

	items := make([]ChallengeItem, 0)
	indexByID := make(map[string]int)
	for rows.Next() {
		ch, scanErr := scanChallengeRow(rows)
		if scanErr != nil {
			rows.Close()
			return nil, fmt.Errorf("gagal membaca baris tantangan: %w", scanErr)
		}
		indexByID[ch.ID] = len(items)
		items = append(items, ch)
	}
	if rowsErr := rows.Err(); rowsErr != nil {
		rows.Close()
		return nil, fmt.Errorf("gagal membaca daftar tantangan: %w", rowsErr)
	}
	rows.Close()

	if len(items) == 0 {
		return items, nil
	}

	destRows, err := r.db.Query(`
		SELECT cd.challenge_id, cd.destination_id, COALESCE(d.name, cd.destination_id)
		FROM challenge_destinations cd
		LEFT JOIN destinations d ON d.id = cd.destination_id
		ORDER BY cd.challenge_id ASC, cd.sort_order ASC, cd.destination_id ASC;
	`)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat destinasi target tantangan: %w", err)
	}
	defer destRows.Close()

	for destRows.Next() {
		var challengeID, destID, destName string
		if scanErr := destRows.Scan(&challengeID, &destID, &destName); scanErr == nil {
			if idx, ok := indexByID[challengeID]; ok {
				items[idx].TargetDestinationIDs = append(items[idx].TargetDestinationIDs, destID)
				items[idx].TargetDestinations = append(items[idx].TargetDestinations, destName)
			}
		}
	}
	return items, nil
}

func (r *postgresRepository) GetChallengeByID(id string) (*ChallengeItem, bool, error) {
	ch, err := scanChallengeRow(r.db.QueryRow(challengeBaseSelect+` WHERE c.id = $1;`, id))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, false, nil
		}
		return nil, false, fmt.Errorf("gagal memuat detail tantangan: %w", err)
	}

	destRows, err := r.db.Query(`
		SELECT cd.destination_id, COALESCE(d.name, cd.destination_id)
		FROM challenge_destinations cd
		LEFT JOIN destinations d ON d.id = cd.destination_id
		WHERE cd.challenge_id = $1
		ORDER BY cd.sort_order ASC, cd.destination_id ASC;
	`, id)
	if err != nil {
		return nil, false, fmt.Errorf("gagal memuat destinasi tantangan: %w", err)
	}
	defer destRows.Close()

	for destRows.Next() {
		var destID, destName string
		if scanErr := destRows.Scan(&destID, &destName); scanErr == nil {
			ch.TargetDestinationIDs = append(ch.TargetDestinationIDs, destID)
			ch.TargetDestinations = append(ch.TargetDestinations, destName)
		}
	}
	return &ch, true, nil
}

func (r *postgresRepository) CreateChallenge(item ChallengeItem) (*ChallengeItem, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, fmt.Errorf("gagal memulai transaksi tantangan: %w", err)
	}
	defer func() {
		_ = tx.Rollback()
	}()

	actor := strings.TrimSpace(item.CreatedByAdminID)
	if actor == "" {
		actor = "usr-admin-01"
	}
	if err := r.ensureAdminUserTx(tx, actor); err != nil {
		return nil, err
	}

	var expiresAt sql.NullTime
	if item.ExpiresAt != nil {
		expiresAt = sql.NullTime{Time: *item.ExpiresAt, Valid: true}
	}

	_, err = tx.Exec(`
		INSERT INTO challenges (
			id, created_by_admin_id, title, checkin_tagline, category, description,
			target_destination_count, reward_title, reward_type, reward_points,
			duration_days, is_active, created_at, expires_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14);
	`, item.ID, actor, item.Title, item.CheckinTagline, item.Category, item.Description,
		item.TargetDestinationCount, item.RewardTitle, item.RewardType, item.RewardPoints,
		item.DurationDays, item.IsActive, item.CreatedAt, expiresAt)
	if err != nil {
		return nil, fmt.Errorf("gagal menyimpan tantangan baru: %w", err)
	}

	if err := r.replaceChallengeTargetsTx(tx, item.ID, item.TargetDestinationIDs); err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, fmt.Errorf("gagal commit tantangan baru: %w", err)
	}

	created, _, err := r.GetChallengeByID(item.ID)
	return created, err
}

func (r *postgresRepository) UpdateChallenge(id string, item ChallengeItem) (*ChallengeItem, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, fmt.Errorf("gagal memulai transaksi pembaruan tantangan: %w", err)
	}
	defer func() {
		_ = tx.Rollback()
	}()

	var expiresAt sql.NullTime
	if item.ExpiresAt != nil {
		expiresAt = sql.NullTime{Time: *item.ExpiresAt, Valid: true}
	}

	var updatedID string
	err = tx.QueryRow(`
		UPDATE challenges
		SET title = $2,
		    checkin_tagline = $3,
		    category = $4,
		    description = $5,
		    target_destination_count = $6,
		    reward_title = $7,
		    reward_type = $8,
		    reward_points = $9,
		    duration_days = $10,
		    is_active = $11,
		    expires_at = $12
		WHERE id = $1
		RETURNING id;
	`, id, item.Title, item.CheckinTagline, item.Category, item.Description,
		item.TargetDestinationCount, item.RewardTitle, item.RewardType, item.RewardPoints,
		item.DurationDays, item.IsActive, expiresAt).Scan(&updatedID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrChallengeNotFound
		}
		return nil, fmt.Errorf("gagal memperbarui tantangan: %w", err)
	}

	if err := r.replaceChallengeTargetsTx(tx, id, item.TargetDestinationIDs); err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, fmt.Errorf("gagal commit pembaruan tantangan: %w", err)
	}

	updated, _, err := r.GetChallengeByID(id)
	return updated, err
}

func (r *postgresRepository) DeleteChallenge(id string) error {
	res, err := r.db.Exec(`DELETE FROM challenges WHERE id = $1;`, id)
	if err != nil {
		return fmt.Errorf("gagal menghapus tantangan: %w", err)
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return ErrChallengeNotFound
	}
	return nil
}

func (r *postgresRepository) GetUserChallengeRewards(userID string) (map[string]UserChallengeRewardItem, error) {
	rows, err := r.db.Query(challengeRewardBaseSelect+` WHERE ucr.user_id = $1;`, userID)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat status klaim tantangan pengguna: %w", err)
	}
	defer rows.Close()

	out := make(map[string]UserChallengeRewardItem)
	for rows.Next() {
		rw, scanErr := scanUserChallengeRewardRow(rows)
		if scanErr != nil {
			return nil, fmt.Errorf("gagal membaca status klaim pengguna: %w", scanErr)
		}
		out[rw.ChallengeID] = rw
	}
	return out, nil
}

func (r *postgresRepository) SubmitChallengeClaim(challenge ChallengeItem, userID string, progressCount int) (*UserChallengeRewardItem, bool, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, false, fmt.Errorf("gagal memulai transaksi klaim tantangan: %w", err)
	}
	defer func() {
		_ = tx.Rollback()
	}()

	var touristName, touristPhone string
	err = tx.QueryRow(`
		SELECT COALESCE(NULLIF(TRIM(full_name), ''), 'Penjelajah Ranah Minang'),
		       COALESCE(phone_number, '')
		FROM users
		WHERE id = $1;
	`, userID).Scan(&touristName, &touristPhone)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, false, ErrUserNotFound
		}
		return nil, false, fmt.Errorf("gagal memverifikasi pengguna di database: %w", err)
	}

	var existing UserChallengeRewardItem
	var completedAt, claimedAt, approvedAt sql.NullTime
	err = tx.QueryRow(`
		SELECT id, progress_count, status, jenis_reward, reward,
		       COALESCE(certificate_code, ''), COALESCE(certificate_url, ''),
		       completed_at, claimed_at, approved_at, COALESCE(reward_notes, '')
		FROM user_challenge_rewards
		WHERE challenge_id = $1 AND user_id = $2
		FOR UPDATE;
	`, challenge.ID, userID).Scan(
		&existing.ID,
		&existing.ProgressCount,
		&existing.Status,
		&existing.JenisReward,
		&existing.Reward,
		&existing.CertificateCode,
		&existing.CertificateURL,
		&completedAt,
		&claimedAt,
		&approvedAt,
		&existing.RewardNotes,
	)

	if err != nil && !errors.Is(err, sql.ErrNoRows) {
		return nil, false, fmt.Errorf("gagal memeriksa riwayat klaim tantangan: %w", err)
	}

	if err == nil && (existing.Status == ClaimStatusReady || existing.Status == ClaimStatusDelivered) {
		existing.ChallengeID = challenge.ID
		existing.ChallengeTitle = challenge.Title
		existing.UserID = userID
		existing.TouristName = touristName
		existing.TouristPhone = touristPhone
		existing.TargetDestinationCount = challenge.TargetDestinationCount
		if completedAt.Valid {
			t := completedAt.Time
			existing.CompletedAt = &t
		}
		if claimedAt.Valid {
			t := claimedAt.Time
			existing.ClaimedAt = &t
		}
		if approvedAt.Valid {
			t := approvedAt.Time
			existing.ApprovedAt = &t
		}
		if commitErr := tx.Commit(); commitErr != nil {
			return nil, false, fmt.Errorf("gagal menyelesaikan pemeriksaan klaim: %w", commitErr)
		}
		return &existing, true, nil
	}

	if progressCount < challenge.TargetDestinationCount {
		return nil, false, &IneligibleChallengeClaimError{
			Collected: progressCount,
			Required:  challenge.TargetDestinationCount,
		}
	}

	now := time.Now().UTC()
	jenisReward, reward := normalizeChallengeRewardFields(challenge)
	claimID := existing.ID
	if claimID == "" {
		claimID = generateClaimID(now)
		var insertedID string
		execErr := tx.QueryRow(`
			INSERT INTO user_challenge_rewards (
				id, challenge_id, user_id, progress_count, status,
				jenis_reward, reward, claimed_at, completed_at
			) VALUES ($1, $2, $3, $4, 'SIAP_KLAIM', $5, $6, $7, $7)
			ON CONFLICT (challenge_id, user_id) DO NOTHING
			RETURNING id;
		`, claimID, challenge.ID, userID, progressCount, jenisReward, reward, now).Scan(&insertedID)
		if execErr != nil {
			if errors.Is(execErr, sql.ErrNoRows) {
				_ = tx.Rollback()
				racedExisting, raceErr := scanUserChallengeRewardRow(
					r.db.QueryRow(challengeRewardBaseSelect+` WHERE ucr.challenge_id = $1 AND ucr.user_id = $2;`, challenge.ID, userID),
				)
				if raceErr != nil {
					return nil, false, fmt.Errorf("gagal memuat ulang klaim hadiah tantangan: %w", raceErr)
				}
				return &racedExisting, true, nil
			}
			return nil, false, fmt.Errorf("gagal mengajukan klaim hadiah tantangan: %w", execErr)
		}
	} else {
		_, execErr := tx.Exec(`
			UPDATE user_challenge_rewards
			SET progress_count = $2,
			    status = 'SIAP_KLAIM',
			    jenis_reward = $3,
			    reward = $4,
			    claimed_at = COALESCE(claimed_at, $5),
			    completed_at = COALESCE(completed_at, $5)
			WHERE id = $1 AND status = 'DALAM_PROGRES';
		`, claimID, progressCount, jenisReward, reward, now)
		if execErr != nil {
			return nil, false, fmt.Errorf("gagal memperbarui status klaim hadiah tantangan: %w", execErr)
		}
	}

	if err := tx.Commit(); err != nil {
		return nil, false, fmt.Errorf("gagal commit klaim hadiah tantangan: %w", err)
	}

	item := UserChallengeRewardItem{
		ID:                     claimID,
		ChallengeID:            challenge.ID,
		ChallengeTitle:         challenge.Title,
		UserID:                 userID,
		TouristName:            touristName,
		TouristPhone:           touristPhone,
		ProgressCount:          progressCount,
		TargetDestinationCount: challenge.TargetDestinationCount,
		Status:                 ClaimStatusReady,
		JenisReward:            jenisReward,
		Reward:                 reward,
		CompletedAt:            &now,
		ClaimedAt:              &now,
	}
	return &item, false, nil
}

func (r *postgresRepository) ListChallengeClaims() ([]UserChallengeRewardItem, error) {
	rows, err := r.db.Query(challengeRewardBaseSelect + `
		ORDER BY COALESCE(ucr.claimed_at, ucr.completed_at) DESC NULLS LAST, ucr.id DESC;
	`)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat daftar klaim hadiah tantangan: %w", err)
	}
	defer rows.Close()

	out := make([]UserChallengeRewardItem, 0)
	for rows.Next() {
		rw, scanErr := scanUserChallengeRewardRow(rows)
		if scanErr != nil {
			return nil, fmt.Errorf("gagal membaca baris klaim hadiah: %w", scanErr)
		}
		out = append(out, rw)
	}
	return out, nil
}

func (r *postgresRepository) ApproveChallengeClaim(claimID, rewardNotes string) (*UserChallengeRewardItem, bool, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, false, fmt.Errorf("gagal memulai transaksi persetujuan klaim: %w", err)
	}
	defer func() {
		_ = tx.Rollback()
	}()

	item, err := scanUserChallengeRewardRow(tx.QueryRow(challengeRewardBaseSelect+` WHERE ucr.id = $1 FOR UPDATE OF ucr;`, claimID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, false, ErrClaimNotFound
		}
		return nil, false, fmt.Errorf("gagal membaca data klaim hadiah: %w", err)
	}

	if item.Status == ClaimStatusDelivered {
		if commitErr := tx.Commit(); commitErr != nil {
			return nil, false, fmt.Errorf("gagal menyelesaikan pemeriksaan persetujuan: %w", commitErr)
		}
		return &item, true, nil
	}

	if item.Status != ClaimStatusReady {
		return nil, false, ErrClaimNotReady
	}

	now := time.Now().UTC()
	if strings.TrimSpace(item.CertificateCode) == "" {
		item.CertificateCode = generateChallengeCertCode(now)
	}
	item.CertificateURL = challengeCertURL(item.UserID)
	item.RewardNotes = defaultRewardNotes(rewardNotes)
	item.Status = ClaimStatusDelivered
	item.ApprovedAt = &now

	res, err := tx.Exec(`
		UPDATE user_challenge_rewards
		SET status = 'HADIAH_TERKIRIM',
		    certificate_code = $2,
		    certificate_url = $3,
		    reward_notes = $4,
		    approved_at = $5
		WHERE id = $1 AND status = 'SIAP_KLAIM';
	`, claimID, item.CertificateCode, item.CertificateURL, item.RewardNotes, now)
	if err != nil {
		return nil, false, fmt.Errorf("gagal menyetujui klaim hadiah: %w", err)
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return nil, false, ErrClaimNotReady
	}

	if err := tx.Commit(); err != nil {
		return nil, false, fmt.Errorf("gagal commit persetujuan klaim hadiah: %w", err)
	}

	return &item, false, nil
}

func (r *postgresRepository) GetAdventurerLevels() ([]AdventurerLevelItem, error) {
	rows, err := r.db.Query(`
		SELECT level, name, title, min_trips, min_checkpoints, min_xp, max_xp,
		       COALESCE(badge_icon, ''), COALESCE(badge_color, ''), COALESCE(perk_description, '')
		FROM adventurer_levels
		ORDER BY level ASC;
	`)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat konfigurasi level petualang: %w", err)
	}
	defer rows.Close()

	levels := make([]AdventurerLevelItem, 0, 5)
	for rows.Next() {
		var lvl AdventurerLevelItem
		if scanErr := rows.Scan(
			&lvl.Level,
			&lvl.Name,
			&lvl.Title,
			&lvl.MinTrips,
			&lvl.MinCheckpoints,
			&lvl.MinXP,
			&lvl.MaxXP,
			&lvl.BadgeIcon,
			&lvl.BadgeColor,
			&lvl.PerkDescription,
		); scanErr != nil {
			return nil, fmt.Errorf("gagal membaca baris level petualang: %w", scanErr)
		}
		levels = append(levels, lvl)
	}
	if rowsErr := rows.Err(); rowsErr != nil {
		return nil, fmt.Errorf("gagal menyelesaikan pembacaan level petualang: %w", rowsErr)
	}
	return levels, nil
}

func (r *postgresRepository) UpdateAdventurerLevel(level int, req UpdateAdventurerLevelRequest) (*AdventurerLevelItem, error) {
	var updated AdventurerLevelItem
	err := r.db.QueryRow(`
		UPDATE adventurer_levels
		SET name = COALESCE(NULLIF($2, ''), name),
		    title = COALESCE(NULLIF($3, ''), title),
		    min_trips = $4,
		    min_checkpoints = $5,
		    min_xp = $6,
		    max_xp = $7,
		    badge_icon = COALESCE(NULLIF($8, ''), badge_icon),
		    badge_color = COALESCE(NULLIF($9, ''), badge_color),
		    perk_description = COALESCE(NULLIF($10, ''), perk_description),
		    updated_at = NOW()
		WHERE level = $1
		RETURNING level, name, title, min_trips, min_checkpoints, min_xp, max_xp,
		          COALESCE(badge_icon, ''), COALESCE(badge_color, ''), COALESCE(perk_description, '');
	`,
		level,
		strings.TrimSpace(req.Name),
		strings.TrimSpace(req.Title),
		req.MinTrips,
		req.MinCheckpoints,
		req.MinXP,
		req.MaxXP,
		strings.TrimSpace(req.BadgeIcon),
		strings.TrimSpace(req.BadgeColor),
		strings.TrimSpace(req.PerkDescription),
	).Scan(
		&updated.Level,
		&updated.Name,
		&updated.Title,
		&updated.MinTrips,
		&updated.MinCheckpoints,
		&updated.MinXP,
		&updated.MaxXP,
		&updated.BadgeIcon,
		&updated.BadgeColor,
		&updated.PerkDescription,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrLevelNotFound
		}
		return nil, fmt.Errorf("gagal memperbarui level petualang %d: %w", level, err)
	}
	return &updated, nil
}

func (r *postgresRepository) GetUserXPExtras(userID string) (int, int, error) {
	var approvedXP int
	if err := r.db.QueryRow(`
		SELECT COALESCE(SUM(c.reward_points), 0)
		FROM user_challenge_rewards ucr
		INNER JOIN challenges c ON c.id = ucr.challenge_id
		WHERE ucr.user_id = $1 AND ucr.status = 'HADIAH_TERKIRIM';
	`, userID).Scan(&approvedXP); err != nil {
		return 0, 0, fmt.Errorf("gagal menghitung XP tantangan pengguna: %w", err)
	}

	var manualXP int
	if err := r.db.QueryRow(`
		SELECT COALESCE(SUM(xp_delta), 0)
		FROM user_xp_adjustments
		WHERE user_id = $1;
	`, userID).Scan(&manualXP); err != nil {
		return 0, 0, fmt.Errorf("gagal menghitung bonus XP manual pengguna: %w", err)
	}

	return approvedXP, manualXP, nil
}

func (r *postgresRepository) loadAdminProfiles(targetUserID string) ([]AdminUserProfileItem, error) {
	levels, err := r.GetAdventurerLevels()
	if err != nil {
		return nil, err
	}

	type userRow struct {
		id          string
		fullName    string
		phoneNumber string
		createdAt   time.Time
	}

	users := make([]userRow, 0)
	if err := func() error {
		var (
			rows *sql.Rows
			qErr error
		)
		if targetUserID == "" {
			rows, qErr = r.db.Query(`
				SELECT u.id,
				       COALESCE(NULLIF(TRIM(u.full_name), ''), 'Penjelajah Ranah Minang'),
				       COALESCE(u.phone_number, ''),
				       u.created_at
				FROM users u
				WHERE u.role = 'tourist'
				   OR EXISTS (SELECT 1 FROM stemp_visit sv WHERE sv.user_id = u.id)
				   OR EXISTS (SELECT 1 FROM user_challenge_rewards ucr WHERE ucr.user_id = u.id)
				   OR EXISTS (SELECT 1 FROM user_xp_adjustments uxa WHERE uxa.user_id = u.id)
				ORDER BY u.created_at DESC, u.id ASC;
			`)
		} else {
			rows, qErr = r.db.Query(`
				SELECT u.id,
				       COALESCE(NULLIF(TRIM(u.full_name), ''), 'Penjelajah Ranah Minang'),
				       COALESCE(u.phone_number, ''),
				       u.created_at
				FROM users u
				WHERE u.id = $1;
			`, targetUserID)
		}
		if qErr != nil {
			return fmt.Errorf("gagal memuat daftar profil wisatawan: %w", qErr)
		}
		defer rows.Close()

		for rows.Next() {
			var u userRow
			var createdAt sql.NullTime
			if scanErr := rows.Scan(&u.id, &u.fullName, &u.phoneNumber, &createdAt); scanErr != nil {
				return fmt.Errorf("gagal membaca baris profil pengguna: %w", scanErr)
			}
			if createdAt.Valid {
				u.createdAt = createdAt.Time
			}
			users = append(users, u)
		}
		if rowsErr := rows.Err(); rowsErr != nil {
			return fmt.Errorf("gagal menyelesaikan pembacaan profil pengguna: %w", rowsErr)
		}
		return nil
	}(); err != nil {
		return nil, err
	}

	if targetUserID != "" && len(users) == 0 {
		return nil, ErrUserNotFound
	}
	if len(users) == 0 {
		return []AdminUserProfileItem{}, nil
	}

	stampsByUser := make(map[string][]stampRecord)
	if err := func() error {
		rows, qErr := r.db.Query(`
			SELECT sv.id, sv.user_id, sv.destination_id,
			       COALESCE(d.name, sv.destination_id),
			       COALESCE(d.city_regency, ''),
			       COALESCE(p.badge_name, ''),
			       sv.checked_in_at,
			       CASE WHEN COALESCE(sv.xp_earned, 0) > 0 THEN sv.xp_earned ELSE 50 END
			FROM stemp_visit sv
			LEFT JOIN destinations d ON d.id = sv.destination_id
			LEFT JOIN passport_iconic_spots p ON p.destination_id = sv.destination_id
			WHERE ($1 = '' OR sv.user_id = $1)
			ORDER BY sv.checked_in_at ASC, sv.destination_id ASC;
		`, targetUserID)
		if qErr != nil {
			return fmt.Errorf("gagal memuat riwayat check-in GPS wisatawan: %w", qErr)
		}
		defer rows.Close()

		for rows.Next() {
			var uid string
			var st stampRecord
			var checkedAt sql.NullTime
			if scanErr := rows.Scan(&st.ID, &uid, &st.DestinationID, &st.DestinationName, &st.CityRegency, &st.BadgeTitle, &checkedAt, &st.XPEarned); scanErr != nil {
				return fmt.Errorf("gagal membaca baris stemp_visit: %w", scanErr)
			}
			st.XPEarned = normalizeStampXP(st.XPEarned)
			if checkedAt.Valid {
				st.CheckedInAt = checkedAt.Time
			} else {
				st.CheckedInAt = time.Now().UTC()
			}
			stampsByUser[uid] = append(stampsByUser[uid], st)
		}
		if rowsErr := rows.Err(); rowsErr != nil {
			return fmt.Errorf("gagal menyelesaikan pembacaan stemp_visit: %w", rowsErr)
		}
		return nil
	}(); err != nil {
		return nil, err
	}

	rewardsByUser := make(map[string][]approvedRewardRecord)
	if err := func() error {
		rows, qErr := r.db.Query(`
			SELECT ucr.id, ucr.user_id, COALESCE(c.title, ''), COALESCE(c.reward_points, 0),
			       COALESCE(ucr.reward, ''), COALESCE(ucr.reward_notes, ''),
			       COALESCE(ucr.approved_at, ucr.claimed_at, ucr.completed_at, NOW())
			FROM user_challenge_rewards ucr
			INNER JOIN challenges c ON c.id = ucr.challenge_id
			WHERE ucr.status = 'HADIAH_TERKIRIM'
			  AND ($1 = '' OR ucr.user_id = $1)
			ORDER BY ucr.approved_at DESC NULLS LAST, ucr.id DESC;
		`, targetUserID)
		if qErr != nil {
			return fmt.Errorf("gagal memuat riwayat hadiah tantangan wisatawan: %w", qErr)
		}
		defer rows.Close()

		for rows.Next() {
			var uid string
			var rw approvedRewardRecord
			if scanErr := rows.Scan(&rw.ID, &uid, &rw.ChallengeTitle, &rw.RewardPoints, &rw.RewardTitle, &rw.RewardNotes, &rw.ApprovedAt); scanErr != nil {
				return fmt.Errorf("gagal membaca baris hadiah tantangan: %w", scanErr)
			}
			rewardsByUser[uid] = append(rewardsByUser[uid], rw)
		}
		if rowsErr := rows.Err(); rowsErr != nil {
			return fmt.Errorf("gagal menyelesaikan pembacaan hadiah tantangan: %w", rowsErr)
		}
		return nil
	}(); err != nil {
		return nil, err
	}

	adjsByUser := make(map[string][]xpAdjustmentRecord)
	if err := func() error {
		rows, qErr := r.db.Query(`
			SELECT id, user_id, COALESCE(destination_id, ''), destination_name, xp_delta,
			       COALESCE(NULLIF(TRIM(source), ''), 'ADMIN_VERIFY'),
			       COALESCE(badge_title, ''), COALESCE(notes, ''), created_at
			FROM user_xp_adjustments
			WHERE ($1 = '' OR user_id = $1)
			ORDER BY created_at DESC, id DESC;
		`, targetUserID)
		if qErr != nil {
			return fmt.Errorf("gagal memuat riwayat penyesuaian XP wisatawan: %w", qErr)
		}
		defer rows.Close()

		for rows.Next() {
			var adj xpAdjustmentRecord
			if scanErr := rows.Scan(&adj.ID, &adj.UserID, &adj.DestinationID, &adj.DestinationName, &adj.XPDelta, &adj.Source, &adj.BadgeTitle, &adj.Notes, &adj.CreatedAt); scanErr != nil {
				return fmt.Errorf("gagal membaca baris penyesuaian XP: %w", scanErr)
			}
			adjsByUser[adj.UserID] = append(adjsByUser[adj.UserID], adj)
		}
		if rowsErr := rows.Err(); rowsErr != nil {
			return fmt.Errorf("gagal menyelesaikan pembacaan penyesuaian XP: %w", rowsErr)
		}
		return nil
	}(); err != nil {
		return nil, err
	}

	profiles := make([]AdminUserProfileItem, 0, len(users))
	for _, u := range users {
		profiles = append(profiles, assembleAdminUserProfile(profileAssemblyInput{
			UserID:           u.id,
			FullName:         u.fullName,
			PhoneNumber:      u.phoneNumber,
			FallbackActiveAt: u.createdAt,
			Stamps:           stampsByUser[u.id],
			ApprovedRewards:  rewardsByUser[u.id],
			Adjustments:      adjsByUser[u.id],
		}, levels))
	}

	sort.Slice(profiles, func(i, j int) bool {
		if profiles[i].TotalXP != profiles[j].TotalXP {
			return profiles[i].TotalXP > profiles[j].TotalXP
		}
		if profiles[i].LastActiveAt != profiles[j].LastActiveAt {
			return profiles[i].LastActiveAt > profiles[j].LastActiveAt
		}
		return profiles[i].UserID < profiles[j].UserID
	})
	return profiles, nil
}

func (r *postgresRepository) ListAdminProfiles() ([]AdminUserProfileItem, error) {
	return r.loadAdminProfiles("")
}

func (r *postgresRepository) VerifyUserXP(userID, verifiedBy string, req VerifyUserXPRequest) (*AdminUserProfileItem, error) {
	var exists int
	if err := r.db.QueryRow(`SELECT 1 FROM users WHERE id = $1;`, userID).Scan(&exists); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrUserNotFound
		}
		return nil, fmt.Errorf("gagal memverifikasi pengguna di database: %w", err)
	}

	now := time.Now().UTC()
	adjID := generateXPAdjustmentID(now)
	actor := strings.TrimSpace(verifiedBy)
	if actor == "" {
		actor = "admin"
	}

	if _, err := r.db.Exec(`
		INSERT INTO user_xp_adjustments (
			id, user_id, destination_id, destination_name, xp_delta,
			source, badge_title, notes, verified_by, created_at
		) VALUES ($1, $2, $3, $4, $5, 'ADMIN_VERIFY', $6, $7, $8, $9);
	`,
		adjID,
		userID,
		strings.TrimSpace(req.DestinationID),
		strings.TrimSpace(req.DestinationName),
		req.XPDelta,
		strings.TrimSpace(req.BadgeTitle),
		strings.TrimSpace(req.Notes),
		actor,
		now,
	); err != nil {
		return nil, fmt.Errorf("gagal menyimpan verifikasi XP manual: %w", err)
	}

	profiles, err := r.loadAdminProfiles(userID)
	if err != nil {
		return nil, err
	}
	if len(profiles) == 0 {
		return nil, ErrUserNotFound
	}
	return &profiles[0], nil
}

func (r *postgresRepository) AwardPointCreatorXP(userID, destinationID, destinationName string, xpDelta int) (bool, error) {
	uid := strings.TrimSpace(userID)
	destID := strings.TrimSpace(destinationID)
	if uid == "" || destID == "" || xpDelta <= 0 {
		return false, nil
	}

	var exists int
	if err := r.db.QueryRow(`SELECT 1 FROM users WHERE id = $1;`, uid).Scan(&exists); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, nil
		}
		return false, fmt.Errorf("gagal memverifikasi pengguna untuk bonus pembuat titik: %w", err)
	}

	destName := strings.TrimSpace(destinationName)
	if destName == "" {
		destName = "Destinasi Sumatera Barat"
	}
	now := time.Now().UTC()
	adjID := generateXPAdjustmentID(now)
	notes := fmt.Sprintf("Bonus Pembuat Titik: %s (+%d XP).", destName, xpDelta)

	res, err := r.db.Exec(`
		INSERT INTO user_xp_adjustments (
			id, user_id, destination_id, destination_name, xp_delta,
			source, badge_title, notes, verified_by, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, 'system', $9)
		ON CONFLICT (user_id, destination_id)
		WHERE source = 'POINT_CREATOR' AND destination_id <> ''
		DO NOTHING;
	`,
		adjID,
		uid,
		destID,
		destName,
		xpDelta,
		SourcePointCreator,
		"Pembuat Titik Destinasi",
		notes,
		now,
	)
	if err != nil {
		return false, fmt.Errorf("gagal menyimpan bonus XP pembuat titik: %w", err)
	}
	affected, _ := res.RowsAffected()
	return affected > 0, nil
}

func (r *postgresRepository) ListShareTemplates() ([]PostingShareTemplateItem, error) {
	rows, err := r.db.Query(`
		SELECT id, template_name, watermark_text, qr_download_url,
		       COALESCE(background_banner_url, ''), COALESCE(badge_placeholder_text, ''),
		       COALESCE(preview_mode, 'transparent_sticker')
		FROM posting_share_templates
		ORDER BY CASE WHEN id = 'tpl-transparent' THEN 0 WHEN id = 'tpl-fullcard' THEN 1 ELSE 2 END, id ASC;
	`)
	if err != nil {
		return nil, fmt.Errorf("gagal memuat template share Jejak WISGO: %w", err)
	}
	defer rows.Close()

	templates := make([]PostingShareTemplateItem, 0, 2)
	for rows.Next() {
		var tpl PostingShareTemplateItem
		if scanErr := rows.Scan(
			&tpl.ID,
			&tpl.TemplateName,
			&tpl.WatermarkText,
			&tpl.QRDownloadURL,
			&tpl.BackgroundBannerURL,
			&tpl.BadgePlaceholderText,
			&tpl.PreviewMode,
		); scanErr != nil {
			return nil, fmt.Errorf("gagal membaca baris template share: %w", scanErr)
		}
		tpl.QRImageURL = buildQRImageURL(tpl.QRDownloadURL)
		templates = append(templates, tpl)
	}
	if rowsErr := rows.Err(); rowsErr != nil {
		return nil, fmt.Errorf("gagal menyelesaikan pembacaan template share: %w", rowsErr)
	}
	return templates, nil
}

func (r *postgresRepository) UpdateShareTemplate(id string, req UpdateShareTemplateRequest) (*PostingShareTemplateItem, error) {
	var updated PostingShareTemplateItem
	err := r.db.QueryRow(`
		UPDATE posting_share_templates
		SET template_name = COALESCE(NULLIF($2, ''), template_name),
		    watermark_text = $3,
		    qr_download_url = $4,
		    background_banner_url = COALESCE(NULLIF($5, ''), background_banner_url),
		    badge_placeholder_text = COALESCE(NULLIF($6, ''), badge_placeholder_text),
		    updated_at = NOW()
		WHERE id = $1
		RETURNING id, template_name, watermark_text, qr_download_url,
		          COALESCE(background_banner_url, ''), COALESCE(badge_placeholder_text, ''),
		          COALESCE(preview_mode, 'transparent_sticker');
	`,
		id,
		strings.TrimSpace(req.TemplateName),
		strings.TrimSpace(req.WatermarkText),
		strings.TrimSpace(req.QRDownloadURL),
		strings.TrimSpace(req.BackgroundBannerURL),
		strings.TrimSpace(req.BadgePlaceholderText),
	).Scan(
		&updated.ID,
		&updated.TemplateName,
		&updated.WatermarkText,
		&updated.QRDownloadURL,
		&updated.BackgroundBannerURL,
		&updated.BadgePlaceholderText,
		&updated.PreviewMode,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrShareTemplateNotFound
		}
		return nil, fmt.Errorf("gagal memperbarui template share '%s': %w", id, err)
	}
	updated.QRImageURL = buildQRImageURL(updated.QRDownloadURL)
	return &updated, nil
}

// GetUserTrips mengambil riwayat Jejak WISGO nyata milik wisatawan dari stemp_visit & user_xp_adjustments
// melalui query JOIN batch (anti-N+1, tanpa migrasi skema baru).
func (r *postgresRepository) GetUserTrips(userID string) ([]GamificationTripItem, int, error) {
	type stampedTrip struct {
		item GamificationTripItem
		ts   time.Time
	}

	entries := make([]stampedTrip, 0)

	// 1. Riwayat Check-In GPS nyata (stemp_visit LEFT JOIN destinations & passport_iconic_spots)
	rows, err := r.db.Query(`
		SELECT sv.id, sv.destination_id,
		       COALESCE(d.name, sv.destination_id),
		       COALESCE(NULLIF(TRIM(d.city_regency), ''), 'Sumatera Barat'),
		       COALESCE(NULLIF(TRIM(d.category), ''), 'Alam & Geopark'),
		       COALESCE(d.cover_image, ''),
		       COALESCE(NULLIF(TRIM(p.badge_name), ''), 'Penjelajah Nagari'),
		       sv.checked_in_at,
		       CASE WHEN COALESCE(sv.xp_earned, 0) > 0 THEN sv.xp_earned ELSE 50 END
		FROM stemp_visit sv
		LEFT JOIN destinations d ON d.id = sv.destination_id
		LEFT JOIN passport_iconic_spots p ON p.destination_id = sv.destination_id
		WHERE sv.user_id = $1
		ORDER BY sv.checked_in_at DESC, sv.destination_id ASC;
	`, userID)
	if err != nil {
		return nil, 20, fmt.Errorf("gagal memuat riwayat Jejak WISGO (stemp_visit): %w", err)
	}
	for rows.Next() {
		var (
			id, destID, destName, city, cat, cover, badge string
			checkedAt                                     sql.NullTime
			xpEarned                                      int
		)
		if scanErr := rows.Scan(&id, &destID, &destName, &city, &cat, &cover, &badge, &checkedAt, &xpEarned); scanErr != nil {
			rows.Close()
			return nil, 20, fmt.Errorf("gagal membaca baris Jejak WISGO: %w", scanErr)
		}
		ts := time.Now().UTC()
		if checkedAt.Valid {
			ts = checkedAt.Time.UTC()
		}
		entries = append(entries, stampedTrip{
			ts: ts,
			item: GamificationTripItem{
				ID:              id,
				DestinationID:   destID,
				DestinationName: destName,
				CityRegency:     city,
				Category:        cat,
				VisitedAt:       ts.Format(time.RFC3339),
				CoverImage:      cover,
				Source:          "GPS_CHECKIN",
				StoryNotes:      fmt.Sprintf("Check-in GPS terverifikasi di %s (%s).", destName, city),
				BadgeTitle:      badge,
				XPEarned:        normalizeStampXP(xpEarned),
			},
		})
	}
	if rowsErr := rows.Err(); rowsErr != nil {
		rows.Close()
		return nil, 20, fmt.Errorf("gagal menyelesaikan pembacaan stemp_visit: %w", rowsErr)
	}
	rows.Close()

	// 2. Riwayat verifikasi jejak manual admin (user_xp_adjustments LEFT JOIN destinations)
	adjRows, adjErr := r.db.Query(`
		SELECT a.id, COALESCE(a.destination_id, ''),
		       COALESCE(NULLIF(TRIM(a.destination_name), ''), COALESCE(d.name, 'Destinasi Sumatera Barat')),
		       COALESCE(NULLIF(TRIM(d.city_regency), ''), 'Sumatera Barat'),
		       COALESCE(NULLIF(TRIM(d.category), ''), 'Wisata Sumbar'),
		       COALESCE(d.cover_image, ''),
		       COALESCE(NULLIF(TRIM(a.source), ''), 'ADMIN_VERIFY'),
		       COALESCE(NULLIF(TRIM(a.badge_title), ''), 'Penjelajah Terverifikasi'),
		       COALESCE(a.notes, ''),
		       a.xp_delta,
		       a.created_at
		FROM user_xp_adjustments a
		LEFT JOIN destinations d ON d.id = a.destination_id
		WHERE a.user_id = $1
		ORDER BY a.created_at DESC, a.id DESC;
	`, userID)
	if adjErr == nil {
		for adjRows.Next() {
			var (
				id, destID, destName, city, cat, cover, src, badge, notes string
				xpDelta                                                   int
				createdAt                                                 sql.NullTime
			)
			if scanErr := adjRows.Scan(&id, &destID, &destName, &city, &cat, &cover, &src, &badge, &notes, &xpDelta, &createdAt); scanErr != nil {
				continue
			}
			ts := time.Now().UTC()
			if createdAt.Valid {
				ts = createdAt.Time.UTC()
			}
			if strings.TrimSpace(notes) == "" {
				notes = fmt.Sprintf("Kunjungan terverifikasi admin di %s (+%d XP).", destName, xpDelta)
			}
			entries = append(entries, stampedTrip{
				ts: ts,
				item: GamificationTripItem{
					ID:              id,
					DestinationID:   destID,
					DestinationName: destName,
					CityRegency:     city,
					Category:        cat,
					VisitedAt:       ts.Format(time.RFC3339),
					CoverImage:      cover,
					Source:          src,
					StoryNotes:      notes,
					BadgeTitle:      badge,
					XPEarned:        xpDelta,
				},
			})
		}
		adjRows.Close()
	}

	sort.Slice(entries, func(i, j int) bool {
		if !entries[i].ts.Equal(entries[j].ts) {
			return entries[i].ts.After(entries[j].ts)
		}
		return entries[i].item.ID < entries[j].item.ID
	})

	trips := make([]GamificationTripItem, len(entries))
	for i := range entries {
		trips[i] = entries[i].item
	}

	totalDest := 20
	var count int
	if cntErr := r.db.QueryRow(`SELECT COUNT(*) FROM destinations WHERE COALESCE(verification_status, 'verified') = 'verified';`).Scan(&count); cntErr == nil && count > 0 {
		totalDest = count
	}

	return trips, totalDest, nil
}
