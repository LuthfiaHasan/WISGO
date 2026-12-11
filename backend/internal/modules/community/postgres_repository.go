package community

import (
	"database/sql"
	"encoding/json"
	"errors"
	"log"
	"os"
	"sort"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/lib/pq"
)

type postgresRepository struct {
	db *sql.DB
}

// NewPostgresRepository membuat instance repository komunitas berbasis PostgreSQL (Supabase)
func NewPostgresRepository(db *sql.DB) Repository {
	// Runtime DDL hanya dieksekusi bila ALLOW_RUNTIME_DDL=true (dev legacy);
	// di produksi skema dikelola via cmd/migrate agar role DB least-privilege bekerja aman.
	if db != nil && strings.EqualFold(strings.TrimSpace(os.Getenv("ALLOW_RUNTIME_DDL")), "true") {
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS destination_id VARCHAR(100) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS quota_max INTEGER NOT NULL DEFAULT 0;`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS category VARCHAR(100) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_name VARCHAR(200) NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_address TEXT NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_lat DOUBLE PRECISION NOT NULL DEFAULT 0;`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_lng DOUBLE PRECISION NOT NULL DEFAULT 0;`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS google_maps_url TEXT NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS duration VARCHAR(80) NOT NULL DEFAULT '1 Hari (Day Trip)';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS difficulty_level VARCHAR(20) NOT NULL DEFAULT 'Medium';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS cover_url TEXT NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS includes JSONB NOT NULL DEFAULT '[]'::jsonb;`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS excludes JSONB NOT NULL DEFAULT '[]'::jsonb;`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS offline_rules JSONB NOT NULL DEFAULT '[]'::jsonb;`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS verification_status VARCHAR(30) NOT NULL DEFAULT 'APPROVED';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS admin_rejection_reason TEXT NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS host_name VARCHAR(150) NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS host_social_media VARCHAR(120) NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS host_experience TEXT NOT NULL DEFAULT '';`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_organizer_kyc (
				user_id VARCHAR(100) PRIMARY KEY,
				full_name VARCHAR(150) NOT NULL DEFAULT '',
				phone_wa VARCHAR(30) NOT NULL DEFAULT '',
				social_media VARCHAR(120) NOT NULL DEFAULT '',
				experience_years TEXT NOT NULL DEFAULT '',
				license_number VARCHAR(120) NOT NULL DEFAULT '',
				ktp_photo_url TEXT NOT NULL DEFAULT '',
				license_photo_url TEXT NOT NULL DEFAULT '',
				kyc_status VARCHAR(30) NOT NULL DEFAULT 'PENDING_ADMIN',
				rejection_reason TEXT NOT NULL DEFAULT '',
				verified_by VARCHAR(100) NOT NULL DEFAULT '',
				verified_at TIMESTAMPTZ,
				created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
				updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_participants (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				user_id VARCHAR(100) NOT NULL,
				full_name VARCHAR(150) DEFAULT '',
				phone_number VARCHAR(30) DEFAULT '',
				emergency_contact VARCHAR(50) DEFAULT '',
				special_notes TEXT DEFAULT '',
				joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				UNIQUE(trip_id, user_id)
			);
		`)
		_, _ = db.Exec(`ALTER TABLE open_trip_participants ADD COLUMN IF NOT EXISTS emergency_contact VARCHAR(120) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trip_participants ADD COLUMN IF NOT EXISTS special_notes TEXT DEFAULT '';`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_participants_trip_id ON open_trip_participants (trip_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_rundowns (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				sort_order INT NOT NULL DEFAULT 0,
				time_slot VARCHAR(50) NOT NULL,
				activity TEXT NOT NULL,
				location VARCHAR(255) DEFAULT '',
				notes TEXT DEFAULT '',
				status VARCHAR(50) DEFAULT 'Akan Datang',
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_rundowns_trip_order ON open_trip_rundowns (trip_id, sort_order);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_rundown_proposals (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				proposer_id VARCHAR(100) NOT NULL,
				proposer_name VARCHAR(150) DEFAULT '',
				time_slot VARCHAR(50) NOT NULL,
				activity TEXT NOT NULL,
				location VARCHAR(255) DEFAULT '',
				notes TEXT DEFAULT '',
				status VARCHAR(30) DEFAULT 'PENDING',
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				reviewed_at TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_rundown_proposals_trip_id ON open_trip_rundown_proposals (trip_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_payments (
				id VARCHAR(100) PRIMARY KEY,
				booking_code VARCHAR(50) UNIQUE NOT NULL,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				user_id VARCHAR(100) NOT NULL,
				full_name VARCHAR(150) DEFAULT '',
				phone_number VARCHAR(30) DEFAULT '',
				emergency_contact VARCHAR(50) DEFAULT '',
				special_notes TEXT DEFAULT '',
				seats INT NOT NULL DEFAULT 1,
				amount DOUBLE PRECISION NOT NULL,
				payment_method VARCHAR(30) NOT NULL DEFAULT 'QRIS',
				status VARCHAR(30) NOT NULL DEFAULT 'PENDING_PAYMENT',
				qr_ticket_code VARCHAR(120) DEFAULT '',
				paid_at TIMESTAMP,
				redeemed_at TIMESTAMP,
				refunded_at TIMESTAMP,
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		// Pengaman skema terhadap potensi konflik 2 migrasi 000006_* (trip_chat vs payments)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS phone_number VARCHAR(30) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS emergency_contact VARCHAR(120) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS special_notes TEXT DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS seats INT NOT NULL DEFAULT 1;`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS amount DOUBLE PRECISION NOT NULL DEFAULT 0;`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS status VARCHAR(30) NOT NULL DEFAULT 'PENDING_PAYMENT';`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS qr_ticket_code VARCHAR(120) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS redeemed_at TIMESTAMP;`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS refunded_at TIMESTAMP;`)
		_, _ = db.Exec(`ALTER TABLE open_trip_payments ADD COLUMN IF NOT EXISTS created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP;`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_payments_trip_id ON open_trip_payments(trip_id);`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_payments_user_id ON open_trip_payments(user_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_arrival_reports (
				trip_id VARCHAR(100) PRIMARY KEY REFERENCES open_trips(id) ON DELETE CASCADE,
				host_user_id VARCHAR(100) NOT NULL,
				latitude DOUBLE PRECISION NOT NULL,
				longitude DOUBLE PRECISION NOT NULL,
				distance_meters DOUBLE PRECISION NOT NULL DEFAULT 0,
				notes TEXT NOT NULL DEFAULT '',
				photo_url TEXT DEFAULT '',
				status VARCHAR(40) NOT NULL DEFAULT 'PENDING_PARTICIPANT_CONFIRM',
				confirmed_by_user_id VARCHAR(100) DEFAULT '',
				confirmed_by_name VARCHAR(150) DEFAULT '',
				released_amount DOUBLE PRECISION NOT NULL DEFAULT 0,
				released_count INT NOT NULL DEFAULT 0,
				reported_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				confirmed_at TIMESTAMP
			);
		`)
		_, _ = db.Exec(`
			INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order) VALUES
				('cat_rdy_transportasi', 'transportasi', 'Transportasi', 'trip_readiness', 'Armada, driver, bahan bakar, dan koordinasi titik kumpul', '#1565C0', 1),
				('cat_rdy_perizinan', 'perizinan', 'Perizinan', 'trip_readiness', 'Tiket masuk resmi Perda, izin Pokdarwis, dan administrasi', '#6A1B9A', 2),
				('cat_rdy_akomodasi', 'akomodasi', 'Akomodasi', 'trip_readiness', 'Homestay, tenda, basecamp, dan fasilitas istirahat', '#2E7D32', 3),
				('cat_rdy_logistik', 'logistik', 'Logistik', 'trip_readiness', 'Konsumsi, air minum, perlengkapan rombongan, dan P3K umum', '#EF6C00', 4),
				('cat_rdy_keamanan', 'keamanan', 'Keamanan', 'trip_readiness', 'Cek cuaca BMKG, briefing keselamatan, dan kontak darurat', '#C62828', 5)
			ON CONFLICT DO NOTHING;
		`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_readiness_items (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				sort_order INT NOT NULL DEFAULT 0,
				title VARCHAR(200) NOT NULL,
				description TEXT DEFAULT '',
				category_id VARCHAR(64) REFERENCES categories(id) ON DELETE SET NULL,
				category VARCHAR(100) NOT NULL DEFAULT 'Logistik',
				is_done BOOLEAN NOT NULL DEFAULT FALSE,
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`ALTER TABLE open_trip_readiness_items ADD COLUMN IF NOT EXISTS category_id VARCHAR(64) REFERENCES categories(id) ON DELETE SET NULL;`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_readiness_trip_order ON open_trip_readiness_items (trip_id, sort_order);`)
		_, _ = db.Exec(`
			INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order) VALUES
				('cat_pck_pakaian', 'pakaian-alas-kaki', 'Pakaian & Alas Kaki', 'trip_packing', 'Jaket, pakaian ganti, sepatu trekking, dan sandal gunung', '#1565C0', 1),
				('cat_pck_kesehatan', 'kesehatan-p3k', 'Kesehatan & P3K', 'trip_packing', 'Obat pribadi, sunscreen, minyak kayu putih, dan P3K pribadi', '#C62828', 2),
				('cat_pck_elektronik', 'elektronik-gadget', 'Elektronik & Gadget', 'trip_packing', 'Powerbank, kabel charger, senter/headlamp, dan kamera', '#6A1B9A', 3),
				('cat_pck_dokumen', 'dokumen-ibadah', 'Dokumen & Ibadah', 'trip_packing', 'e-KTP, perlengkapan ibadah, tumbler, dan kantong sampah pribadi', '#2E7D32', 4),
				('cat_pck_lainnya', 'lainnya', 'Lainnya', 'trip_packing', 'Perlengkapan tambahan lain yang direkomendasikan Host', '#546E7A', 5)
			ON CONFLICT DO NOTHING;
		`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_packing_items (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				sort_order INT NOT NULL DEFAULT 0,
				item_name VARCHAR(200) NOT NULL,
				category_id VARCHAR(64) REFERENCES categories(id) ON DELETE SET NULL,
				category VARCHAR(100) NOT NULL DEFAULT 'Lainnya',
				notes TEXT DEFAULT '',
				is_required BOOLEAN NOT NULL DEFAULT TRUE,
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_packing_items_trip_order ON open_trip_packing_items (trip_id, sort_order);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_packing_checks (
				item_id VARCHAR(100) NOT NULL REFERENCES open_trip_packing_items(id) ON DELETE CASCADE,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				user_id VARCHAR(100) NOT NULL,
				is_packed BOOLEAN NOT NULL DEFAULT FALSE,
				checked_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				PRIMARY KEY (item_id, user_id)
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_packing_checks_trip_user ON open_trip_packing_checks (trip_id, user_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_packing_confirmations (
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				user_id VARCHAR(100) NOT NULL,
				full_name VARCHAR(150) DEFAULT '',
				status VARCHAR(30) NOT NULL DEFAULT 'CONFIRMED',
				disclaimer_text TEXT NOT NULL DEFAULT '',
				confirmed_at TIMESTAMP,
				updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				PRIMARY KEY (trip_id, user_id)
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_packing_confirmations_trip ON open_trip_packing_confirmations (trip_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_organizer_reviews (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				organizer_user_id VARCHAR(100) NOT NULL,
				reviewer_user_id VARCHAR(100) NOT NULL,
				reviewer_name VARCHAR(150) NOT NULL DEFAULT '',
				rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
				comment TEXT NOT NULL DEFAULT '',
				tags JSONB NOT NULL DEFAULT '[]'::jsonb,
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				UNIQUE (trip_id, reviewer_user_id)
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_org_reviews_organizer ON open_trip_organizer_reviews (organizer_user_id, created_at DESC);`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_org_reviews_reviewer ON open_trip_organizer_reviews (reviewer_user_id);`)
		migrateLegacyBase64TripCovers(db)
	}
	return &postgresRepository{db: db}
}

func migrateLegacyBase64TripCovers(db *sql.DB) {
	if db == nil {
		return
	}
	rows, err := db.Query(`SELECT id, COALESCE(destination_id, ''), cover_url FROM open_trips WHERE cover_url LIKE 'data:image/%' LIMIT 100;`)
	if err != nil {
		return
	}
	type legacyTripCover struct {
		id     string
		destID string
		raw    string
	}
	var pending []legacyTripCover
	for rows.Next() {
		var id, destID, raw string
		if scanErr := rows.Scan(&id, &destID, &raw); scanErr == nil {
			pending = append(pending, legacyTripCover{id: id, destID: strings.TrimSpace(destID), raw: raw})
		}
	}
	rows.Close()

	for _, item := range pending {
		var targetURL string
		if item.destID != "" {
			var destCover string
			if qErr := db.QueryRow(`SELECT COALESCE(cover_image, '') FROM destinations WHERE id = $1 LIMIT 1;`, item.destID).Scan(&destCover); qErr == nil {
				destCover = strings.TrimSpace(destCover)
				if destCover != "" && !strings.HasPrefix(strings.ToLower(destCover), "data:image/") {
					targetURL = destCover
				}
			}
		}
		if targetURL == "" {
			extURL, convErr := common.ExternalizePhotoDataURI("open-trips", item.raw)
			if convErr != nil || extURL == "" || extURL == item.raw {
				continue
			}
			targetURL = extURL
		}
		if _, upErr := db.Exec(`UPDATE open_trips SET cover_url = $1 WHERE id = $2;`, targetURL, item.id); upErr == nil {
			log.Printf("[community] Migrated legacy base64 cover_url for open_trip %s -> %s", item.id, targetURL)
		}
	}
}

func (r *postgresRepository) SaveCommunityPlace(p models.CommunityPlace) error {
	now := time.Now()
	if p.CreatedAt.IsZero() {
		p.CreatedAt = now
	}

	// Pastikan user ada di tabel users
	_, _ = r.db.Exec(`
		INSERT INTO users (id, phone_number, full_name, role, created_at)
		VALUES ($1, '628120000000', 'Kontributor Komunitas', 'tourist', NOW())
		ON CONFLICT (id) DO NOTHING;
	`, p.UserID)

	// Resolve category_id secara dinamis dari tabel master categories (module_type = 'destination')
	categoryID := ""
	destCats, _ := r.ListCategoriesByModule("destination")
	rawCat := strings.TrimSpace(p.Category)
	lowerCat := strings.ToLower(rawCat)
	for _, c := range destCats {
		if rawCat != "" && (strings.EqualFold(c.ID, rawCat) || strings.EqualFold(c.Name, rawCat) || strings.EqualFold(c.Slug, rawCat)) {
			categoryID = c.ID
			break
		}
	}
	if categoryID == "" && lowerCat != "" {
		for _, c := range destCats {
			if strings.Contains(strings.ToLower(c.Name), lowerCat) {
				categoryID = c.ID
				break
			}
		}
	}
	if categoryID == "" && len(destCats) > 0 {
		categoryID = destCats[0].ID
	}
	if categoryID == "" {
		categoryID = "cat-alam-geopark"
	}

	// Migrated to v2: new_tour
	_, err := r.db.Exec(`
		INSERT INTO new_tour (
			id, user_id, name, category_id, city_regency, description,
			latitude, longitude, tips_menjaga, is_sensitive, status, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
		ON CONFLICT (id) DO UPDATE SET
			name = EXCLUDED.name, description = EXCLUDED.description;
	`, p.ID, p.UserID, p.Name, categoryID, p.CityRegency, p.Description,
		p.Latitude, p.Longitude, p.TipsMenjaga, p.IsSensitive, p.Status, p.CreatedAt)

	return err
}

func (r *postgresRepository) GetCommunityPlaces() []models.CommunityPlace {
	// Migrated to v2: new_tour with categories join
	query := `
		SELECT n.id, n.user_id, n.name, COALESCE(c.name, 'Alam & Geopark'), n.city_regency, COALESCE(n.description, ''),
		       n.latitude, n.longitude, n.tips_menjaga, n.is_sensitive, n.status, n.created_at
		FROM new_tour n
		LEFT JOIN categories c ON n.category_id = c.id
		ORDER BY n.created_at DESC;
	`
	rows, err := r.db.Query(query)
	if err != nil {
		return []models.CommunityPlace{}
	}
	defer rows.Close()

	var results []models.CommunityPlace
	for rows.Next() {
		var p models.CommunityPlace
		if err := rows.Scan(
			&p.ID, &p.UserID, &p.Name, &p.Category, &p.CityRegency, &p.Description,
			&p.Latitude, &p.Longitude, &p.TipsMenjaga, &p.IsSensitive, &p.Status, &p.CreatedAt,
		); err == nil {
			results = append(results, p)
		}
	}
	return results
}

const openTripSelectColumns = `
	id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
	available_seats, COALESCE(NULLIF(quota_max, 0), available_seats), cost_per_person, contact_wa,
	COALESCE(meeting_point_name, ''), COALESCE(meeting_point_address, ''),
	COALESCE(meeting_point_lat, 0), COALESCE(meeting_point_lng, 0), COALESCE(google_maps_url, ''),
	COALESCE(duration, '1 Hari (Day Trip)'), COALESCE(difficulty_level, 'Medium'), COALESCE(cover_url, ''),
	COALESCE(includes, '[]'::jsonb), COALESCE(excludes, '[]'::jsonb), COALESCE(offline_rules, '[]'::jsonb),
	COALESCE(verification_status, 'APPROVED'), COALESCE(admin_rejection_reason, ''),
	COALESCE(host_name, ''), COALESCE(host_social_media, ''), COALESCE(host_experience, ''),
	created_at
`

func marshalJSONStringSlice(items []string) string {
	if len(items) == 0 {
		return "[]"
	}
	b, err := json.Marshal(items)
	if err != nil {
		return "[]"
	}
	return string(b)
}

func marshalJSONOfflineRules(rules []models.OfflineTripRule) string {
	if len(rules) == 0 {
		return "[]"
	}
	b, err := json.Marshal(rules)
	if err != nil {
		return "[]"
	}
	return string(b)
}

type rowScanner interface {
	Scan(dest ...interface{}) error
}

func scanSharedTrip(scanner rowScanner) (models.SharedTrip, error) {
	var t models.SharedTrip
	var includesRaw, excludesRaw, rulesRaw []byte
	err := scanner.Scan(
		&t.ID, &t.UserID, &t.Title, &t.DestinationID, &t.Category, &t.DestinationRoute, &t.DepartureDate,
		&t.AvailableSeats, &t.QuotaMax, &t.CostPerPerson, &t.ContactWA,
		&t.MeetingPointName, &t.MeetingPointAddress,
		&t.MeetingPointLat, &t.MeetingPointLng, &t.GoogleMapsURL,
		&t.Duration, &t.DifficultyLevel, &t.CoverURL,
		&includesRaw, &excludesRaw, &rulesRaw,
		&t.VerificationStatus, &t.AdminRejectionReason,
		&t.HostName, &t.HostSocialMedia, &t.HostExperience,
		&t.CreatedAt,
	)
	if err != nil {
		return t, err
	}
	if len(includesRaw) > 0 {
		_ = json.Unmarshal(includesRaw, &t.Includes)
	}
	if len(excludesRaw) > 0 {
		_ = json.Unmarshal(excludesRaw, &t.Excludes)
	}
	if len(rulesRaw) > 0 {
		_ = json.Unmarshal(rulesRaw, &t.OfflineRules)
	}
	populateTripQuota(&t)
	return t, nil
}

func (r *postgresRepository) SaveSharedTrip(trip models.SharedTrip) error {
	now := time.Now()
	if trip.CreatedAt.IsZero() {
		trip.CreatedAt = now
	}
	if strings.TrimSpace(trip.VerificationStatus) == "" {
		trip.VerificationStatus = VerificationStatusPendingAdmin
	}
	if strings.TrimSpace(trip.Duration) == "" {
		trip.Duration = "1 Hari (Day Trip)"
	}
	if strings.TrimSpace(trip.DifficultyLevel) == "" {
		trip.DifficultyLevel = "Medium"
	}

	// Pastikan user ada di tabel users
	_, _ = r.db.Exec(`
		INSERT INTO users (id, phone_number, full_name, role, created_at)
		VALUES ($1, '628120000000', 'Inisiator Tebengan', 'tourist', NOW())
		ON CONFLICT (id) DO NOTHING;
	`, trip.UserID)

	populateTripQuota(&trip)

	// Migrated to v2: open_trips (000018 extended details + 000022 quota_max)
	_, err := r.db.Exec(`
		INSERT INTO open_trips (
			id, user_id, title, destination_id, category, destination_route, departure_date,
			available_seats, quota_max, cost_per_person, contact_wa,
			meeting_point_name, meeting_point_address, meeting_point_lat, meeting_point_lng, google_maps_url,
			duration, difficulty_level, cover_url,
			includes, excludes, offline_rules,
			verification_status, admin_rejection_reason,
			host_name, host_social_media, host_experience,
			created_at
		) VALUES (
			$1, $2, $3, $4, $5, $6, $7,
			$8, $9, $10, $11,
			$12, $13, $14, $15, $16,
			$17, $18, $19,
			$20::jsonb, $21::jsonb, $22::jsonb,
			$23, $24,
			$25, $26, $27,
			$28
		)
		ON CONFLICT (id) DO NOTHING;
	`,
		trip.ID, trip.UserID, trip.Title, trip.DestinationID, trip.Category, trip.DestinationRoute, trip.DepartureDate,
		trip.AvailableSeats, trip.QuotaMax, trip.CostPerPerson, trip.ContactWA,
		trip.MeetingPointName, trip.MeetingPointAddress, trip.MeetingPointLat, trip.MeetingPointLng, trip.GoogleMapsURL,
		trip.Duration, trip.DifficultyLevel, trip.CoverURL,
		marshalJSONStringSlice(trip.Includes), marshalJSONStringSlice(trip.Excludes), marshalJSONOfflineRules(trip.OfflineRules),
		trip.VerificationStatus, trip.AdminRejectionReason,
		trip.HostName, trip.HostSocialMedia, trip.HostExperience,
		trip.CreatedAt,
	)

	return err
}

func (r *postgresRepository) GetSharedTrips() []models.SharedTrip {
	// Migrated to v2: open_trips
	query := `SELECT ` + openTripSelectColumns + ` FROM open_trips ORDER BY departure_date ASC;`
	rows, err := r.db.Query(query)
	if err != nil {
		return []models.SharedTrip{}
	}
	defer rows.Close()

	var results []models.SharedTrip
	for rows.Next() {
		if t, scanErr := scanSharedTrip(rows); scanErr == nil {
			results = append(results, t)
		}
	}
	if len(results) == 0 {
		return results
	}

	tripIDs := make([]string, len(results))
	for i := range results {
		tripIDs[i] = results[i].ID
	}
	rRows, rErr := r.db.Query(`
		SELECT id, trip_id, sort_order, time_slot, activity, COALESCE(location, ''), COALESCE(notes, ''),
		       COALESCE(status, 'Akan Datang'), created_at, updated_at
		FROM open_trip_rundowns
		WHERE trip_id = ANY($1)
		ORDER BY sort_order ASC, created_at ASC;
	`, pq.Array(tripIDs))
	if rErr == nil {
		defer rRows.Close()
		byTrip := make(map[string][]models.OpenTripRundown, len(results))
		for rRows.Next() {
			var item models.OpenTripRundown
			if scanErr := rRows.Scan(
				&item.ID, &item.TripID, &item.SortOrder, &item.TimeSlot, &item.Activity,
				&item.Location, &item.Notes, &item.Status, &item.CreatedAt, &item.UpdatedAt,
			); scanErr == nil {
				byTrip[item.TripID] = append(byTrip[item.TripID], item)
			}
		}
		for i := range results {
			if list := byTrip[results[i].ID]; len(list) > 0 {
				results[i].Rundown = list
			}
		}
	}

	pRows, pErr := r.db.Query(`
		SELECT trip_id, COUNT(*)
		FROM open_trip_participants
		WHERE trip_id = ANY($1)
		GROUP BY trip_id;
	`, pq.Array(tripIDs))
	if pErr == nil {
		defer pRows.Close()
		countByTrip := make(map[string]int, len(results))
		for pRows.Next() {
			var tid string
			var cnt int
			if scanErr := pRows.Scan(&tid, &cnt); scanErr == nil {
				countByTrip[tid] = cnt
			}
		}
		for i := range results {
			results[i].ParticipantCount = countByTrip[results[i].ID]
		}
	}

	r.populateHostStats(results)
	return results
}

// populateHostStats mengisi host_license_number (non-PII), host_rating, host_review_count,
// dan host_completed_trips secara batch untuk seluruh daftar Open Trip.
func (r *postgresRepository) populateHostStats(trips []models.SharedTrip) {
	if len(trips) == 0 {
		return
	}
	hostSet := make(map[string]struct{}, len(trips))
	hostIDs := make([]string, 0, len(trips))
	for i := range trips {
		uid := strings.TrimSpace(trips[i].UserID)
		if uid == "" {
			continue
		}
		if _, exists := hostSet[uid]; !exists {
			hostSet[uid] = struct{}{}
			hostIDs = append(hostIDs, uid)
		}
	}
	if len(hostIDs) == 0 {
		return
	}

	// 1. Lisensi publik non-PII dari open_trip_organizer_kyc (TIDAK pernah mengambil ktp_photo_url/license_photo_url)
	licenseByHost := make(map[string]string, len(hostIDs))
	if lRows, err := r.db.Query(`
		SELECT user_id, COALESCE(license_number, '')
		FROM open_trip_organizer_kyc
		WHERE user_id = ANY($1);
	`, pq.Array(hostIDs)); err == nil {
		defer lRows.Close()
		for lRows.Next() {
			var uid, lic string
			if scanErr := lRows.Scan(&uid, &lic); scanErr == nil {
				licenseByHost[uid] = strings.TrimSpace(lic)
			}
		}
	}

	// 2. Agregasi rating & jumlah ulasan dari open_trip_organizer_reviews
	type ratingAgg struct {
		avg   float64
		count int
	}
	ratingByHost := make(map[string]ratingAgg, len(hostIDs))
	if rRows, err := r.db.Query(`
		SELECT organizer_user_id,
		       COALESCE(ROUND(AVG(rating)::numeric, 2)::double precision, 0),
		       COUNT(*)
		FROM open_trip_organizer_reviews
		WHERE organizer_user_id = ANY($1)
		GROUP BY organizer_user_id;
	`, pq.Array(hostIDs)); err == nil {
		defer rRows.Close()
		for rRows.Next() {
			var uid string
			var agg ratingAgg
			if scanErr := rRows.Scan(&uid, &agg.avg, &agg.count); scanErr == nil {
				ratingByHost[uid] = agg
			}
		}
	}

	// 3. Jumlah trip selesai (memiliki minimal 1 transaksi RELEASED) per Host
	completedByHost := make(map[string]int, len(hostIDs))
	if cRows, err := r.db.Query(`
		SELECT t.user_id, COUNT(DISTINCT p.trip_id)
		FROM open_trips t
		INNER JOIN open_trip_payments p ON p.trip_id = t.id
		WHERE t.user_id = ANY($1) AND p.status = 'RELEASED'
		GROUP BY t.user_id;
	`, pq.Array(hostIDs)); err == nil {
		defer cRows.Close()
		for cRows.Next() {
			var uid string
			var cnt int
			if scanErr := cRows.Scan(&uid, &cnt); scanErr == nil {
				completedByHost[uid] = cnt
			}
		}
	}

	for i := range trips {
		uid := strings.TrimSpace(trips[i].UserID)
		trips[i].HostLicenseNumber = licenseByHost[uid]
		if agg, ok := ratingByHost[uid]; ok {
			trips[i].HostRating = agg.avg
			trips[i].HostReviewCount = agg.count
		}
		trips[i].HostCompletedTrips = completedByHost[uid]
	}
}

func (r *postgresRepository) DeleteSharedTrip(id, userID string) error {
	var ownerID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, id).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return ErrSharedTripNotFound
		}
		return err
	}

	if ownerID != userID {
		return ErrUnauthorizedDelete
	}

	res, err := r.db.Exec(`
		DELETE FROM open_trips
		WHERE id = $1 AND user_id = $2;
	`, id, userID)
	if err != nil {
		return err
	}
	if rows, err := res.RowsAffected(); err == nil && rows == 0 {
		return ErrSharedTripNotFound
	}
	return nil
}

func (r *postgresRepository) GetSharedTripRundownData(tripID string) (*SharedTripRundownResponse, error) {
	var hostUserID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	rundowns, err := r.queryRundowns(r.db, tripID)
	if err != nil {
		return nil, err
	}

	proposals := make([]models.OpenTripRundownProposal, 0)
	pRows, err := r.db.Query(`
		SELECT id, trip_id, proposer_id, COALESCE(proposer_name, ''), time_slot, activity,
		       COALESCE(location, ''), COALESCE(notes, ''), status, created_at, reviewed_at
		FROM open_trip_rundown_proposals
		WHERE trip_id = $1
		ORDER BY created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer pRows.Close()

	for pRows.Next() {
		var p models.OpenTripRundownProposal
		var reviewedAt sql.NullTime
		if scanErr := pRows.Scan(
			&p.ID, &p.TripID, &p.ProposerID, &p.ProposerName, &p.TimeSlot, &p.Activity,
			&p.Location, &p.Notes, &p.Status, &p.CreatedAt, &reviewedAt,
		); scanErr == nil {
			if reviewedAt.Valid {
				t := reviewedAt.Time
				p.ReviewedAt = &t
			}
			proposals = append(proposals, p)
		}
	}

	participants := make([]models.OpenTripParticipant, 0)
	partRows, err := r.db.Query(`
		SELECT id, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''), joined_at
		FROM open_trip_participants
		WHERE trip_id = $1
		ORDER BY joined_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer partRows.Close()

	for partRows.Next() {
		var part models.OpenTripParticipant
		if scanErr := partRows.Scan(
			&part.ID, &part.TripID, &part.UserID, &part.FullName, &part.PhoneNumber, &part.JoinedAt,
		); scanErr == nil {
			participants = append(participants, part)
		}
	}

	return &SharedTripRundownResponse{
		TripID:       tripID,
		HostUserID:   hostUserID,
		Rundown:      rundowns,
		Proposals:    proposals,
		Participants: participants,
	}, nil
}

type sqlQueryer interface {
	Query(query string, args ...any) (*sql.Rows, error)
}

func (r *postgresRepository) queryRundowns(q sqlQueryer, tripID string) ([]models.OpenTripRundown, error) {
	rundowns := make([]models.OpenTripRundown, 0)
	rows, err := q.Query(`
		SELECT id, trip_id, sort_order, time_slot, activity, COALESCE(location, ''), COALESCE(notes, ''),
		       COALESCE(status, 'Akan Datang'), created_at, updated_at
		FROM open_trip_rundowns
		WHERE trip_id = $1
		ORDER BY sort_order ASC, created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var item models.OpenTripRundown
		if scanErr := rows.Scan(
			&item.ID, &item.TripID, &item.SortOrder, &item.TimeSlot, &item.Activity,
			&item.Location, &item.Notes, &item.Status, &item.CreatedAt, &item.UpdatedAt,
		); scanErr == nil {
			rundowns = append(rundowns, item)
		}
	}
	return rundowns, nil
}

func (r *postgresRepository) ReplaceSharedTripRundown(tripID, userID string, items []models.OpenTripRundown) ([]models.OpenTripRundown, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID != userID {
		return nil, ErrUnauthorizedRundown
	}

	if _, err := tx.Exec(`DELETE FROM open_trip_rundowns WHERE trip_id = $1;`, tripID); err != nil {
		return nil, err
	}

	now := time.Now()
	saved := make([]models.OpenTripRundown, 0, len(items))
	for i, item := range items {
		if item.ID == "" {
			item.ID = generateID("rd")
		}
		item.TripID = tripID
		item.SortOrder = i + 1
		if item.Status == "" {
			item.Status = "Akan Datang"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now

		_, err = tx.Exec(`
			INSERT INTO open_trip_rundowns (
				id, trip_id, sort_order, time_slot, activity, location, notes, status, created_at, updated_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
		`, item.ID, item.TripID, item.SortOrder, item.TimeSlot, item.Activity,
			item.Location, item.Notes, item.Status, item.CreatedAt, item.UpdatedAt)
		if err != nil {
			return nil, err
		}
		saved = append(saved, item)
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return saved, nil
}


func (r *postgresRepository) CreateRundownProposal(tripID, userID string, proposal models.OpenTripRundownProposal) (*models.OpenTripRundownProposal, error) {
	var ownerID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID == userID {
		return nil, ErrHostCannotProposeRundown
	}

	var participantName string
	err = r.db.QueryRow(`
		SELECT COALESCE(full_name, '')
		FROM open_trip_participants
		WHERE trip_id = $1 AND user_id = $2;
	`, tripID, userID).Scan(&participantName)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrNotTripParticipant
		}
		return nil, err
	}

	if proposal.ID == "" {
		proposal.ID = generateID("prp")
	}
	proposal.TripID = tripID
	proposal.ProposerID = userID
	if proposal.ProposerName == "" {
		proposal.ProposerName = participantName
	}
	if proposal.ProposerName == "" {
		var dbFullName string
		if uErr := r.db.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, userID).Scan(&dbFullName); uErr == nil {
			proposal.ProposerName = dbFullName
		}
	}
	proposal.Status = "PENDING"
	if proposal.CreatedAt.IsZero() {
		proposal.CreatedAt = time.Now()
	}

	_, err = r.db.Exec(`
		INSERT INTO open_trip_rundown_proposals (
			id, trip_id, proposer_id, proposer_name, time_slot, activity, location, notes, status, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
	`, proposal.ID, proposal.TripID, proposal.ProposerID, proposal.ProposerName,
		proposal.TimeSlot, proposal.Activity, proposal.Location, proposal.Notes,
		proposal.Status, proposal.CreatedAt)
	if err != nil {
		return nil, err
	}

	return &proposal, nil
}

func (r *postgresRepository) ReviewRundownProposal(tripID, proposalID, userID, action string) (*models.OpenTripRundownProposal, []models.OpenTripRundown, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	if ownerID != userID {
		return nil, nil, ErrUnauthorizedReviewProposal
	}

	var p models.OpenTripRundownProposal
	var reviewedAt sql.NullTime
	err = tx.QueryRow(`
		SELECT id, trip_id, proposer_id, COALESCE(proposer_name, ''), time_slot, activity,
		       COALESCE(location, ''), COALESCE(notes, ''), status, created_at, reviewed_at
		FROM open_trip_rundown_proposals
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, proposalID, tripID).Scan(
		&p.ID, &p.TripID, &p.ProposerID, &p.ProposerName, &p.TimeSlot, &p.Activity,
		&p.Location, &p.Notes, &p.Status, &p.CreatedAt, &reviewedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrProposalNotFound
		}
		return nil, nil, err
	}
	if p.Status != "PENDING" {
		return nil, nil, ErrProposalAlreadyReviewed
	}

	now := time.Now()
	if action == "approve" {
		var maxOrder int
		if err := tx.QueryRow(`
			SELECT COALESCE(MAX(sort_order), 0)
			FROM open_trip_rundowns
			WHERE trip_id = $1;
		`, tripID).Scan(&maxOrder); err != nil {
			return nil, nil, err
		}

		_, err = tx.Exec(`
			INSERT INTO open_trip_rundowns (
				id, trip_id, sort_order, time_slot, activity, location, notes, status, created_at, updated_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, 'Akan Datang', $8, $8);
		`, generateID("rd"), tripID, maxOrder+1, p.TimeSlot, p.Activity, p.Location, p.Notes, now)
		if err != nil {
			return nil, nil, err
		}
		p.Status = "APPROVED"
	} else {
		p.Status = "REJECTED"
	}

	_, err = tx.Exec(`
		UPDATE open_trip_rundown_proposals
		SET status = $1, reviewed_at = $2
		WHERE id = $3 AND trip_id = $4;
	`, p.Status, now, proposalID, tripID)
	if err != nil {
		return nil, nil, err
	}
	p.ReviewedAt = &now

	rundowns, err := r.queryRundowns(tx, tripID)
	if err != nil {
		return nil, nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &p, rundowns, nil
}

func (r *postgresRepository) GetSharedTripByID(id string) (*models.SharedTrip, []models.OpenTripParticipant, error) {
	t, err := scanSharedTrip(r.db.QueryRow(`SELECT `+openTripSelectColumns+` FROM open_trips WHERE id = $1;`, id))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	populateTripQuota(&t)

	participants := make([]models.OpenTripParticipant, 0)
	rows, err := r.db.Query(`
		SELECT p.user_id,
		       COALESCE(p.full_name, ''),
		       COALESCE(p.phone_number, ''),
		       COALESCE(pay.id, ''),
		       COALESCE(pay.status, ''),
		       COALESCE(pay.booking_code, ''),
		       COALESCE(pay.qr_ticket_code, ''),
		       COALESCE(pay.seats, 1),
		       COALESCE(pay.payment_method, ''),
		       COALESCE(pay.amount, 0),
		       COALESCE(NULLIF(p.emergency_contact, ''), COALESCE(pay.emergency_contact, '')),
		       COALESCE(NULLIF(p.special_notes, ''), COALESCE(pay.special_notes, '')),
		       p.joined_at
		FROM open_trip_participants p
		LEFT JOIN LATERAL (
			SELECT id, status, booking_code, qr_ticket_code, seats, payment_method, amount, emergency_contact, special_notes
			FROM open_trip_payments
			WHERE trip_id = p.trip_id
			  AND user_id = p.user_id
			  AND status IN ('ESCROW_LOCKED', 'RELEASED')
			ORDER BY COALESCE(paid_at, created_at) DESC
			LIMIT 1
		) pay ON TRUE
		WHERE p.trip_id = $1
		ORDER BY p.joined_at ASC;
	`, id)
	if err != nil {
		log.Printf("[community WARN] GetSharedTripByID(%s) query participants gagal: %v", id, err)
	} else {
		defer rows.Close()
		for rows.Next() {
			var p models.OpenTripParticipant
			if scanErr := rows.Scan(
				&p.UserID, &p.FullName, &p.PhoneNumber,
				&p.PaymentID, &p.PaymentStatus,
				&p.BookingCode, &p.QRTicketCode, &p.SeatCount,
				&p.PaymentMethod, &p.TotalPaid,
				&p.EmergencyContact, &p.SpecialNotes,
				&p.JoinedAt,
			); scanErr == nil {
				participants = append(participants, p)
			}
		}
	}

	if rundowns, rErr := r.queryRundowns(r.db, id); rErr == nil && len(rundowns) > 0 {
		t.Rundown = rundowns
	}
	t.ParticipantCount = len(participants)

	singleTrip := []models.SharedTrip{t}
	r.populateHostStats(singleTrip)
	t = singleTrip[0]

	if len(participants) > 0 {
		isScheduleReady := len(t.Rundown) > 0

		var readinessDone, readinessTotal int
		_ = r.db.QueryRow(`
			SELECT COALESCE(SUM(CASE WHEN is_done THEN 1 ELSE 0 END), 0), COUNT(*)
			FROM open_trip_readiness_items
			WHERE trip_id = $1;
		`, id).Scan(&readinessDone, &readinessTotal)

		var packingTotal int
		_ = r.db.QueryRow(`
			SELECT COUNT(*)
			FROM open_trip_packing_items
			WHERE trip_id = $1;
		`, id).Scan(&packingTotal)

		packedByUser := make(map[string]int, len(participants))
		if pkRows, pkErr := r.db.Query(`
			SELECT pc.user_id, COUNT(*)
			FROM open_trip_packing_checks pc
			INNER JOIN open_trip_packing_items pi ON pi.id = pc.item_id
			WHERE pc.trip_id = $1 AND pc.is_packed = TRUE
			GROUP BY pc.user_id;
		`, id); pkErr == nil {
			defer pkRows.Close()
			for pkRows.Next() {
				var uid string
				var cnt int
				if scanErr := pkRows.Scan(&uid, &cnt); scanErr == nil {
					packedByUser[uid] = cnt
				}
			}
		}

		finalizedByUser := make(map[string]bool, len(participants))
		if cfRows, cfErr := r.db.Query(`
			SELECT user_id, status
			FROM open_trip_packing_confirmations
			WHERE trip_id = $1;
		`, id); cfErr == nil {
			defer cfRows.Close()
			for cfRows.Next() {
				var uid, st string
				if scanErr := cfRows.Scan(&uid, &st); scanErr == nil && st == PackingConfirmStatusConfirmed {
					finalizedByUser[uid] = true
				}
			}
		}

		for i := range participants {
			uid := participants[i].UserID
			participants[i].IsScheduleReady = isScheduleReady
			participants[i].ReadinessDone = readinessDone
			participants[i].ReadinessTotal = readinessTotal
			participants[i].PackingDone = packedByUser[uid]
			participants[i].PackingTotal = packingTotal
			participants[i].IsFinalized = finalizedByUser[uid]
		}
	}

	return &t, participants, nil
}

func (r *postgresRepository) UpdateSharedTrip(trip models.SharedTrip, userID string) (*models.SharedTrip, error) {
	updated, err := scanSharedTrip(r.db.QueryRow(`
		UPDATE open_trips
		SET title = $2,
		    destination_id = $3,
		    category = $4,
		    destination_route = $5,
		    departure_date = $6,
		    available_seats = $7,
		    quota_max = CASE WHEN $15 > 0 THEN $15 ELSE quota_max END,
		    cost_per_person = $8,
		    contact_wa = $9,
		    meeting_point_name = $10,
		    meeting_point_address = $11,
		    meeting_point_lat = $12,
		    meeting_point_lng = $13,
		    google_maps_url = $14,
		    duration = $16,
		    difficulty_level = $17,
		    cover_url = $18,
		    includes = $19::jsonb,
		    excludes = $20::jsonb,
		    verification_status = $21,
		    admin_rejection_reason = $22
		WHERE id = $1 AND user_id = $23
		RETURNING `+openTripSelectColumns+`;
	`, trip.ID, trip.Title, trip.DestinationID, trip.Category, trip.DestinationRoute,
		trip.DepartureDate, trip.AvailableSeats, trip.CostPerPerson, trip.ContactWA,
		trip.MeetingPointName, trip.MeetingPointAddress, trip.MeetingPointLat, trip.MeetingPointLng,
		trip.GoogleMapsURL, trip.QuotaMax,
		trip.Duration, trip.DifficultyLevel, trip.CoverURL,
		marshalJSONStringSlice(trip.Includes), marshalJSONStringSlice(trip.Excludes),
		trip.VerificationStatus, trip.AdminRejectionReason, userID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	populateTripQuota(&updated)
	return &updated, nil
}

type sqlScanner interface {
	Scan(dest ...any) error
}

const openTripPaymentSelectColumns = `
	id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
	COALESCE(emergency_contact, ''), COALESCE(special_notes, ''),
	seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
	paid_at, redeemed_at, refunded_at, created_at
`

func scanOpenTripPayment(s sqlScanner) (models.OpenTripPayment, error) {
	var p models.OpenTripPayment
	var paidAt, redeemedAt, refundedAt sql.NullTime
	err := s.Scan(
		&p.ID, &p.BookingCode, &p.TripID, &p.UserID, &p.FullName, &p.PhoneNumber,
		&p.EmergencyContact, &p.SpecialNotes,
		&p.Seats, &p.Amount, &p.PaymentMethod, &p.Status, &p.QRTicketCode,
		&paidAt, &redeemedAt, &refundedAt, &p.CreatedAt,
	)
	if err != nil {
		return p, err
	}
	if paidAt.Valid {
		t := paidAt.Time
		p.PaidAt = &t
	}
	if redeemedAt.Valid {
		t := redeemedAt.Time
		p.RedeemedAt = &t
	}
	if refundedAt.Valid {
		t := refundedAt.Time
		p.RefundedAt = &t
	}
	return p, nil
}

// ponytail: scans user's active ESCROW_LOCKED & approved-hosted trips in Go (typically <10 rows); push range math to SQL if a user holds 1000+ concurrent trips.
func (r *postgresRepository) checkPostgresUserTripOverlap(q sqlQueryer, userID, targetTripID string, targetDep time.Time, targetDur string) error {
	if targetDep.IsZero() {
		return nil
	}
	rows, err := q.Query(`
		SELECT t.title, t.departure_date, COALESCE(t.duration, ''), FALSE AS as_host
		FROM open_trip_payments p
		INNER JOIN open_trips t ON t.id = p.trip_id
		WHERE p.user_id = $1 AND p.trip_id <> $2 AND p.status = $3
		UNION ALL
		SELECT t.title, t.departure_date, COALESCE(t.duration, ''), TRUE AS as_host
		FROM open_trips t
		WHERE t.user_id = $1 AND t.id <> $2 AND COALESCE(t.verification_status, 'APPROVED') IN ('', 'APPROVED');
	`, userID, targetTripID, PaymentStatusEscrowLocked)
	if err != nil {
		return err
	}
	defer rows.Close()

	for rows.Next() {
		var candTitle, candDur string
		var candDep time.Time
		var asHost bool
		if scanErr := rows.Scan(&candTitle, &candDep, &candDur, &asHost); scanErr != nil {
			continue
		}
		if tripsOverlapWIB(targetDep, targetDur, candDep, candDur) {
			return overlapTripError(candTitle, candDep, asHost)
		}
	}
	return rows.Err()
}

func (r *postgresRepository) CreateOpenTripPayment(tripID string, payment models.OpenTripPayment) (*models.OpenTripPayment, error) {
	var ownerID string
	var availableSeats int
	var costPerPerson float64
	var verificationStatus string
	var departureDate time.Time
	var duration string
	err := r.db.QueryRow(`
		SELECT user_id, available_seats, cost_per_person, COALESCE(verification_status, 'APPROVED'), departure_date, COALESCE(duration, '')
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&ownerID, &availableSeats, &costPerPerson, &verificationStatus, &departureDate, &duration)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if !isTripApproved(verificationStatus) {
		return nil, ErrTripNotApproved
	}
	if ownerID == payment.UserID {
		return nil, ErrHostCannotPayOwnTrip
	}

	var exists int
	err = r.db.QueryRow(`
		SELECT 1
		FROM open_trip_payments
		WHERE trip_id = $1 AND user_id = $2 AND status IN ('ESCROW_LOCKED', 'RELEASED')
		LIMIT 1;
	`, tripID, payment.UserID).Scan(&exists)
	if err == nil {
		return nil, ErrAlreadyJoined
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	if err := r.checkPostgresUserTripOverlap(r.db, payment.UserID, tripID, departureDate, duration); err != nil {
		return nil, err
	}

	if payment.Seats > availableSeats {
		return nil, ErrSharedTripFull
	}

	if payment.FullName == "" || payment.PhoneNumber == "" || countDigits(payment.EmergencyContact) < 8 {
		var dbFullName, dbPhone, dbEmName, dbEmPhone string
		if uErr := r.db.QueryRow(`
			SELECT COALESCE(full_name, ''), COALESCE(phone_number, ''),
			       COALESCE(emergency_contact_name, ''), COALESCE(emergency_contact_phone, '')
			FROM users
			WHERE id = $1;
		`, payment.UserID).Scan(&dbFullName, &dbPhone, &dbEmName, &dbEmPhone); uErr == nil {
			if payment.FullName == "" {
				payment.FullName = dbFullName
			}
			if payment.PhoneNumber == "" {
				payment.PhoneNumber = dbPhone
			}
			if countDigits(payment.EmergencyContact) < 8 && countDigits(dbEmPhone) >= 8 {
				if strings.TrimSpace(dbEmName) != "" {
					payment.EmergencyContact = trimEmergencyContact(strings.TrimSpace(dbEmName) + " (" + strings.TrimSpace(dbEmPhone) + ")")
				} else {
					payment.EmergencyContact = trimEmergencyContact(dbEmPhone)
				}
			}
		}
	}
	if countDigits(payment.EmergencyContact) < 8 {
		return nil, ErrPaymentEmergencyContactRequired
	}
	// Sinkronkan 2-arah Kontak Darurat ke profil permanen di tabel users
	if emName, emPhone := splitEmergencyContact(payment.EmergencyContact); countDigits(emPhone) >= 8 {
		_, _ = r.db.Exec(`
			UPDATE users
			SET emergency_contact_name = CASE WHEN $2 <> '' THEN $2 ELSE emergency_contact_name END,
			    emergency_contact_phone = $3
			WHERE id = $1;
		`, payment.UserID, emName, emPhone)
	}

	// Reuse record PENDING_PAYMENT yang sudah ada untuk user ini agar tidak menumpuk transaksi yatim
	var existingPendingID string
	pendingErr := r.db.QueryRow(`
		SELECT id
		FROM open_trip_payments
		WHERE trip_id = $1 AND user_id = $2 AND status = $3
		ORDER BY created_at DESC
		LIMIT 1;
	`, tripID, payment.UserID, PaymentStatusPending).Scan(&existingPendingID)
	if pendingErr == nil && existingPendingID != "" {
		reusedAmount := costPerPerson * float64(payment.Seats)
		reused, upErr := scanOpenTripPayment(r.db.QueryRow(`
			UPDATE open_trip_payments
			SET full_name = COALESCE(NULLIF($2, ''), full_name),
			    phone_number = COALESCE(NULLIF($3, ''), phone_number),
			    emergency_contact = COALESCE(NULLIF($4, ''), emergency_contact),
			    special_notes = COALESCE(NULLIF($5, ''), special_notes),
			    seats = $6,
			    amount = $7,
			    payment_method = $8,
			    created_at = NOW()
			WHERE id = $1
			RETURNING `+openTripPaymentSelectColumns+`;
		`, existingPendingID, payment.FullName, payment.PhoneNumber, payment.EmergencyContact, payment.SpecialNotes, payment.Seats, reusedAmount, payment.PaymentMethod))
		if upErr != nil {
			return nil, upErr
		}
		return &reused, nil
	}

	payment.ID = generateID("pay")
	payment.BookingCode = generateBookingCode()
	payment.TripID = tripID
	payment.Amount = costPerPerson * float64(payment.Seats)
	payment.Status = PaymentStatusPending
	payment.QRTicketCode = ""
	payment.PaidAt = nil
	payment.RedeemedAt = nil
	payment.RefundedAt = nil
	payment.CreatedAt = time.Now()

	_, err = r.db.Exec(`
		INSERT INTO open_trip_payments (
			id, booking_code, trip_id, user_id, full_name, phone_number,
			emergency_contact, special_notes,
			seats, amount, payment_method, status, qr_ticket_code, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14);
	`, payment.ID, payment.BookingCode, payment.TripID, payment.UserID, payment.FullName, payment.PhoneNumber,
		payment.EmergencyContact, payment.SpecialNotes,
		payment.Seats, payment.Amount, payment.PaymentMethod, payment.Status, payment.QRTicketCode, payment.CreatedAt)
	if err != nil {
		return nil, err
	}

	return &payment, nil
}

func (r *postgresRepository) ConfirmOpenTripPayment(tripID, paymentID, userID string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var availableSeats int
	var verificationStatus string
	var departureDate time.Time
	var duration string
	err = tx.QueryRow(`
		SELECT available_seats, COALESCE(verification_status, 'APPROVED'), departure_date, COALESCE(duration, '')
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&availableSeats, &verificationStatus, &departureDate, &duration)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	if !isTripApproved(verificationStatus) {
		return nil, nil, ErrTripNotApproved
	}
	if err := r.checkPostgresUserTripOverlap(tx, userID, tripID, departureDate, duration); err != nil {
		return nil, nil, err
	}

	p, err := scanOpenTripPayment(tx.QueryRow(`
		SELECT `+openTripPaymentSelectColumns+`
		FROM open_trip_payments
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, paymentID, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrPaymentNotFound
		}
		return nil, nil, err
	}

	if p.UserID != userID {
		return nil, nil, ErrPaymentUnauthorized
	}
	if p.Status != PaymentStatusPending {
		return nil, nil, ErrPaymentAlreadyProcessed
	}
	if availableSeats < p.Seats {
		return nil, nil, ErrSharedTripFull
	}

	var updatedTrip models.SharedTrip
	err = tx.QueryRow(`
		UPDATE open_trips
		SET available_seats = available_seats - $2,
		    quota_max = CASE WHEN COALESCE(quota_max, 0) <= 0 THEN available_seats ELSE quota_max END
		WHERE id = $1 AND available_seats >= $2
		RETURNING id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		          available_seats, COALESCE(NULLIF(quota_max, 0), available_seats + $2), cost_per_person, contact_wa, created_at;
	`, tripID, p.Seats).Scan(
		&updatedTrip.ID, &updatedTrip.UserID, &updatedTrip.Title, &updatedTrip.DestinationID, &updatedTrip.Category,
		&updatedTrip.DestinationRoute, &updatedTrip.DepartureDate, &updatedTrip.AvailableSeats,
		&updatedTrip.QuotaMax, &updatedTrip.CostPerPerson, &updatedTrip.ContactWA, &updatedTrip.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripFull
		}
		return nil, nil, err
	}
	populateTripQuota(&updatedTrip)

	now := time.Now()
	_, err = tx.Exec(`
		INSERT INTO open_trip_participants (id, trip_id, user_id, full_name, phone_number, emergency_contact, special_notes, joined_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8)
		ON CONFLICT (trip_id, user_id) DO UPDATE SET
			full_name = COALESCE(NULLIF(EXCLUDED.full_name, ''), open_trip_participants.full_name),
			phone_number = COALESCE(NULLIF(EXCLUDED.phone_number, ''), open_trip_participants.phone_number),
			emergency_contact = COALESCE(NULLIF(EXCLUDED.emergency_contact, ''), open_trip_participants.emergency_contact),
			special_notes = COALESCE(NULLIF(EXCLUDED.special_notes, ''), open_trip_participants.special_notes);
	`, generateID("otp"), tripID, p.UserID, p.FullName, p.PhoneNumber, p.EmergencyContact, p.SpecialNotes, now)
	if err != nil {
		return nil, nil, err
	}

	qrCode := buildQRTicketCode(tripID, p.BookingCode)
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, qr_ticket_code = $2, paid_at = $3
		WHERE id = $4 AND trip_id = $5;
	`, PaymentStatusEscrowLocked, qrCode, now, paymentID, tripID)
	if err != nil {
		return nil, nil, err
	}

	p.Status = PaymentStatusEscrowLocked
	p.QRTicketCode = qrCode
	p.PaidAt = &now

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	// Best-effort: simpan notifikasi penerbitan e-Tiket ke tabel notifikasi agar persisten lintas restart
	_, _ = r.db.Exec(`
		INSERT INTO notifikasi (id, user_id, notification_type, title, message, reference_id, is_read, created_at)
		VALUES ($1, $2, 'eticket', $3, $4, $5, FALSE, $6)
		ON CONFLICT (id) DO NOTHING;
	`,
		generateID("ntf-etkt"),
		p.UserID,
		"e-Tiket Trip Go Terbit: "+p.BookingCode,
		updatedTrip.Title+" — Dana aman di Escrow WISGO. Ketuk untuk melihat & unduh PDF e-Tiket.",
		p.BookingCode,
		now,
	)

	return &p, &updatedTrip, nil
}

func (r *postgresRepository) RedeemOpenTripEscrow(tripID, paymentID, userID, qrTicketCode string) (*models.OpenTripPayment, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	p, err := scanOpenTripPayment(tx.QueryRow(`
		SELECT `+openTripPaymentSelectColumns+`
		FROM open_trip_payments
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, paymentID, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrPaymentNotFound
		}
		return nil, err
	}

	if ownerID != userID {
		return nil, ErrUnauthorizedRedeem
	}
	if p.Status != PaymentStatusEscrowLocked {
		return nil, ErrPaymentNotEscrowLocked
	}
	if !matchesTicketVerificationCode(qrTicketCode, p) {
		return nil, ErrInvalidQRTicketCode
	}

	now := time.Now()
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, redeemed_at = $2
		WHERE id = $3 AND trip_id = $4;
	`, PaymentStatusReleased, now, paymentID, tripID)
	if err != nil {
		return nil, err
	}

	p.Status = PaymentStatusReleased
	p.RedeemedAt = &now

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return &p, nil
}

func (r *postgresRepository) RefundOpenTripPayment(tripID, paymentID, userID, reason string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var trip models.SharedTrip
	err = tx.QueryRow(`
		SELECT id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		       available_seats, COALESCE(quota_max, 0), cost_per_person, contact_wa, created_at
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(
		&trip.ID, &trip.UserID, &trip.Title, &trip.DestinationID, &trip.Category,
		&trip.DestinationRoute, &trip.DepartureDate, &trip.AvailableSeats,
		&trip.QuotaMax, &trip.CostPerPerson, &trip.ContactWA, &trip.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}

	p, err := scanOpenTripPayment(tx.QueryRow(`
		SELECT `+openTripPaymentSelectColumns+`
		FROM open_trip_payments
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, paymentID, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrPaymentNotFound
		}
		return nil, nil, err
	}

	if p.UserID != userID && trip.UserID != userID {
		return nil, nil, ErrPaymentUnauthorized
	}
	if p.Status == PaymentStatusReleased || p.Status == PaymentStatusRefunded {
		return nil, nil, ErrPaymentCannotRefund
	}

	if p.Status == PaymentStatusEscrowLocked {
		err = tx.QueryRow(`
			UPDATE open_trips
			SET available_seats = available_seats + $2
			WHERE id = $1
			RETURNING id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
			          available_seats, COALESCE(quota_max, 0), cost_per_person, contact_wa, created_at;
		`, tripID, p.Seats).Scan(
			&trip.ID, &trip.UserID, &trip.Title, &trip.DestinationID, &trip.Category,
			&trip.DestinationRoute, &trip.DepartureDate, &trip.AvailableSeats,
			&trip.QuotaMax, &trip.CostPerPerson, &trip.ContactWA, &trip.CreatedAt,
		)
		if err != nil {
			return nil, nil, err
		}

		_, err = tx.Exec(`
			DELETE FROM open_trip_participants
			WHERE trip_id = $1 AND user_id = $2;
		`, tripID, p.UserID)
		if err != nil {
			return nil, nil, err
		}
	}
	populateTripQuota(&trip)

	now := time.Now()
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, refunded_at = $2
		WHERE id = $3 AND trip_id = $4;
	`, PaymentStatusRefunded, now, paymentID, tripID)
	if err != nil {
		return nil, nil, err
	}

	p.Status = PaymentStatusRefunded
	p.RefundedAt = &now

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &p, &trip, nil
}

func (r *postgresRepository) ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error) {
	var hostUserID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if strings.TrimSpace(userID) == "" {
		return nil, ErrPaymentUnauthorized
	}

	var rows *sql.Rows
	if userID != hostUserID {
		rows, err = r.db.Query(`
			SELECT `+openTripPaymentSelectColumns+`
			FROM open_trip_payments
			WHERE trip_id = $1 AND user_id = $2
			ORDER BY created_at ASC;
		`, tripID, userID)
	} else {
		rows, err = r.db.Query(`
			SELECT `+openTripPaymentSelectColumns+`
			FROM open_trip_payments
			WHERE trip_id = $1
			ORDER BY created_at ASC;
		`, tripID)
	}
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	results := make([]models.OpenTripPayment, 0)
	for rows.Next() {
		p, scanErr := scanOpenTripPayment(rows)
		if scanErr == nil {
			results = append(results, p)
		}
	}
	return results, nil
}

func (r *postgresRepository) GetUserOpenTripParticipation(userID string) ([]string, []models.OpenTripPayment, error) {
	tripSet := make(map[string]struct{})

	partRows, err := r.db.Query(`
		SELECT DISTINCT trip_id
		FROM open_trip_participants
		WHERE user_id = $1;
	`, userID)
	if err != nil {
		return nil, nil, err
	}
	defer partRows.Close()

	for partRows.Next() {
		var tripID string
		if scanErr := partRows.Scan(&tripID); scanErr == nil && tripID != "" {
			tripSet[tripID] = struct{}{}
		}
	}
	if err := partRows.Err(); err != nil {
		return nil, nil, err
	}

	payRows, err := r.db.Query(`
		SELECT `+openTripPaymentSelectColumns+`
		FROM open_trip_payments
		WHERE user_id = $1 AND status IN ('ESCROW_LOCKED', 'RELEASED', 'REFUNDED')
		ORDER BY created_at DESC;
	`, userID)
	if err != nil {
		return nil, nil, err
	}
	defer payRows.Close()

	activePayments := make([]models.OpenTripPayment, 0)
	for payRows.Next() {
		p, scanErr := scanOpenTripPayment(payRows)
		if scanErr == nil {
			activePayments = append(activePayments, p)
			if p.TripID != "" && (p.Status == PaymentStatusEscrowLocked || p.Status == PaymentStatusReleased) {
				tripSet[p.TripID] = struct{}{}
			}
		}
	}
	if err := payRows.Err(); err != nil {
		return nil, nil, err
	}

	joinedTripIDs := make([]string, 0, len(tripSet))
	for tripID := range tripSet {
		joinedTripIDs = append(joinedTripIDs, tripID)
	}
	sort.Strings(joinedTripIDs)

	return joinedTripIDs, activePayments, nil
}

func scanHostArrivalReport(s sqlScanner) (models.OpenTripArrivalReport, error) {
	var rep models.OpenTripArrivalReport
	var confirmedAt sql.NullTime
	err := s.Scan(
		&rep.TripID, &rep.HostUserID, &rep.Latitude, &rep.Longitude, &rep.DistanceMeters,
		&rep.Notes, &rep.PhotoURL, &rep.Status, &rep.ConfirmedByUserID, &rep.ConfirmedByName,
		&rep.ReleasedAmount, &rep.ReleasedCount, &rep.ReportedAt, &confirmedAt,
	)
	if err != nil {
		return rep, err
	}
	if confirmedAt.Valid {
		t := confirmedAt.Time
		rep.ConfirmedAt = &t
	}
	return rep, nil
}

func (r *postgresRepository) UpsertHostArrivalReport(report models.OpenTripArrivalReport) (*models.OpenTripArrivalReport, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, report.TripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID != report.HostUserID {
		return nil, ErrUnauthorizedHostArrival
	}

	var existingStatus string
	err = tx.QueryRow(`
		SELECT status
		FROM open_trip_arrival_reports
		WHERE trip_id = $1
		FOR UPDATE;
	`, report.TripID).Scan(&existingStatus)
	if err == nil {
		if existingStatus == ArrivalStatusReleased {
			return nil, ErrArrivalAlreadyReleased
		}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	if report.ReportedAt.IsZero() {
		report.ReportedAt = time.Now()
	}
	report.Status = ArrivalStatusPendingConfirm
	report.ConfirmedByUserID = ""
	report.ConfirmedByName = ""
	report.ReleasedAmount = 0
	report.ReleasedCount = 0
	report.ConfirmedAt = nil

	_, err = tx.Exec(`
		INSERT INTO open_trip_arrival_reports (
			trip_id, host_user_id, latitude, longitude, distance_meters, notes, photo_url,
			status, confirmed_by_user_id, confirmed_by_name, released_amount, released_count,
			reported_at, confirmed_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, '', '', 0, 0, $9, NULL)
		ON CONFLICT (trip_id) DO UPDATE SET
			host_user_id = EXCLUDED.host_user_id,
			latitude = EXCLUDED.latitude,
			longitude = EXCLUDED.longitude,
			distance_meters = EXCLUDED.distance_meters,
			notes = EXCLUDED.notes,
			photo_url = EXCLUDED.photo_url,
			status = EXCLUDED.status,
			confirmed_by_user_id = '',
			confirmed_by_name = '',
			released_amount = 0,
			released_count = 0,
			reported_at = EXCLUDED.reported_at,
			confirmed_at = NULL;
	`, report.TripID, report.HostUserID, report.Latitude, report.Longitude, report.DistanceMeters,
		report.Notes, report.PhotoURL, report.Status, report.ReportedAt)
	if err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return &report, nil
}

func (r *postgresRepository) ConfirmHostArrival(tripID, userID, fullName string) (*models.OpenTripArrivalReport, []models.OpenTripPayment, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	if ownerID == userID {
		return nil, nil, ErrHostCannotConfirmOwnArrival
	}

	payRows, err := tx.Query(`
		SELECT `+openTripPaymentSelectColumns+`
		FROM open_trip_payments
		WHERE trip_id = $1
		ORDER BY created_at ASC
		FOR UPDATE;
	`, tripID)
	if err != nil {
		return nil, nil, err
	}

	var allPayments []models.OpenTripPayment
	hasEscrowLocked := false
	hasReleased := false
	var fallbackPayName string
	for payRows.Next() {
		p, scanErr := scanOpenTripPayment(payRows)
		if scanErr != nil {
			_ = payRows.Close()
			return nil, nil, scanErr
		}
		allPayments = append(allPayments, p)
		if p.UserID == userID {
			if p.Status == PaymentStatusEscrowLocked {
				hasEscrowLocked = true
			} else if p.Status == PaymentStatusReleased {
				hasReleased = true
			}
			if fallbackPayName == "" && p.FullName != "" {
				fallbackPayName = p.FullName
			}
		}
	}
	if rowsErr := payRows.Err(); rowsErr != nil {
		_ = payRows.Close()
		return nil, nil, rowsErr
	}
	_ = payRows.Close()

	if !hasEscrowLocked && !hasReleased {
		return nil, nil, ErrParticipantNotEscrowLocked
	}

	report, err := scanHostArrivalReport(tx.QueryRow(`
		SELECT trip_id, host_user_id, latitude, longitude, distance_meters, notes, COALESCE(photo_url, ''),
		       status, COALESCE(confirmed_by_user_id, ''), COALESCE(confirmed_by_name, ''),
		       released_amount, released_count, reported_at, confirmed_at
		FROM open_trip_arrival_reports
		WHERE trip_id = $1
		FOR UPDATE;
	`, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrHostArrivalNotSubmitted
		}
		return nil, nil, err
	}
	if report.Status == ArrivalStatusReleased {
		return nil, nil, ErrHostArrivalAlreadyConfirmed
	}
	if !hasEscrowLocked {
		return nil, nil, ErrParticipantNotEscrowLocked
	}

	if fullName == "" {
		var dbFullName string
		if uErr := tx.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, userID).Scan(&dbFullName); uErr == nil && dbFullName != "" {
			fullName = dbFullName
		}
	}
	if fullName == "" {
		fullName = fallbackPayName
	}
	if fullName == "" {
		var partName string
		if pErr := tx.QueryRow(`
			SELECT COALESCE(full_name, '')
			FROM open_trip_participants
			WHERE trip_id = $1 AND user_id = $2;
		`, tripID, userID).Scan(&partName); pErr == nil && partName != "" {
			fullName = partName
		}
	}

	now := time.Now()
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, redeemed_at = $2
		WHERE trip_id = $3 AND status = $4;
	`, PaymentStatusReleased, now, tripID, PaymentStatusEscrowLocked)
	if err != nil {
		return nil, nil, err
	}

	updatedPayments := make([]models.OpenTripPayment, 0)
	var totalReleased float64
	for _, p := range allPayments {
		if p.Status == PaymentStatusEscrowLocked {
			p.Status = PaymentStatusReleased
			t := now
			p.RedeemedAt = &t
			totalReleased += p.Amount
			updatedPayments = append(updatedPayments, p)
		}
	}

	report.Status = ArrivalStatusReleased
	report.ConfirmedByUserID = userID
	report.ConfirmedByName = fullName
	report.ReleasedAmount = totalReleased
	report.ReleasedCount = len(updatedPayments)
	report.ConfirmedAt = &now

	_, err = tx.Exec(`
		UPDATE open_trip_arrival_reports
		SET status = $1, confirmed_by_user_id = $2, confirmed_by_name = $3,
		    released_amount = $4, released_count = $5, confirmed_at = $6
		WHERE trip_id = $7;
	`, report.Status, report.ConfirmedByUserID, report.ConfirmedByName,
		report.ReleasedAmount, report.ReleasedCount, report.ConfirmedAt, tripID)
	if err != nil {
		return nil, nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &report, updatedPayments, nil
}

func (r *postgresRepository) GetHostArrivalData(tripID string) (*models.SharedTrip, *models.OpenTripArrivalReport, []models.OpenTripPayment, error) {
	var trip models.SharedTrip
	err := r.db.QueryRow(`
		SELECT id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		       available_seats, cost_per_person, contact_wa, created_at
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(
		&trip.ID, &trip.UserID, &trip.Title, &trip.DestinationID, &trip.Category, &trip.DestinationRoute, &trip.DepartureDate,
		&trip.AvailableSeats, &trip.CostPerPerson, &trip.ContactWA, &trip.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, nil, err
	}

	var reportPtr *models.OpenTripArrivalReport
	rep, repErr := scanHostArrivalReport(r.db.QueryRow(`
		SELECT trip_id, host_user_id, latitude, longitude, distance_meters, notes, COALESCE(photo_url, ''),
		       status, COALESCE(confirmed_by_user_id, ''), COALESCE(confirmed_by_name, ''),
		       released_amount, released_count, reported_at, confirmed_at
		FROM open_trip_arrival_reports
		WHERE trip_id = $1;
	`, tripID))
	if repErr == nil {
		reportPtr = &rep
	} else if !errors.Is(repErr, sql.ErrNoRows) {
		return nil, nil, nil, repErr
	}

	payRows, err := r.db.Query(`
		SELECT `+openTripPaymentSelectColumns+`
		FROM open_trip_payments
		WHERE trip_id = $1
		ORDER BY created_at ASC;
	`, tripID)
	if err != nil {
		return nil, nil, nil, err
	}
	defer payRows.Close()

	payments := make([]models.OpenTripPayment, 0)
	for payRows.Next() {
		p, scanErr := scanOpenTripPayment(payRows)
		if scanErr != nil {
			return nil, nil, nil, scanErr
		}
		payments = append(payments, p)
	}
	if err := payRows.Err(); err != nil {
		return nil, nil, nil, err
	}

	return &trip, reportPtr, payments, nil
}

func sanitizeModuleCategories(moduleType string, raw []models.MasterCategory) []models.MasterCategory {
	hasCanonicalDest := false
	if moduleType == "destination" {
		for _, c := range raw {
			if strings.HasPrefix(c.ID, "cat-") {
				hasCanonicalDest = true
				break
			}
		}
	}

	seen := make(map[string]struct{}, len(raw))
	out := make([]models.MasterCategory, 0, len(raw))
	for _, c := range raw {
		if hasCanonicalDest && strings.HasPrefix(c.ID, "cat_dst_") {
			continue
		}
		name := strings.TrimSpace(c.Name)
		if name == "" {
			continue
		}
		key := strings.ToLower(name)
		if _, dup := seen[key]; dup {
			continue
		}
		seen[key] = struct{}{}
		c.Name = name
		out = append(out, c)
	}
	return out
}

func (r *postgresRepository) ListCategoriesByModule(moduleType string) ([]models.MasterCategory, error) {
	mt := strings.ToLower(strings.TrimSpace(moduleType))
	if mt == "" {
		return []models.MasterCategory{}, nil
	}

	rows, err := r.db.Query(`
		SELECT id, slug, name, module_type, COALESCE(description, ''), COALESCE(color_hex, ''), sort_order, is_active
		FROM categories
		WHERE module_type = $1 AND is_active = TRUE
		ORDER BY sort_order ASC, name ASC;
	`, mt)
	if err != nil {
		return defaultMasterCategories(mt), nil
	}
	defer rows.Close()

	list := make([]models.MasterCategory, 0)
	for rows.Next() {
		var c models.MasterCategory
		if scanErr := rows.Scan(
			&c.ID, &c.Slug, &c.Name, &c.ModuleType,
			&c.Description, &c.ColorHex, &c.SortOrder, &c.IsActive,
		); scanErr != nil {
			return nil, scanErr
		}
		list = append(list, c)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	list = sanitizeModuleCategories(mt, list)
	if len(list) == 0 {
		var totalRows int
		if cntErr := r.db.QueryRow(`SELECT COUNT(*) FROM categories WHERE module_type = $1;`, mt).Scan(&totalRows); cntErr == nil && totalRows > 0 {
			return []models.MasterCategory{}, nil
		}
		return defaultMasterCategories(mt), nil
	}
	return list, nil
}

func isPostgresUniqueViolation(err error) bool {
	var pqErr *pq.Error
	return errors.As(err, &pqErr) && string(pqErr.Code) == "23505"
}

func (r *postgresRepository) ListAllCategoriesByModule(moduleType string) ([]models.MasterCategory, error) {
	mt := strings.ToLower(strings.TrimSpace(moduleType))
	if mt == "" {
		return []models.MasterCategory{}, nil
	}

	rows, err := r.db.Query(`
		SELECT id, COALESCE(slug, ''), name, module_type, COALESCE(description, ''), COALESCE(color_hex, ''), sort_order, is_active
		FROM categories
		WHERE module_type = $1
		ORDER BY sort_order ASC, name ASC;
	`, mt)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	list := make([]models.MasterCategory, 0)
	for rows.Next() {
		var c models.MasterCategory
		if scanErr := rows.Scan(
			&c.ID, &c.Slug, &c.Name, &c.ModuleType,
			&c.Description, &c.ColorHex, &c.SortOrder, &c.IsActive,
		); scanErr != nil {
			return nil, scanErr
		}
		list = append(list, c)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return list, nil
}

func (r *postgresRepository) CreateMasterCategory(cat models.MasterCategory) (*models.MasterCategory, error) {
	mt := strings.ToLower(strings.TrimSpace(cat.ModuleType))
	if !isAllowedBE2CategoryModule(mt) {
		return nil, ErrInvalidCategoryModuleType
	}
	cat.ModuleType = mt
	if cat.ColorHex == "" {
		cat.ColorHex = "#2E7D32"
	}

	_, err := r.db.Exec(`
		INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order, is_active, created_at, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7, $8, NOW(), NOW());
	`, cat.ID, cat.Slug, cat.Name, cat.ModuleType, cat.Description, cat.ColorHex, cat.SortOrder, cat.IsActive)
	if err != nil {
		if isPostgresUniqueViolation(err) {
			return nil, ErrCategoryDuplicate
		}
		return nil, err
	}

	copyCat := cat
	return &copyCat, nil
}

func (r *postgresRepository) UpdateMasterCategory(id string, req UpdateCommunityCategoryRequest) (*models.MasterCategory, error) {
	targetID := strings.TrimSpace(id)
	var current models.MasterCategory
	err := r.db.QueryRow(`
		SELECT id, COALESCE(slug, ''), name, module_type, COALESCE(description, ''), COALESCE(color_hex, ''), sort_order, is_active
		FROM categories
		WHERE id = $1;
	`, targetID).Scan(
		&current.ID, &current.Slug, &current.Name, &current.ModuleType,
		&current.Description, &current.ColorHex, &current.SortOrder, &current.IsActive,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrCategoryNotFound
		}
		return nil, err
	}
	if !isAllowedBE2CategoryModule(current.ModuleType) {
		return nil, ErrCategoryForbiddenModule
	}

	if name := strings.TrimSpace(req.Name); name != "" {
		current.Name = name
	}
	if slug := strings.TrimSpace(req.Slug); slug != "" {
		current.Slug = slug
	}
	if req.Description != "" {
		current.Description = strings.TrimSpace(req.Description)
	}
	if req.ColorHex != "" {
		current.ColorHex = strings.TrimSpace(req.ColorHex)
	}
	if req.SortOrder != nil {
		current.SortOrder = *req.SortOrder
	}
	if req.IsActive != nil {
		current.IsActive = *req.IsActive
	}

	_, err = r.db.Exec(`
		UPDATE categories
		SET name = $1, slug = $2, description = $3, color_hex = $4, sort_order = $5, is_active = $6, updated_at = NOW()
		WHERE id = $7;
	`, current.Name, current.Slug, current.Description, current.ColorHex, current.SortOrder, current.IsActive, current.ID)
	if err != nil {
		if isPostgresUniqueViolation(err) {
			return nil, ErrCategoryDuplicate
		}
		return nil, err
	}

	return &current, nil
}

func (r *postgresRepository) SoftDeleteMasterCategory(id string) (*models.MasterCategory, error) {
	falseVal := false
	return r.UpdateMasterCategory(id, UpdateCommunityCategoryRequest{IsActive: &falseVal})
}

func nullableString(raw string) interface{} {
	if strings.TrimSpace(raw) == "" {
		return nil
	}
	return strings.TrimSpace(raw)
}

func (r *postgresRepository) GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error) {
	var hostUserID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	items := make([]models.OpenTripReadinessItem, 0)
	rows, err := r.db.Query(`
		SELECT r.id, r.trip_id, r.sort_order, r.title, COALESCE(r.description, ''),
		       COALESCE(r.category_id, ''), COALESCE(c.name, r.category, 'Logistik'),
		       r.is_done, r.created_at, r.updated_at
		FROM open_trip_readiness_items r
		LEFT JOIN categories c ON c.id = r.category_id
		WHERE r.trip_id = $1
		ORDER BY r.sort_order ASC, r.created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var item models.OpenTripReadinessItem
		if scanErr := rows.Scan(
			&item.ID, &item.TripID, &item.SortOrder, &item.Title,
			&item.Description, &item.CategoryID, &item.Category, &item.IsDone,
			&item.CreatedAt, &item.UpdatedAt,
		); scanErr != nil {
			return nil, scanErr
		}
		items = append(items, item)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	return &SharedTripReadinessResponse{
		TripID:     tripID,
		HostUserID: hostUserID,
		Readiness:  items,
		Summary:    computeReadinessSummary(items),
	}, nil
}

func (r *postgresRepository) ReplaceSharedTripReadiness(tripID, userID string, items []models.OpenTripReadinessItem) ([]models.OpenTripReadinessItem, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var hostUserID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if hostUserID != userID {
		return nil, ErrUnauthorizedReadiness
	}

	if _, err := tx.Exec(`DELETE FROM open_trip_readiness_items WHERE trip_id = $1;`, tripID); err != nil {
		return nil, err
	}

	now := time.Now()
	seenInBatch := make(map[string]bool, len(items))
	saved := make([]models.OpenTripReadinessItem, 0, len(items))
	for i, item := range items {
		item.ID = strings.TrimSpace(item.ID)
		if item.ID == "" || seenInBatch[item.ID] {
			item.ID = generateID("rdy")
		} else {
			var collides bool
			if err := tx.QueryRow(`
				SELECT EXISTS(
					SELECT 1 FROM open_trip_readiness_items
					WHERE id = $1 AND trip_id <> $2
				);
			`, item.ID, tripID).Scan(&collides); err != nil {
				return nil, err
			}
			if collides {
				item.ID = generateID("rdy")
			}
		}
		seenInBatch[item.ID] = true
		item.TripID = tripID
		item.SortOrder = i
		if strings.TrimSpace(item.Category) == "" {
			item.Category = "Logistik"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now

		_, err = tx.Exec(`
			INSERT INTO open_trip_readiness_items (
				id, trip_id, sort_order, title, description, category_id, category, is_done, created_at, updated_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
		`, item.ID, item.TripID, item.SortOrder, item.Title, item.Description,
			nullableString(item.CategoryID), item.Category, item.IsDone, item.CreatedAt, item.UpdatedAt)
		if err != nil {
			return nil, err
		}
		saved = append(saved, item)
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return saved, nil
}

func (r *postgresRepository) isPostgresTripParticipant(q interface {
	QueryRow(query string, args ...any) *sql.Row
}, tripID, userID string) (bool, string) {
	var fullName string
	err := q.QueryRow(`
		SELECT COALESCE(full_name, '')
		FROM open_trip_participants
		WHERE trip_id = $1 AND user_id = $2
		LIMIT 1;
	`, tripID, userID).Scan(&fullName)
	if err == nil {
		return true, fullName
	}

	err = q.QueryRow(`
		SELECT COALESCE(full_name, '')
		FROM open_trip_payments
		WHERE trip_id = $1 AND user_id = $2 AND status IN ('ESCROW_LOCKED', 'RELEASED')
		ORDER BY created_at DESC
		LIMIT 1;
	`, tripID, userID).Scan(&fullName)
	if err == nil {
		return true, fullName
	}
	return false, ""
}

func (r *postgresRepository) GetSharedTripPackingData(tripID, viewerUserID string) (*SharedTripPackingResponse, error) {
	var hostUserID string
	err := r.db.QueryRow(`SELECT user_id FROM open_trips WHERE id = $1;`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	items := make([]models.OpenTripPackingItem, 0)
	rows, err := r.db.Query(`
		SELECT p.id, p.trip_id, p.sort_order, p.item_name,
		       COALESCE(p.category_id, ''), COALESCE(c.name, p.category, 'Lainnya'),
		       COALESCE(p.notes, ''), p.is_required, p.created_at, p.updated_at
		FROM open_trip_packing_items p
		LEFT JOIN categories c ON c.id = p.category_id
		WHERE p.trip_id = $1
		ORDER BY p.sort_order ASC, p.created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var item models.OpenTripPackingItem
		if scanErr := rows.Scan(
			&item.ID, &item.TripID, &item.SortOrder, &item.ItemName,
			&item.CategoryID, &item.Category, &item.Notes, &item.IsRequired,
			&item.CreatedAt, &item.UpdatedAt,
		); scanErr != nil {
			return nil, scanErr
		}
		items = append(items, item)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	myChecks := make([]models.OpenTripPackingCheck, 0)
	var myConfirm *models.OpenTripPackingConfirmation
	if viewerUserID != "" {
		chkRows, err := r.db.Query(`
			SELECT item_id, trip_id, user_id, is_packed, checked_at
			FROM open_trip_packing_checks
			WHERE trip_id = $1 AND user_id = $2;
		`, tripID, viewerUserID)
		if err != nil {
			return nil, err
		}
		defer chkRows.Close()
		for chkRows.Next() {
			var chk models.OpenTripPackingCheck
			if scanErr := chkRows.Scan(&chk.ItemID, &chk.TripID, &chk.UserID, &chk.IsPacked, &chk.CheckedAt); scanErr == nil {
				myChecks = append(myChecks, chk)
			}
		}

		var conf models.OpenTripPackingConfirmation
		var confirmedAt sql.NullTime
		err = r.db.QueryRow(`
			SELECT trip_id, user_id, COALESCE(full_name, ''), status, COALESCE(disclaimer_text, ''), confirmed_at, updated_at
			FROM open_trip_packing_confirmations
			WHERE trip_id = $1 AND user_id = $2;
		`, tripID, viewerUserID).Scan(
			&conf.TripID, &conf.UserID, &conf.FullName, &conf.Status,
			&conf.DisclaimerText, &confirmedAt, &conf.UpdatedAt,
		)
		if err == nil {
			if confirmedAt.Valid {
				t := confirmedAt.Time
				conf.ConfirmedAt = &t
			}
			myConfirm = &conf
		} else if !errors.Is(err, sql.ErrNoRows) {
			return nil, err
		}
	}

	resp := &SharedTripPackingResponse{
		TripID:         tripID,
		HostUserID:     hostUserID,
		Items:          items,
		MyChecks:       myChecks,
		MyConfirmation: myConfirm,
	}

	if viewerUserID != "" && viewerUserID == hostUserID {
		totalReq, totalOpt := 0, 0
		reqMap := make(map[string]bool, len(items))
		for _, item := range items {
			reqMap[item.ID] = item.IsRequired
			if item.IsRequired {
				totalReq++
			} else {
				totalOpt++
			}
		}

		// Kumpulkan seluruh peserta terdaftar (participants + payments aktif)
		type pInfo struct {
			userID   string
			fullName string
		}
		pOrder := make([]string, 0)
		pSeen := make(map[string]pInfo)

		partRows, err := r.db.Query(`
			SELECT user_id, COALESCE(full_name, '')
			FROM open_trip_participants
			WHERE trip_id = $1
			ORDER BY joined_at ASC;
		`, tripID)
		if err == nil {
			defer partRows.Close()
			for partRows.Next() {
				var uid, name string
				if partRows.Scan(&uid, &name) == nil && uid != "" {
					if _, exists := pSeen[uid]; !exists {
						pSeen[uid] = pInfo{userID: uid, fullName: name}
						pOrder = append(pOrder, uid)
					}
				}
			}
		}

		payPartRows, err := r.db.Query(`
			SELECT user_id, COALESCE(full_name, '')
			FROM open_trip_payments
			WHERE trip_id = $1 AND status IN ('ESCROW_LOCKED', 'RELEASED')
			ORDER BY created_at ASC;
		`, tripID)
		if err == nil {
			defer payPartRows.Close()
			for payPartRows.Next() {
				var uid, name string
				if payPartRows.Scan(&uid, &name) == nil && uid != "" {
					if _, exists := pSeen[uid]; !exists {
						pSeen[uid] = pInfo{userID: uid, fullName: name}
						pOrder = append(pOrder, uid)
					}
				}
			}
		}

		// Ambil semua centang is_packed = TRUE untuk trip ini
		checksByUser := make(map[string]map[string]bool)
		allChkRows, err := r.db.Query(`
			SELECT user_id, item_id
			FROM open_trip_packing_checks
			WHERE trip_id = $1 AND is_packed = TRUE;
		`, tripID)
		if err == nil {
			defer allChkRows.Close()
			for allChkRows.Next() {
				var uid, itemID string
				if allChkRows.Scan(&uid, &itemID) == nil {
					if checksByUser[uid] == nil {
						checksByUser[uid] = make(map[string]bool)
					}
					checksByUser[uid][itemID] = true
				}
			}
		}

		// Ambil semua konfirmasi untuk trip ini
		confByUser := make(map[string]models.OpenTripPackingConfirmation)
		allConfRows, err := r.db.Query(`
			SELECT user_id, COALESCE(full_name, ''), status, confirmed_at
			FROM open_trip_packing_confirmations
			WHERE trip_id = $1;
		`, tripID)
		if err == nil {
			defer allConfRows.Close()
			for allConfRows.Next() {
				var c models.OpenTripPackingConfirmation
				var confirmedAt sql.NullTime
				if allConfRows.Scan(&c.UserID, &c.FullName, &c.Status, &confirmedAt) == nil {
					if confirmedAt.Valid {
						t := confirmedAt.Time
						c.ConfirmedAt = &t
					}
					confByUser[c.UserID] = c
				}
			}
		}

		summaries := make([]ParticipantPackingSummary, 0, len(pOrder))
		for _, uid := range pOrder {
			info := pSeen[uid]
			checkedReq, checkedOpt := 0, 0
			for itemID := range checksByUser[uid] {
				if isReq, exists := reqMap[itemID]; exists {
					if isReq {
						checkedReq++
					} else {
						checkedOpt++
					}
				}
			}
			status := PackingConfirmStatusIncomplete
			var confirmedAt *time.Time
			name := strings.TrimSpace(info.fullName)
			if c, ok := confByUser[uid]; ok {
				status = c.Status
				confirmedAt = c.ConfirmedAt
				if name == "" {
					name = strings.TrimSpace(c.FullName)
				}
			}
			if name == "" {
				name = uid
			}
			summaries = append(summaries, ParticipantPackingSummary{
				UserID:          uid,
				FullName:        name,
				CheckedRequired: checkedReq,
				TotalRequired:   totalReq,
				CheckedOptional: checkedOpt,
				TotalOptional:   totalOpt,
				Status:          status,
				ConfirmedAt:     confirmedAt,
			})
		}
		resp.ParticipantSummaries = summaries
	}

	return resp, nil
}

func (r *postgresRepository) UpsertSharedTripPackingItems(tripID, hostUserID string, items []models.OpenTripPackingItem) ([]models.OpenTripPackingItem, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`SELECT user_id FROM open_trips WHERE id = $1 FOR UPDATE;`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID != hostUserID {
		return nil, ErrUnauthorizedPackingManage
	}

	// Kumpulkan ID eksisting untuk preservasi centang peserta
	existingIDs := make(map[string]bool)
	exRows, err := tx.Query(`SELECT id FROM open_trip_packing_items WHERE trip_id = $1;`, tripID)
	if err != nil {
		return nil, err
	}
	for exRows.Next() {
		var eid string
		if exRows.Scan(&eid) == nil {
			existingIDs[eid] = true
		}
	}
	exRows.Close()

	now := time.Now()
	keptIDs := make(map[string]bool, len(items))
	saved := make([]models.OpenTripPackingItem, 0, len(items))
	for i, item := range items {
		itemID := strings.TrimSpace(item.ID)
		if itemID == "" {
			itemID = generateID("pck")
		}
		item.ID = itemID
		item.TripID = tripID
		item.SortOrder = i
		if strings.TrimSpace(item.Category) == "" {
			item.Category = "Lainnya"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now
		keptIDs[itemID] = true

		if existingIDs[itemID] {
			_, err = tx.Exec(`
				UPDATE open_trip_packing_items
				SET sort_order = $1, item_name = $2, category_id = $3, category = $4,
				    notes = $5, is_required = $6, updated_at = $7
				WHERE id = $8 AND trip_id = $9;
			`, item.SortOrder, item.ItemName, nullableString(item.CategoryID), item.Category,
				item.Notes, item.IsRequired, item.UpdatedAt, item.ID, tripID)
		} else {
			_, err = tx.Exec(`
				INSERT INTO open_trip_packing_items (
					id, trip_id, sort_order, item_name, category_id, category, notes, is_required, created_at, updated_at
				) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
			`, item.ID, item.TripID, item.SortOrder, item.ItemName, nullableString(item.CategoryID),
				item.Category, item.Notes, item.IsRequired, item.CreatedAt, item.UpdatedAt)
		}
		if err != nil {
			return nil, err
		}
		saved = append(saved, item)
	}

	// Hapus HANYA item yang dihapus oleh Host
	for oldID := range existingIDs {
		if !keptIDs[oldID] {
			if _, err := tx.Exec(`DELETE FROM open_trip_packing_items WHERE id = $1 AND trip_id = $2;`, oldID, tripID); err != nil {
				return nil, err
			}
		}
	}

	// Turunkan status CONFIRMED -> NEEDS_RECONFIRM untuk peserta yang belum mencentang item Wajib baru
	_, err = tx.Exec(`
		UPDATE open_trip_packing_confirmations conf
		SET status = $1, updated_at = $2
		WHERE conf.trip_id = $3
		  AND conf.status = $4
		  AND EXISTS (
			SELECT 1
			FROM open_trip_packing_items pi
			WHERE pi.trip_id = conf.trip_id
			  AND pi.is_required = TRUE
			  AND NOT EXISTS (
				SELECT 1
				FROM open_trip_packing_checks pc
				WHERE pc.item_id = pi.id
				  AND pc.user_id = conf.user_id
				  AND pc.is_packed = TRUE
			  )
		  );
	`, PackingConfirmStatusNeedsReconf, now, tripID, PackingConfirmStatusConfirmed)
	if err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return saved, nil
}

func (r *postgresRepository) ToggleParticipantPackingCheck(tripID, userID, itemID string, isPacked bool) (*models.OpenTripPackingCheck, *models.OpenTripPackingConfirmation, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var hostUserID string
	err = tx.QueryRow(`SELECT user_id FROM open_trips WHERE id = $1;`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	if hostUserID == userID {
		return nil, nil, ErrHostCannotCheckPacking
	}
	if ok, _ := r.isPostgresTripParticipant(tx, tripID, userID); !ok {
		return nil, nil, ErrPackingNotParticipant
	}

	var isRequired bool
	err = tx.QueryRow(`SELECT is_required FROM open_trip_packing_items WHERE id = $1 AND trip_id = $2;`, itemID, tripID).Scan(&isRequired)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrPackingItemNotFound
		}
		return nil, nil, err
	}

	now := time.Now()
	_, err = tx.Exec(`
		INSERT INTO open_trip_packing_checks (item_id, trip_id, user_id, is_packed, checked_at)
		VALUES ($1, $2, $3, $4, $5)
		ON CONFLICT (item_id, user_id) DO UPDATE
		SET is_packed = EXCLUDED.is_packed, checked_at = EXCLUDED.checked_at;
	`, itemID, tripID, userID, isPacked, now)
	if err != nil {
		return nil, nil, err
	}

	if !isPacked && isRequired {
		_, err = tx.Exec(`
			UPDATE open_trip_packing_confirmations
			SET status = $1, updated_at = $2
			WHERE trip_id = $3 AND user_id = $4 AND status = $5;
		`, PackingConfirmStatusNeedsReconf, now, tripID, userID, PackingConfirmStatusConfirmed)
		if err != nil {
			return nil, nil, err
		}
	}

	var confPtr *models.OpenTripPackingConfirmation
	var conf models.OpenTripPackingConfirmation
	var confirmedAt sql.NullTime
	err = tx.QueryRow(`
		SELECT trip_id, user_id, COALESCE(full_name, ''), status, COALESCE(disclaimer_text, ''), confirmed_at, updated_at
		FROM open_trip_packing_confirmations
		WHERE trip_id = $1 AND user_id = $2;
	`, tripID, userID).Scan(
		&conf.TripID, &conf.UserID, &conf.FullName, &conf.Status,
		&conf.DisclaimerText, &confirmedAt, &conf.UpdatedAt,
	)
	if err == nil {
		if confirmedAt.Valid {
			t := confirmedAt.Time
			conf.ConfirmedAt = &t
		}
		confPtr = &conf
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &models.OpenTripPackingCheck{
		ItemID:    itemID,
		TripID:    tripID,
		UserID:    userID,
		IsPacked:  isPacked,
		CheckedAt: now,
	}, confPtr, nil
}

func (r *postgresRepository) ConfirmParticipantPacking(tripID, userID, fullName, disclaimer string) (*models.OpenTripPackingConfirmation, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var hostUserID string
	err = tx.QueryRow(`SELECT user_id FROM open_trips WHERE id = $1;`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if hostUserID == userID {
		return nil, ErrHostCannotCheckPacking
	}
	ok, knownName := r.isPostgresTripParticipant(tx, tripID, userID)
	if !ok {
		return nil, ErrPackingNotParticipant
	}

	var totalItems int
	if err := tx.QueryRow(`SELECT COUNT(*) FROM open_trip_packing_items WHERE trip_id = $1;`, tripID).Scan(&totalItems); err != nil {
		return nil, err
	}
	if totalItems == 0 {
		return nil, ErrPackingListEmpty
	}

	var uncheckedRequired int
	err = tx.QueryRow(`
		SELECT COUNT(*)
		FROM open_trip_packing_items pi
		WHERE pi.trip_id = $1
		  AND pi.is_required = TRUE
		  AND NOT EXISTS (
			SELECT 1
			FROM open_trip_packing_checks pc
			WHERE pc.item_id = pi.id
			  AND pc.user_id = $2
			  AND pc.is_packed = TRUE
		  );
	`, tripID, userID).Scan(&uncheckedRequired)
	if err != nil {
		return nil, err
	}
	if uncheckedRequired > 0 {
		return nil, ErrPackingIncompleteRequired
	}

	resolvedName := strings.TrimSpace(fullName)
	if resolvedName == "" {
		resolvedName = knownName
	}
	now := time.Now()
	_, err = tx.Exec(`
		INSERT INTO open_trip_packing_confirmations (trip_id, user_id, full_name, status, disclaimer_text, confirmed_at, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6, $7)
		ON CONFLICT (trip_id, user_id) DO UPDATE
		SET full_name = EXCLUDED.full_name,
		    status = EXCLUDED.status,
		    disclaimer_text = EXCLUDED.disclaimer_text,
		    confirmed_at = EXCLUDED.confirmed_at,
		    updated_at = EXCLUDED.updated_at;
	`, tripID, userID, resolvedName, PackingConfirmStatusConfirmed, disclaimer, now, now)
	if err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return &models.OpenTripPackingConfirmation{
		TripID:         tripID,
		UserID:         userID,
		FullName:       resolvedName,
		Status:         PackingConfirmStatusConfirmed,
		DisclaimerText: disclaimer,
		ConfirmedAt:    &now,
		UpdatedAt:      now,
	}, nil
}


func (r *postgresRepository) UpsertOrganizerKYC(kyc models.OpenTripOrganizerKYC) (*models.OpenTripOrganizerKYC, error) {
	now := time.Now()
	if kyc.CreatedAt.IsZero() {
		kyc.CreatedAt = now
	}
	kyc.UpdatedAt = now
	if strings.TrimSpace(kyc.KYCStatus) == "" {
		kyc.KYCStatus = VerificationStatusPendingAdmin
	}

	_, err := r.db.Exec(`
		INSERT INTO open_trip_organizer_kyc (
			user_id, full_name, phone_wa, social_media, experience_years,
			license_number, ktp_photo_url, license_photo_url, kyc_status,
			rejection_reason, verified_by, verified_at, created_at, updated_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14)
		ON CONFLICT (user_id) DO UPDATE SET
			full_name = CASE WHEN EXCLUDED.full_name <> '' THEN EXCLUDED.full_name ELSE open_trip_organizer_kyc.full_name END,
			phone_wa = CASE WHEN EXCLUDED.phone_wa <> '' THEN EXCLUDED.phone_wa ELSE open_trip_organizer_kyc.phone_wa END,
			social_media = CASE WHEN EXCLUDED.social_media <> '' THEN EXCLUDED.social_media ELSE open_trip_organizer_kyc.social_media END,
			experience_years = CASE WHEN EXCLUDED.experience_years <> '' THEN EXCLUDED.experience_years ELSE open_trip_organizer_kyc.experience_years END,
			license_number = CASE WHEN EXCLUDED.license_number <> '' THEN EXCLUDED.license_number ELSE open_trip_organizer_kyc.license_number END,
			ktp_photo_url = CASE WHEN EXCLUDED.ktp_photo_url <> '' THEN EXCLUDED.ktp_photo_url ELSE open_trip_organizer_kyc.ktp_photo_url END,
			license_photo_url = CASE WHEN EXCLUDED.license_photo_url <> '' THEN EXCLUDED.license_photo_url ELSE open_trip_organizer_kyc.license_photo_url END,
			kyc_status = CASE WHEN open_trip_organizer_kyc.kyc_status = 'APPROVED' THEN 'APPROVED' ELSE EXCLUDED.kyc_status END,
			rejection_reason = '',
			updated_at = EXCLUDED.updated_at;
	`,
		kyc.UserID, kyc.FullName, kyc.PhoneWA, kyc.SocialMedia, kyc.ExperienceYears,
		kyc.LicenseNumber, kyc.KTPPhotoURL, kyc.LicensePhotoURL, kyc.KYCStatus,
		kyc.RejectionReason, kyc.VerifiedBy, kyc.VerifiedAt, kyc.CreatedAt, kyc.UpdatedAt,
	)
	if err != nil {
		return nil, err
	}
	return r.GetOrganizerKYC(kyc.UserID)
}

func (r *postgresRepository) GetOrganizerKYC(userID string) (*models.OpenTripOrganizerKYC, error) {
	var k models.OpenTripOrganizerKYC
	var verifiedAt sql.NullTime
	err := r.db.QueryRow(`
		SELECT user_id, COALESCE(full_name, ''), COALESCE(phone_wa, ''), COALESCE(social_media, ''),
		       COALESCE(experience_years, ''), COALESCE(license_number, ''),
		       COALESCE(ktp_photo_url, ''), COALESCE(license_photo_url, ''),
		       COALESCE(kyc_status, 'PENDING_ADMIN'), COALESCE(rejection_reason, ''),
		       COALESCE(verified_by, ''), verified_at, created_at, updated_at
		FROM open_trip_organizer_kyc
		WHERE user_id = $1;
	`, userID).Scan(
		&k.UserID, &k.FullName, &k.PhoneWA, &k.SocialMedia,
		&k.ExperienceYears, &k.LicenseNumber,
		&k.KTPPhotoURL, &k.LicensePhotoURL,
		&k.KYCStatus, &k.RejectionReason,
		&k.VerifiedBy, &verifiedAt, &k.CreatedAt, &k.UpdatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil
		}
		return nil, err
	}
	if verifiedAt.Valid {
		t := verifiedAt.Time
		k.VerifiedAt = &t
	}
	return &k, nil
}

func (r *postgresRepository) ListAdminOpenTripsWithKYC(statusFilter string) ([]AdminOpenTripModerationItem, error) {
	filter := strings.ToUpper(strings.TrimSpace(statusFilter))
	var rows *sql.Rows
	var err error
	if filter != "" {
		rows, err = r.db.Query(
			`SELECT `+openTripSelectColumns+` FROM open_trips WHERE UPPER(COALESCE(verification_status, 'APPROVED')) = $1 ORDER BY created_at DESC;`,
			filter,
		)
	} else {
		rows, err = r.db.Query(
			`SELECT ` + openTripSelectColumns + ` FROM open_trips ORDER BY created_at DESC;`,
		)
	}
	if err != nil {
		return nil, err
	}

	trips := make([]models.SharedTrip, 0)
	tripIDs := make([]string, 0)
	userIDSet := make(map[string]struct{})
	userIDs := make([]string, 0)
	for rows.Next() {
		trip, scanErr := scanSharedTrip(rows)
		if scanErr != nil {
			continue
		}
		populateTripQuota(&trip)
		trips = append(trips, trip)
		tripIDs = append(tripIDs, trip.ID)
		uid := strings.TrimSpace(trip.UserID)
		if uid != "" {
			if _, seen := userIDSet[uid]; !seen {
				userIDSet[uid] = struct{}{}
				userIDs = append(userIDs, uid)
			}
		}
	}
	_ = rows.Close()

	// Batch load seluruh KYC organizer dalam 1 query (Anti N+1 & menghindari deadlock cursor)
	kycByUser := make(map[string]*models.OpenTripOrganizerKYC, len(userIDs))
	if len(userIDs) > 0 {
		kRows, kErr := r.db.Query(`
			SELECT user_id, full_name, phone_wa, social_media, experience_years, license_number,
				ktp_photo_url, license_photo_url, kyc_status, rejection_reason, verified_by,
				verified_at, created_at, updated_at
			FROM open_trip_organizer_kyc
			WHERE user_id = ANY($1);
		`, pq.Array(userIDs))
		if kErr == nil {
			for kRows.Next() {
				var k models.OpenTripOrganizerKYC
				var verifiedAt sql.NullTime
				if sErr := kRows.Scan(
					&k.UserID, &k.FullName, &k.PhoneWA, &k.SocialMedia, &k.ExperienceYears, &k.LicenseNumber,
					&k.KTPPhotoURL, &k.LicensePhotoURL, &k.KYCStatus, &k.RejectionReason, &k.VerifiedBy,
					&verifiedAt, &k.CreatedAt, &k.UpdatedAt,
				); sErr == nil {
					if verifiedAt.Valid {
						t := verifiedAt.Time
						k.VerifiedAt = &t
					}
					cp := k
					kycByUser[k.UserID] = &cp
				}
			}
			_ = kRows.Close()
		}
	}

	// Batch load agregasi Escrow & Roster peserta per trip (2 query, Anti N+1)
	type escrowAgg struct {
		amount float64
		status string
	}
	escrowByTrip := make(map[string]escrowAgg, len(tripIDs))
	participantsByTrip := make(map[string][]models.OpenTripParticipant, len(tripIDs))
	if len(tripIDs) > 0 {
		eRows, eErr := r.db.Query(`
			SELECT trip_id,
			       COALESCE(SUM(CASE WHEN status IN ('ESCROW_LOCKED', 'RELEASED') THEN amount ELSE 0 END), 0),
			       COALESCE(BOOL_OR(status = 'ESCROW_LOCKED'), FALSE),
			       COALESCE(BOOL_OR(status = 'RELEASED'), FALSE)
			FROM open_trip_payments
			WHERE trip_id = ANY($1)
			GROUP BY trip_id;
		`, pq.Array(tripIDs))
		if eErr != nil {
			log.Printf("[community WARN] ListAdminOpenTripsWithKYC agregasi escrow gagal: %v", eErr)
		} else {
			for eRows.Next() {
				var tid string
				var amt float64
				var hasLocked, hasReleased bool
				if sErr := eRows.Scan(&tid, &amt, &hasLocked, &hasReleased); sErr == nil {
					st := "DITAHAN_DI_ESCROW"
					if !hasLocked && hasReleased {
						st = "DICAIRKAN_KE_PENYELENGGARA"
					}
					escrowByTrip[tid] = escrowAgg{amount: amt, status: st}
				}
			}
			_ = eRows.Close()
		}

		pRows, pErr := r.db.Query(`
			SELECT p.trip_id, p.user_id,
			       COALESCE(p.full_name, ''),
			       COALESCE(p.phone_number, ''),
			       COALESCE(pay.booking_code, ''),
			       COALESCE(pay.qr_ticket_code, ''),
			       COALESCE(pay.seats, 1),
			       COALESCE(pay.payment_method, ''),
			       COALESCE(pay.amount, 0),
			       COALESCE(NULLIF(p.emergency_contact, ''), COALESCE(pay.emergency_contact, '')),
			       COALESCE(NULLIF(p.special_notes, ''), COALESCE(pay.special_notes, '')),
			       p.joined_at
			FROM open_trip_participants p
			LEFT JOIN LATERAL (
				SELECT booking_code, qr_ticket_code, seats, payment_method, amount, emergency_contact, special_notes
				FROM open_trip_payments
				WHERE trip_id = p.trip_id
				  AND user_id = p.user_id
				  AND status IN ('ESCROW_LOCKED', 'RELEASED')
				ORDER BY COALESCE(paid_at, created_at) DESC
				LIMIT 1
			) pay ON TRUE
			WHERE p.trip_id = ANY($1)
			ORDER BY p.joined_at ASC;
		`, pq.Array(tripIDs))
		if pErr != nil {
			log.Printf("[community WARN] ListAdminOpenTripsWithKYC batch participants gagal: %v", pErr)
		} else {
			for pRows.Next() {
				var tid string
				var p models.OpenTripParticipant
				if sErr := pRows.Scan(
					&tid, &p.UserID, &p.FullName, &p.PhoneNumber,
					&p.BookingCode, &p.QRTicketCode, &p.SeatCount,
					&p.PaymentMethod, &p.TotalPaid,
					&p.EmergencyContact, &p.SpecialNotes,
					&p.JoinedAt,
				); sErr == nil {
					participantsByTrip[tid] = append(participantsByTrip[tid], p)
				}
			}
			_ = pRows.Close()
		}
	}

	items := make([]AdminOpenTripModerationItem, 0, len(trips))
	for _, trip := range trips {
		esc, ok := escrowByTrip[trip.ID]
		if !ok {
			esc = escrowAgg{amount: 0, status: "DITAHAN_DI_ESCROW"}
		}
		roster := participantsByTrip[trip.ID]
		if roster == nil {
			roster = make([]models.OpenTripParticipant, 0)
		}
		items = append(items, AdminOpenTripModerationItem{
			Trip:            trip,
			KYC:             kycByUser[trip.UserID],
			EscrowAmountIDR: esc.amount,
			EscrowStatus:    esc.status,
			Participants:    roster,
		})
	}
	return items, nil
}

func (r *postgresRepository) ListAllAdminOpenTripPayments(tripIDFilter, statusFilter string) ([]AdminOpenTripPaymentItem, error) {
	tid := strings.TrimSpace(tripIDFilter)
	st := strings.ToUpper(strings.TrimSpace(statusFilter))
	rows, err := r.db.Query(`
		SELECT p.id, p.booking_code, p.trip_id, p.user_id, COALESCE(p.full_name, ''), COALESCE(p.phone_number, ''),
		       COALESCE(p.emergency_contact, ''), COALESCE(p.special_notes, ''),
		       p.seats, p.amount, p.payment_method, p.status, COALESCE(p.qr_ticket_code, ''),
		       p.paid_at, p.redeemed_at, p.refunded_at, p.created_at,
		       COALESCE(t.title, ''), COALESCE(t.destination_route, '')
		FROM open_trip_payments p
		LEFT JOIN open_trips t ON t.id = p.trip_id
		WHERE ($1 = '' OR p.trip_id = $1)
		  AND ($2 = '' OR UPPER(p.status) = $2)
		ORDER BY COALESCE(p.paid_at, p.created_at) DESC;
	`, tid, st)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	result := make([]AdminOpenTripPaymentItem, 0)
	for rows.Next() {
		var item AdminOpenTripPaymentItem
		var paidAt, redeemedAt, refundedAt sql.NullTime
		if scanErr := rows.Scan(
			&item.ID, &item.BookingCode, &item.TripID, &item.UserID, &item.FullName, &item.PhoneNumber,
			&item.EmergencyContact, &item.SpecialNotes,
			&item.Seats, &item.Amount, &item.PaymentMethod, &item.Status, &item.QRTicketCode,
			&paidAt, &redeemedAt, &refundedAt, &item.CreatedAt,
			&item.TripTitle, &item.DestinationRoute,
		); scanErr != nil {
			continue
		}
		if paidAt.Valid {
			t := paidAt.Time
			item.PaidAt = &t
		}
		if redeemedAt.Valid {
			t := redeemedAt.Time
			item.RedeemedAt = &t
		}
		if refundedAt.Valid {
			t := refundedAt.Time
			item.RefundedAt = &t
		}
		result = append(result, item)
	}
	return result, nil
}

func (r *postgresRepository) VerifyOpenTrip(tripID, action, rejectionReason, adminID string) (*models.SharedTrip, *models.OpenTripOrganizerKYC, error) {
	normAction := strings.ToLower(strings.TrimSpace(action))
	var nextStatus string
	reason := strings.TrimSpace(rejectionReason)
	switch normAction {
	case "approve":
		nextStatus = VerificationStatusApproved
		reason = ""
	case "reject":
		if reason == "" {
			return nil, nil, ErrRejectionReasonRequired
		}
		nextStatus = VerificationStatusRejected
	default:
		return nil, nil, ErrInvalidVerifyAction
	}

	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	trip, err := scanSharedTrip(tx.QueryRow(`
		UPDATE open_trips
		SET verification_status = $2,
		    admin_rejection_reason = $3
		WHERE id = $1
		RETURNING `+openTripSelectColumns+`;
	`, tripID, nextStatus, reason))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}

	now := time.Now()
	if _, err := tx.Exec(`
		UPDATE open_trip_organizer_kyc
		SET kyc_status = CASE WHEN $2 = 'REJECTED' AND kyc_status = 'APPROVED' THEN 'APPROVED' ELSE $2 END,
		    rejection_reason = CASE WHEN $2 = 'REJECTED' AND kyc_status = 'APPROVED' THEN '' ELSE $3 END,
		    verified_by = CASE WHEN $2 = 'REJECTED' AND kyc_status = 'APPROVED' THEN verified_by ELSE $4 END,
		    verified_at = CASE WHEN $2 = 'REJECTED' AND kyc_status = 'APPROVED' THEN verified_at ELSE $5 END,
		    updated_at = $5
		WHERE user_id = $1;
	`, trip.UserID, nextStatus, reason, strings.TrimSpace(adminID), now); err != nil {
		return nil, nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	kyc, _ := r.GetOrganizerKYC(trip.UserID)
	return &trip, kyc, nil
}

func (r *postgresRepository) GetUserFinalizedTripIDs(userID string) ([]string, error) {
	rows, err := r.db.Query(`
		SELECT trip_id
		FROM open_trip_packing_confirmations
		WHERE user_id = $1 AND status = $2
		ORDER BY trip_id ASC;
	`, userID, PackingConfirmStatusConfirmed)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	ids := make([]string, 0)
	for rows.Next() {
		var tid string
		if scanErr := rows.Scan(&tid); scanErr == nil && tid != "" {
			ids = append(ids, tid)
		}
	}
	return ids, nil
}

func (r *postgresRepository) GetUserReviewedTripIDs(userID string) ([]string, error) {
	rows, err := r.db.Query(`
		SELECT trip_id
		FROM open_trip_organizer_reviews
		WHERE reviewer_user_id = $1
		ORDER BY trip_id ASC;
	`, userID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	ids := make([]string, 0)
	for rows.Next() {
		var tid string
		if scanErr := rows.Scan(&tid); scanErr == nil && tid != "" {
			ids = append(ids, tid)
		}
	}
	return ids, nil
}

func (r *postgresRepository) CreateOrganizerReview(review models.OpenTripOrganizerReview) (*models.OpenTripOrganizerReview, error) {
	var organizerUserID string
	err := r.db.QueryRow(`SELECT user_id FROM open_trips WHERE id = $1;`, review.TripID).Scan(&organizerUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if organizerUserID == review.ReviewerUserID {
		return nil, ErrHostCannotReviewSelf
	}

	var fallbackName string
	err = r.db.QueryRow(`
		SELECT COALESCE(full_name, '')
		FROM open_trip_payments
		WHERE trip_id = $1 AND user_id = $2 AND status = $3
		ORDER BY COALESCE(redeemed_at, paid_at, created_at) DESC
		LIMIT 1;
	`, review.TripID, review.ReviewerUserID, PaymentStatusReleased).Scan(&fallbackName)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrOrganizerReviewNotEligible
		}
		return nil, err
	}
	if strings.TrimSpace(review.ReviewerName) == "" {
		review.ReviewerName = strings.TrimSpace(fallbackName)
	}

	review.ID = generateID("orgrev")
	review.OrganizerUserID = organizerUserID
	if review.Tags == nil {
		review.Tags = []string{}
	}
	review.CreatedAt = time.Now()

	res, err := r.db.Exec(`
		INSERT INTO open_trip_organizer_reviews (
			id, trip_id, organizer_user_id, reviewer_user_id, reviewer_name,
			rating, comment, tags, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8::jsonb, $9)
		ON CONFLICT (trip_id, reviewer_user_id) DO NOTHING;
	`, review.ID, review.TripID, review.OrganizerUserID, review.ReviewerUserID,
		review.ReviewerName, review.Rating, review.Comment,
		marshalJSONStringSlice(review.Tags), review.CreatedAt)
	if err != nil {
		return nil, err
	}
	if affected, aErr := res.RowsAffected(); aErr == nil && affected == 0 {
		return nil, ErrOrganizerReviewDuplicate
	}

	return &review, nil
}

func (r *postgresRepository) GetOrganizerReviews(organizerUserID string) ([]models.OpenTripOrganizerReview, float64, int, int, error) {
	rows, err := r.db.Query(`
		SELECT id, trip_id, organizer_user_id, reviewer_user_id,
		       COALESCE(reviewer_name, ''), rating, COALESCE(comment, ''),
		       COALESCE(tags, '[]'::jsonb), created_at
		FROM open_trip_organizer_reviews
		WHERE organizer_user_id = $1
		ORDER BY created_at DESC;
	`, organizerUserID)
	if err != nil {
		return nil, 0, 0, 0, err
	}
	defer rows.Close()

	reviews := make([]models.OpenTripOrganizerReview, 0)
	var sum int
	for rows.Next() {
		var rev models.OpenTripOrganizerReview
		var tagsRaw []byte
		if scanErr := rows.Scan(
			&rev.ID, &rev.TripID, &rev.OrganizerUserID, &rev.ReviewerUserID,
			&rev.ReviewerName, &rev.Rating, &rev.Comment, &tagsRaw, &rev.CreatedAt,
		); scanErr == nil {
			if len(tagsRaw) > 0 {
				_ = json.Unmarshal(tagsRaw, &rev.Tags)
			}
			if rev.Tags == nil {
				rev.Tags = []string{}
			}
			reviews = append(reviews, rev)
			sum += rev.Rating
		}
	}

	avg := 0.0
	if len(reviews) > 0 {
		avg = float64(int((float64(sum)/float64(len(reviews)))*100+0.5)) / 100
	}

	var completedTrips int
	_ = r.db.QueryRow(`
		SELECT COUNT(DISTINCT p.trip_id)
		FROM open_trips t
		INNER JOIN open_trip_payments p ON p.trip_id = t.id
		WHERE t.user_id = $1 AND p.status = 'RELEASED';
	`, organizerUserID).Scan(&completedTrips)

	return reviews, avg, len(reviews), completedTrips, nil
}
