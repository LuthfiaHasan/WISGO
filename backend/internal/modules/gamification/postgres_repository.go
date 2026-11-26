package gamification

import (
	"database/sql"
	"errors"
	"fmt"
	"log"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db            *sql.DB
	fallbackSpots []models.IconicSpotItem
}

// NewPostgresRepository membuat instance repository berbasis PostgreSQL (Supabase)
func NewPostgresRepository(db *sql.DB) Repository {
	repo := &postgresRepository{
		db:            db,
		fallbackSpots: defaultIconicSpots(),
	}
	repo.ensureTables()
	return repo
}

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
					is_active BOOLEAN NOT NULL DEFAULT TRUE,
					updated_by VARCHAR(64) NOT NULL DEFAULT 'admin',
					updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
				);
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
			`,
		},
		{
			label: "tabel posting_share_templates",
			query: `
				CREATE TABLE IF NOT EXISTS posting_share_templates (
					id VARCHAR(64) PRIMARY KEY,
					template_name VARCHAR(160) NOT NULL,
					watermark_text VARCHAR(200) NOT NULL,
					qr_download_url TEXT NOT NULL,
					background_banner_url TEXT NOT NULL DEFAULT '',
					badge_placeholder_text VARCHAR(160) NOT NULL DEFAULT '',
					preview_mode VARCHAR(40) NOT NULL DEFAULT 'transparent_sticker',
					updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
				);
				INSERT INTO posting_share_templates (id, template_name, watermark_text, qr_download_url, background_banner_url, badge_placeholder_text, preview_mode)
				VALUES
					('tpl-transparent', 'Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)', 'Dijelajahi bersama WISGO', 'https://wisgo.sumbarprov.go.id/download', 'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1000&q=80', 'Stiker Tipografi 3-Blok Transparan + QR Unduh WISGO', 'transparent_sticker'),
					('tpl-fullcard', 'Jejak WISGO — Kartu Penuh (Full Card Feed Komunitas)', 'Dijelajahi bersama WISGO', 'https://wisgo.sumbarprov.go.id/download', 'https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=1000&q=80', 'Kartu Foto Destinasi + Lencana Paspor Digital Sumbar', 'full_card')
				ON CONFLICT (id) DO NOTHING;
			`,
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

	var count int
	if scanErr := r.db.QueryRow(`SELECT COUNT(*) FROM passport_iconic_spots WHERE is_active = TRUE;`).Scan(&count); scanErr == nil && count == 0 {
		for idx, s := range r.fallbackSpots {
			_, _ = r.db.Exec(`
				INSERT INTO passport_iconic_spots (destination_id, badge_name, sort_order, is_active, updated_by)
				SELECT d.id, $2, $3, TRUE, 'system_seed'
				FROM destinations d
				WHERE d.id = $1
				ON CONFLICT (destination_id) DO NOTHING;
			`, s.ID, s.BadgeName, idx+1)
		}
	}
}

func (r *postgresRepository) GetIconicSpots() []models.IconicSpotItem {
	rows, err := r.db.Query(`
		SELECT d.id, d.name, COALESCE(d.city_regency, ''), d.latitude, d.longitude, p.badge_name, COALESCE(d.qr_placard_code, '')
		FROM passport_iconic_spots p
		INNER JOIN destinations d ON d.id = p.destination_id
		WHERE p.is_active = TRUE
		ORDER BY p.sort_order ASC, d.id ASC;
	`)
	if err != nil {
		log.Printf("[Gamification WARN] GetIconicSpots fallback ke default: %v", err)
		out := make([]models.IconicSpotItem, len(r.fallbackSpots))
		copy(out, r.fallbackSpots)
		return out
	}
	defer rows.Close()

	spots := make([]models.IconicSpotItem, 0, 10)
	for rows.Next() {
		var s models.IconicSpotItem
		if scanErr := rows.Scan(&s.ID, &s.Name, &s.Regency, &s.Latitude, &s.Longitude, &s.BadgeName, &s.QRPlacardCode); scanErr == nil {
			spots = append(spots, s)
		}
	}
	if len(spots) == 0 {
		out := make([]models.IconicSpotItem, len(r.fallbackSpots))
		copy(out, r.fallbackSpots)
		return out
	}
	return spots
}

func (r *postgresRepository) GetSpotByID(id string) (*models.IconicSpotItem, bool) {
	trimmed := strings.TrimSpace(id)
	normID := normalizeSpotLookupID(trimmed)
	spots := r.GetIconicSpots()
	for i := range spots {
		if strings.ToLower(spots[i].ID) == normID ||
			(spots[i].QRPlacardCode != "" && strings.EqualFold(spots[i].QRPlacardCode, trimmed)) ||
			strings.EqualFold(spots[i].Name, trimmed) {
			spot := spots[i]
			return &spot, true
		}
	}
	return nil, false
}

func (r *postgresRepository) SetIconicSpots(spots []AdminIconicSpotInput, updatedBy string) ([]models.IconicSpotItem, error) {
	if len(spots) == 0 {
		return nil, fmt.Errorf("minimal 1 destinasi ikonik harus dipilih")
	}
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

	seen := make(map[string]struct{}, len(spots))
	for i, in := range spots {
		destID := normalizeSpotLookupID(in.DestinationID)
		if destID == "" {
			return nil, fmt.Errorf("destination_id wajib diisi")
		}
		if _, dup := seen[destID]; dup {
			continue
		}
		seen[destID] = struct{}{}

		var destName string
		if err := tx.QueryRow(`SELECT name FROM destinations WHERE id = $1;`, destID).Scan(&destName); err != nil {
			if errors.Is(err, sql.ErrNoRows) {
				return nil, fmt.Errorf("destinasi '%s' tidak ditemukan di tabel destinations", in.DestinationID)
			}
			return nil, fmt.Errorf("gagal memverifikasi destinasi '%s': %w", in.DestinationID, err)
		}

		badge := strings.TrimSpace(in.BadgeName)
		if badge == "" {
			badge = fmt.Sprintf("Lencana %s", destName)
		}
		sortOrder := in.SortOrder
		if sortOrder <= 0 {
			sortOrder = i + 1
		}

		_, err := tx.Exec(`
			INSERT INTO passport_iconic_spots (destination_id, badge_name, sort_order, is_active, updated_by, updated_at)
			VALUES ($1, $2, $3, TRUE, $4, NOW())
			ON CONFLICT (destination_id) DO UPDATE SET
				badge_name = EXCLUDED.badge_name,
				sort_order = EXCLUDED.sort_order,
				is_active = TRUE,
				updated_by = EXCLUDED.updated_by,
				updated_at = NOW();
		`, destID, badge, sortOrder, actor)
		if err != nil {
			return nil, fmt.Errorf("gagal menyimpan destinasi ikonik '%s': %w", destID, err)
		}
	}

	if err := tx.Commit(); err != nil {
		return nil, fmt.Errorf("gagal commit destinasi ikonik: %w", err)
	}

	return r.GetIconicSpots(), nil
}

func (r *postgresRepository) AddPassportStamp(userID, spotID string, t time.Time) (bool, error) {
	// Verifikasi user benar-benar terdaftar di tabel users (tanpa auto-insert akun fiktif)
	var exists int
	if err := r.db.QueryRow(`SELECT 1 FROM users WHERE id = $1;`, userID).Scan(&exists); err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, fmt.Errorf("pengguna '%s' tidak ditemukan, silakan login terlebih dahulu", userID)
		}
		return false, fmt.Errorf("gagal memverifikasi akun pengguna di database: %w", err)
	}

	passID := fmt.Sprintf("pass-%d", time.Now().UnixNano())
	var insertedID string
	err := r.db.QueryRow(`
		INSERT INTO stemp_visit (id, user_id, destination_id, checked_in_at, is_gps_valid)
		VALUES ($1, $2, $3, $4, TRUE)
		ON CONFLICT (user_id, destination_id) DO NOTHING
		RETURNING id;
	`, passID, userID, spotID, t).Scan(&insertedID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return false, nil
		}
		return false, fmt.Errorf("gagal menyimpan stempel kunjungan ke database: %w", err)
	}

	return true, nil
}

func (r *postgresRepository) GetUserPassportStamps(userID string) map[string]time.Time {
	result := make(map[string]time.Time)
	rows, err := r.db.Query(`
		SELECT destination_id, checked_in_at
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
		if scanErr := rows.Scan(&spotID, &checkIn); scanErr == nil {
			result[spotID] = checkIn
		}
	}
	return result
}

func (r *postgresRepository) SaveCertificate(userID string, cert CertificateResponse) error {
	_, err := r.db.Exec(`
		INSERT INTO governor_certificates (
			user_id, certificate_id, recipient_name, total_spots_visited,
			signatory_title, signatory_name, verification_url, qr_code_url, pdf_download_url, issued_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10)
		ON CONFLICT (user_id) DO NOTHING;
	`, userID, cert.CertificateID, cert.RecipientName, cert.TotalSpotsVisited,
		cert.SignatoryTitle, cert.SignatoryName, cert.VerificationURL,
		cert.QRCodeURL, cert.PDFDownloadURL, cert.IssuedAt)
	if err != nil {
		return fmt.Errorf("gagal menyimpan sertifikat gubernur: %w", err)
	}
	return nil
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
	if required == 0 {
		required = 10
	}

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
