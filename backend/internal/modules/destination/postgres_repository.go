package destination

import (
	"database/sql"
	"fmt"
	"log"
	"os"
	"strings"
	"time"

	"github.com/lib/pq"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db       *sql.DB
	fallback Repository
}

// NewPostgresRepository membuat instance repository destinasi berbasis PostgreSQL + PostGIS (Supabase)
// Dilengkapi fallback aman dan sinkronisasi penuh category_id, indikator_medan, aturan_destinasi, & scenes_360
func NewPostgresRepository(db *sql.DB) Repository {
	repo := &postgresRepository{
		db:       db,
		fallback: NewRepository(),
	}
	if strings.EqualFold(strings.TrimSpace(os.Getenv("ALLOW_RUNTIME_DDL")), "true") {
		repo.ensureSubmissionMetadataColumns()
	}
	return repo
}

func (r *postgresRepository) ensureSubmissionMetadataColumns() {
	if r.db == nil {
		return
	}
	stmts := []string{
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS category VARCHAR(100) DEFAULT 'Alam & Geopark';`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS verification_status VARCHAR(32) DEFAULT 'verified';`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS notification_sent_at TIMESTAMPTZ;`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS admin_notes TEXT DEFAULT '';`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS submitted_by_user_id VARCHAR(128) DEFAULT '';`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS contributor_name VARCHAR(255) DEFAULT '';`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS taken_by VARCHAR(120) DEFAULT '';`,
		`ALTER TABLE panorama_scenes ADD COLUMN IF NOT EXISTS taken_by VARCHAR(120) DEFAULT '';`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS checkin_enabled BOOLEAN NOT NULL DEFAULT FALSE;`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS checkin_radius_m INT NOT NULL DEFAULT 200;`,
		`ALTER TABLE destinations ADD COLUMN IF NOT EXISTS checkin_points INT NOT NULL DEFAULT 50;`,
		`ALTER TABLE new_tour ADD COLUMN IF NOT EXISTS merged_into_destination_id VARCHAR(128) DEFAULT '';`,
		`ALTER TABLE new_tour ADD COLUMN IF NOT EXISTS submitter_name VARCHAR(255) DEFAULT '';`,
		`INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order) VALUES
			('cat-hidden-gem', 'hidden-gem', 'Hidden Gem', 'destination', 'Destinasi alami tersembunyi yang asri dan minim keramaian', '#6A1B9A', 7),
			('cat-religi', 'religi', 'Religi', 'destination', 'Wisata masjid bersejarah dan jejak peradaban Islam Minangkabau', '#00695C', 8)
		 ON CONFLICT DO NOTHING;`,
	}
	for _, stmt := range stmts {
		_, _ = r.db.Exec(stmt)
	}
	r.migrateLegacyBase64Covers()
}

// migrateLegacyBase64Covers memindahkan cover_image legacy berbentuk Base64 Data URI
// di tabel destinations ke file storage (/api/v1/uploads/destinations/...) sekali jalan.
func (r *postgresRepository) migrateLegacyBase64Covers() {
	if r.db == nil {
		return
	}
	rows, err := r.db.Query(`SELECT id, cover_image FROM destinations WHERE cover_image LIKE 'data:image/%' LIMIT 100;`)
	if err != nil {
		return
	}
	type legacyRow struct {
		id  string
		raw string
	}
	var pending []legacyRow
	for rows.Next() {
		var id, raw string
		if scanErr := rows.Scan(&id, &raw); scanErr == nil {
			pending = append(pending, legacyRow{id: id, raw: raw})
		}
	}
	rows.Close()
	for _, item := range pending {
		extURL, convErr := common.ExternalizePhotoDataURI("destinations", item.raw)
		if convErr != nil || extURL == "" || extURL == item.raw {
			continue
		}
		if _, upErr := r.db.Exec(`UPDATE destinations SET cover_image = $1, updated_at = NOW() WHERE id = $2;`, extURL, item.id); upErr == nil {
			log.Printf("[destination] Migrated legacy base64 cover_image for %s -> %s", item.id, extURL)
		}
	}
}

func (r *postgresRepository) resolveDBCategoryID(canonicalCatID string) string {
	catID := strings.TrimSpace(canonicalCatID)
	if r.db == nil || catID == "" {
		return catID
	}

	var resolved string
	if err := r.db.QueryRow(`SELECT id FROM categories WHERE LOWER(id) = LOWER($1) LIMIT 1;`, catID).Scan(&resolved); err == nil && resolved != "" {
		return resolved
	}

	legacyCandidate := "cat_dst_alam"
	switch strings.ToLower(catID) {
	case "cat-budaya-nagari":
		legacyCandidate = "cat_dst_budaya"
	case "cat-kuliner":
		legacyCandidate = "cat_dst_kuliner"
	case "cat-religi":
		legacyCandidate = "cat_dst_sejarah"
	case "cat-alam-geopark", "cat-hidden-gem":
		legacyCandidate = "cat_dst_alam"
	}
	slugCandidate := strings.TrimPrefix(strings.ToLower(catID), "cat-")

	if err := r.db.QueryRow(`
		SELECT id FROM categories
		WHERE LOWER(id) = LOWER($1)
		   OR (module_type = 'destination' AND LOWER(slug) = LOWER($2))
		LIMIT 1;
	`, legacyCandidate, slugCandidate).Scan(&resolved); err == nil && resolved != "" {
		return resolved
	}

	if err := r.db.QueryRow(`
		SELECT id FROM categories
		WHERE module_type = 'destination'
		ORDER BY sort_order ASC, id ASC
		LIMIT 1;
	`).Scan(&resolved); err == nil && resolved != "" {
		return resolved
	}

	return catID
}

func mapCategoryNameToID(categoryName, destName string, isHiddenGem bool) string {
	c := strings.ToLower(strings.TrimSpace(categoryName))
	n := strings.ToLower(strings.TrimSpace(destName))
	switch {
	case strings.Contains(c, "religi"):
		return "cat-religi"
	case strings.Contains(c, "kuliner"):
		return "cat-kuliner"
	case strings.Contains(c, "budaya") || strings.Contains(c, "sejarah") || strings.Contains(c, "nagari"):
		return "cat-budaya-nagari"
	case strings.Contains(c, "alam") || strings.Contains(c, "geopark"):
		return "cat-alam-geopark"
	case strings.Contains(c, "hidden"):
		return "cat-hidden-gem"
	case isHiddenGem:
		return "cat-hidden-gem"
	case strings.Contains(n, "masjid") || strings.Contains(n, "surau"):
		return "cat-religi"
	case strings.Contains(n, "kuliner") || strings.Contains(n, "kapau") || strings.Contains(n, "sate") || strings.Contains(n, "rendang"):
		return "cat-kuliner"
	case strings.Contains(n, "istano") || strings.Contains(n, "jam gadang") || strings.Contains(n, "pariangan") ||
		strings.Contains(n, "sawahlunto") || strings.Contains(n, "pandai sikek") || strings.Contains(n, "rumah gadang"):
		return "cat-budaya-nagari"
	default:
		return "cat-alam-geopark"
	}
}

func mapCategoryIDToName(catID string) string {
	switch strings.ToLower(strings.TrimSpace(catID)) {
	case "cat-budaya-nagari", "cat_dst_budaya", "cat_dst_sejarah":
		return "Budaya & Nagari"
	case "cat-hidden-gem":
		return "Hidden Gem"
	case "cat-religi":
		return "Religi"
	case "cat-kuliner", "cat_dst_kuliner":
		return "Kuliner"
	default:
		return "Alam & Geopark"
	}
}

func finalizeDestinationRow(d *models.Destination, verifiedAt, notifSentAt sql.NullTime) {
	if verifiedAt.Valid {
		vt := verifiedAt.Time
		d.VerifiedAt = &vt
	}
	if notifSentAt.Valid {
		nt := notifSentAt.Time
		d.NotificationSentAt = &nt
	}
	d.IsNew = isDestinationNew(d.VerifiedAt)
	if d.CategoryID == "" || !strings.HasPrefix(d.CategoryID, "cat-") {
		d.CategoryID = mapCategoryNameToID(d.Category, d.Name, d.IsHiddenGem)
	}
	d.Category = mapCategoryIDToName(d.CategoryID)
	normalizeDestinationCheckIn(d)
}

func scanDestinationMetaRow(scanner interface{ Scan(...interface{}) error }) (models.Destination, error) {
	var d models.Destination
	var verifiedAt, notifSentAt sql.NullTime
	var checkinEnabled bool
	err := scanner.Scan(
		&d.ID, &d.Slug, &d.Name, &d.CategoryID, &d.Category, &d.CityRegency, &d.Description,
		&d.Latitude, &d.Longitude, &d.ElevationM, &d.CoverImage, &d.CrowdLevel,
		&d.DistanceKm, &d.TravelTimeMin, &d.EstimatedCost, &d.IsHiddenGem,
		&d.VerificationStatus,
		&verifiedAt, &notifSentAt,
		&d.AdminNotes, &d.SubmittedByUserID, &d.ContributorName, &d.TakenBy,
		&checkinEnabled, &d.CheckInRadiusM, &d.CheckInPoints,
		&d.QRPlacardCode, &d.OpeningHours, &d.CreatedAt, &d.UpdatedAt,
	)
	if err != nil {
		return d, err
	}
	d.CheckInEnabled = &checkinEnabled
	finalizeDestinationRow(&d, verifiedAt, notifSentAt)
	return d, nil
}

func (r *postgresRepository) FindAllWithSpatial(params SpatialFilterParams) []models.Destination {
	if r.db == nil {
		return r.fallback.FindAllWithSpatial(params)
	}

	whereClause := " WHERE 1=1"
	var args []interface{}
	argIdx := 1

	if strings.TrimSpace(params.CityRegency) != "" {
		whereClause += fmt.Sprintf(" AND LOWER(d.city_regency) LIKE LOWER($%d) ESCAPE '\\'", argIdx)
		args = append(args, "%"+common.EscapeLikePattern(params.CityRegency)+"%")
		argIdx++
	}

	if strings.TrimSpace(params.CrowdLevel) != "" {
		whereClause += fmt.Sprintf(" AND LOWER(d.crowd_level) = LOWER($%d)", argIdx)
		args = append(args, strings.TrimSpace(params.CrowdLevel))
		argIdx++
	}

	if strings.TrimSpace(params.SearchQuery) != "" {
		q := "%" + strings.ToLower(common.EscapeLikePattern(params.SearchQuery)) + "%"
		whereClause += fmt.Sprintf(" AND (LOWER(d.name) LIKE $%d ESCAPE '\\' OR LOWER(d.city_regency) LIKE $%d ESCAPE '\\' OR LOWER(d.description) LIKE $%d ESCAPE '\\')", argIdx, argIdx, argIdx)
		args = append(args, q)
		argIdx++
	}

	queryWithMeta := `
		SELECT 
			d.id, d.slug, d.name, COALESCE(d.category_id, ''), d.category, d.city_regency, d.description,
			d.latitude, d.longitude, d.elevation_m, d.cover_image, d.crowd_level,
			d.distance_km, d.travel_time_min, d.estimated_cost, d.is_hidden_gem,
			COALESCE(d.verification_status, 'verified'),
			d.verified_at, d.notification_sent_at,
			COALESCE(d.admin_notes, ''), COALESCE(d.submitted_by_user_id, ''), COALESCE(d.contributor_name, ''), COALESCE(d.taken_by, ''),
			COALESCE(d.checkin_enabled, FALSE), COALESCE(NULLIF(d.checkin_radius_m, 0), 200), COALESCE(NULLIF(d.checkin_points, 0), 50),
			d.qr_placard_code, d.opening_hours, d.created_at, d.updated_at
		FROM destinations d
	` + whereClause + " ORDER BY d.id ASC;"

	hasMetaCols := true
	rows, err := r.db.Query(queryWithMeta, args...)
	if err != nil {
		hasMetaCols = false
		legacyQuery := `
			SELECT 
				d.id, d.slug, d.name, COALESCE(d.category_id, ''), d.category, d.city_regency, d.description,
				d.latitude, d.longitude, d.elevation_m, d.cover_image, d.crowd_level,
				d.distance_km, d.travel_time_min, d.estimated_cost, d.is_hidden_gem,
				COALESCE(d.verification_status, 'verified'),
				d.qr_placard_code, d.opening_hours, d.created_at, d.updated_at
			FROM destinations d
		` + whereClause + " ORDER BY d.id ASC;"
		rows, err = r.db.Query(legacyQuery, args...)
		if err != nil {
			// Fallback ke in-memory jika schema belum siap
			return r.fallback.FindAllWithSpatial(params)
		}
	}

	qCatID := strings.ToLower(strings.TrimSpace(params.CategoryID))
	qCat := strings.ToLower(strings.TrimSpace(params.Category))
	qSignal := strings.ToLower(strings.TrimSpace(params.Signal))
	qVerStatus := strings.ToLower(strings.TrimSpace(params.VerificationStatus))
	qSubUser := strings.TrimSpace(params.SubmittedByUserID)

	var candidates []models.Destination
	for rows.Next() {
		var d models.Destination
		var scanErr error
		if hasMetaCols {
			d, scanErr = scanDestinationMetaRow(rows)
		} else {
			scanErr = rows.Scan(
				&d.ID, &d.Slug, &d.Name, &d.CategoryID, &d.Category, &d.CityRegency, &d.Description,
				&d.Latitude, &d.Longitude, &d.ElevationM, &d.CoverImage, &d.CrowdLevel,
				&d.DistanceKm, &d.TravelTimeMin, &d.EstimatedCost, &d.IsHiddenGem,
				&d.VerificationStatus,
				&d.QRPlacardCode, &d.OpeningHours, &d.CreatedAt, &d.UpdatedAt,
			)
			if scanErr == nil {
				finalizeDestinationRow(&d, sql.NullTime{}, sql.NullTime{})
			}
		}
		if scanErr == nil {
			if qSubUser != "" && !strings.EqualFold(strings.TrimSpace(d.SubmittedByUserID), qSubUser) {
				continue
			}
			if !params.IncludePending && d.VerificationStatus != "" && d.VerificationStatus != "verified" {
				continue
			}
			if qVerStatus != "" && strings.ToLower(d.VerificationStatus) != qVerStatus {
				continue
			}
			if params.NewlyApproved {
				if d.VerificationStatus == "pending" || d.VerificationStatus == "rejected" {
					continue
				}
				if !isWithinRecentDays(d.VerifiedAt, params.RecentDays) {
					continue
				}
			}
			if params.RadiusKm > 0 {
				if params.HasUserGPS {
					straightKm := common.CalculateHaversineDistance(params.UserLat, params.UserLng, d.Latitude, d.Longitude) / 1000.0
					if straightKm > params.RadiusKm {
						continue
					}
				} else if params.NewlyApproved && d.DistanceKm > params.RadiusKm {
					continue
				}
			}
			if qCatID != "" && strings.ToLower(d.CategoryID) != qCatID {
				continue
			}
			if qCat != "" && !strings.Contains(strings.ToLower(d.Category), qCat) && !strings.Contains(strings.ToLower(d.CategoryID), qCat) {
				continue
			}

			candidates = append(candidates, d)
		}
	}
	// Tutup cursor induk SEBELUM menjalankan batch query relasi agar tidak menahan koneksi pool
	_ = rows.Close()

	if len(candidates) == 0 {
		return []models.Destination{}
	}

	// Muat seluruh relasi (medan, tips, tarif, panorama, ulasan) dalam O(1) batch query (anti N+1)
	r.populateRelationsBatch(candidates)

	results := make([]models.Destination, 0, len(candidates))
	for i := range candidates {
		d := candidates[i]
		if qSignal != "" && d.MedanIndicator != nil {
			if !strings.Contains(strings.ToLower(d.MedanIndicator.CellularSignal), qSignal) {
				continue
			}
		}

		if params.HasUserGPS {
			d.DistanceKm = CalculateSpatialDistanceKm(params.UserLat, params.UserLng, d.Latitude, d.Longitude)
			d.TravelTimeMin = EstimateSumbarTravelMinutes(d.DistanceKm)
		}

		results = append(results, d)
	}

	sortDestinations(results, params)

	return results
}

// FindByIDsLite memuat banyak destinasi sekaligus dalam 1 SQL query ringan (tanpa relasi berat),
// dipakai oleh optimasi TSP dan lookup koordinat massal agar bebas N+1.
func (r *postgresRepository) FindByIDsLite(ids []string) []models.Destination {
	if len(ids) == 0 {
		return nil
	}
	lowerKeys := make([]string, 0, len(ids))
	for _, id := range ids {
		if k := strings.ToLower(strings.TrimSpace(id)); k != "" {
			lowerKeys = append(lowerKeys, k)
		}
	}
	if len(lowerKeys) == 0 {
		return nil
	}

	rows, err := r.db.Query(`
		SELECT
			d.id, d.slug, d.name, COALESCE(d.category_id, ''), d.category, d.city_regency, d.description,
			d.latitude, d.longitude, d.elevation_m, d.cover_image, d.crowd_level,
			d.distance_km, d.travel_time_min, d.estimated_cost, d.is_hidden_gem,
			COALESCE(d.verification_status, 'verified'),
			d.qr_placard_code, d.opening_hours, d.created_at, d.updated_at
		FROM destinations d
		WHERE LOWER(d.id) = ANY($1) OR LOWER(d.slug) = ANY($1) OR LOWER(d.qr_placard_code) = ANY($1);
	`, pq.Array(lowerKeys))
	if err != nil {
		return r.fallback.FindByIDsLite(ids)
	}
	defer rows.Close()

	lookup := make(map[string]models.Destination, len(lowerKeys)*2)
	for rows.Next() {
		var d models.Destination
		if err := rows.Scan(
			&d.ID, &d.Slug, &d.Name, &d.CategoryID, &d.Category, &d.CityRegency, &d.Description,
			&d.Latitude, &d.Longitude, &d.ElevationM, &d.CoverImage, &d.CrowdLevel,
			&d.DistanceKm, &d.TravelTimeMin, &d.EstimatedCost, &d.IsHiddenGem,
			&d.VerificationStatus,
			&d.QRPlacardCode, &d.OpeningHours, &d.CreatedAt, &d.UpdatedAt,
		); err == nil {
			if d.CategoryID == "" || !strings.HasPrefix(d.CategoryID, "cat-") {
				d.CategoryID = mapCategoryNameToID(d.Category, d.Name, d.IsHiddenGem)
			}
			d.Category = mapCategoryIDToName(d.CategoryID)
			lookup[strings.ToLower(d.ID)] = d
			if d.Slug != "" {
				lookup[strings.ToLower(d.Slug)] = d
			}
			if d.QRPlacardCode != "" {
				lookup[strings.ToLower(d.QRPlacardCode)] = d
			}
		}
	}

	results := make([]models.Destination, 0, len(ids))
	seen := make(map[string]bool, len(ids))
	for _, rawID := range ids {
		key := strings.ToLower(strings.TrimSpace(rawID))
		if d, ok := lookup[key]; ok && !seen[d.ID] {
			seen[d.ID] = true
			results = append(results, d)
		}
	}
	if len(results) == 0 {
		return r.fallback.FindByIDsLite(ids)
	}
	return results
}

func (r *postgresRepository) FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error) {
	if r.db == nil {
		return r.fallback.FindByID(idOrSlugOrQR, hasUserGPS, userLat, userLng)
	}
	key := strings.ToLower(strings.TrimSpace(idOrSlugOrQR))
	queryWithMeta := `
		SELECT 
			id, slug, name, COALESCE(category_id, ''), category, city_regency, description,
			latitude, longitude, elevation_m, cover_image, crowd_level,
			distance_km, travel_time_min, estimated_cost, is_hidden_gem,
			COALESCE(verification_status, 'verified'),
			verified_at, notification_sent_at,
			COALESCE(admin_notes, ''), COALESCE(submitted_by_user_id, ''), COALESCE(contributor_name, ''), COALESCE(taken_by, ''),
			COALESCE(checkin_enabled, FALSE), COALESCE(NULLIF(checkin_radius_m, 0), 200), COALESCE(NULLIF(checkin_points, 0), 50),
			qr_placard_code, opening_hours, created_at, updated_at
		FROM destinations
		WHERE LOWER(id) = $1 OR LOWER(slug) = $1 OR LOWER(qr_placard_code) = $1
		LIMIT 1;
	`
	d, err := scanDestinationMetaRow(r.db.QueryRow(queryWithMeta, key))
	if err != nil {
		legacyQuery := `
			SELECT 
				id, slug, name, COALESCE(category_id, ''), category, city_regency, description,
				latitude, longitude, elevation_m, cover_image, crowd_level,
				distance_km, travel_time_min, estimated_cost, is_hidden_gem,
				COALESCE(verification_status, 'verified'),
				qr_placard_code, opening_hours, created_at, updated_at
			FROM destinations
			WHERE LOWER(id) = $1 OR LOWER(slug) = $1 OR LOWER(qr_placard_code) = $1
			LIMIT 1;
		`
		err = r.db.QueryRow(legacyQuery, key).Scan(
			&d.ID, &d.Slug, &d.Name, &d.CategoryID, &d.Category, &d.CityRegency, &d.Description,
			&d.Latitude, &d.Longitude, &d.ElevationM, &d.CoverImage, &d.CrowdLevel,
			&d.DistanceKm, &d.TravelTimeMin, &d.EstimatedCost, &d.IsHiddenGem,
			&d.VerificationStatus,
			&d.QRPlacardCode, &d.OpeningHours, &d.CreatedAt, &d.UpdatedAt,
		)
		if err != nil {
			return r.fallback.FindByID(idOrSlugOrQR, hasUserGPS, userLat, userLng)
		}
		finalizeDestinationRow(&d, sql.NullTime{}, sql.NullTime{})
	}

	if hasUserGPS {
		d.DistanceKm = CalculateSpatialDistanceKm(userLat, userLng, d.Latitude, d.Longitude)
		d.TravelTimeMin = EstimateSumbarTravelMinutes(d.DistanceKm)
	}

	r.populateRelations(&d)
	return &d, nil
}

func (r *postgresRepository) CreateCMS(input models.Destination) models.Destination {
	now := time.Now()
	if input.ID == "" {
		input.ID = fmt.Sprintf("dest-%d", time.Now().UnixNano()%1000000)
	}
	input.Slug = buildUniqueSlug(input.Slug, input.Name, input.ID, func(candidate string) bool {
		if r.db == nil {
			return false
		}
		var exists bool
		err := r.db.QueryRow(
			`SELECT EXISTS(SELECT 1 FROM destinations WHERE LOWER(slug) = LOWER($1) AND LOWER(id) <> LOWER($2));`,
			candidate, input.ID,
		).Scan(&exists)
		return err == nil && exists
	})
	if input.CategoryID == "" {
		input.CategoryID = mapCategoryNameToID(input.Category, input.Name, input.IsHiddenGem)
	}
	input.Category = mapCategoryIDToName(input.CategoryID)
	if input.VerificationStatus == "" {
		input.VerificationStatus = "verified"
	}
	if strings.EqualFold(input.VerificationStatus, "verified") && input.VerifiedAt == nil {
		verifiedAt := now
		input.VerifiedAt = &verifiedAt
	}
	input.IsNew = isDestinationNew(input.VerifiedAt)
	if input.QRPlacardCode == "" {
		input.QRPlacardCode = fmt.Sprintf("QR-RANCAK-%s", strings.ToUpper(input.ID))
	}
	if input.OpeningHours == "" {
		input.OpeningHours = "08.00 - 17.30 WIB"
	}
	input.CreatedAt = now
	input.UpdatedAt = now
	input.AdminNotes = strings.TrimSpace(input.AdminNotes)
	input.SubmittedByUserID = strings.TrimSpace(input.SubmittedByUserID)
	input.ContributorName = strings.TrimSpace(input.ContributorName)
	input.TakenBy = strings.TrimSpace(input.TakenBy)
	normalizeDestinationCheckIn(&input)

	if r.db != nil {
		dbCategoryID := r.resolveDBCategoryID(input.CategoryID)
		_, err := r.db.Exec(`
			INSERT INTO destinations (
				id, slug, name, category_id, category, city_regency, description,
				latitude, longitude, elevation_m, cover_image, crowd_level,
				distance_km, travel_time_min, estimated_cost, is_hidden_gem,
				verification_status, verified_at, notification_sent_at,
				admin_notes, submitted_by_user_id, contributor_name, taken_by,
				checkin_enabled, checkin_radius_m, checkin_points,
				qr_placard_code, opening_hours, created_at, updated_at
			) VALUES (
				$1, $2, $3, $4, $5, $6, $7,
				$8, $9, $10, $11, $12,
				$13, $14, $15, $16,
				$17, $18, $19,
				$20, $21, $22, $23,
				$24, $25, $26,
				$27, $28, $29, $30
			) ON CONFLICT (id) DO UPDATE SET
				name = EXCLUDED.name, category_id = EXCLUDED.category_id, category = EXCLUDED.category,
				verification_status = EXCLUDED.verification_status,
				verified_at = COALESCE(destinations.verified_at, EXCLUDED.verified_at),
				admin_notes = EXCLUDED.admin_notes,
				submitted_by_user_id = COALESCE(NULLIF(destinations.submitted_by_user_id, ''), EXCLUDED.submitted_by_user_id),
				contributor_name = COALESCE(NULLIF(destinations.contributor_name, ''), EXCLUDED.contributor_name),
				taken_by = COALESCE(NULLIF(EXCLUDED.taken_by, ''), destinations.taken_by),
				checkin_enabled = EXCLUDED.checkin_enabled,
				checkin_radius_m = EXCLUDED.checkin_radius_m,
				checkin_points = EXCLUDED.checkin_points,
				updated_at = NOW();
		`, input.ID, input.Slug, input.Name, dbCategoryID, input.Category, input.CityRegency, input.Description,
			input.Latitude, input.Longitude, input.ElevationM, input.CoverImage, input.CrowdLevel,
			input.DistanceKm, input.TravelTimeMin, input.EstimatedCost, input.IsHiddenGem,
			input.VerificationStatus, input.VerifiedAt, input.NotificationSentAt,
			input.AdminNotes, input.SubmittedByUserID, input.ContributorName, input.TakenBy,
			*input.CheckInEnabled, input.CheckInRadiusM, input.CheckInPoints,
			input.QRPlacardCode, input.OpeningHours, input.CreatedAt, input.UpdatedAt)
		if err != nil {
			log.Printf("[Destination WARN] CreateCMS primary insert failed (%s): %v", input.ID, err)
			if _, legacyErr := r.db.Exec(`
				INSERT INTO destinations (
					id, slug, name, category_id, category, city_regency, description,
					latitude, longitude, elevation_m, cover_image, crowd_level,
					distance_km, travel_time_min, estimated_cost, is_hidden_gem,
					verification_status, qr_placard_code, opening_hours, created_at, updated_at
				) VALUES (
					$1, $2, $3, $4, $5, $6, $7,
					$8, $9, $10, $11, $12,
					$13, $14, $15, $16,
					$17, $18, $19, $20, $21
				) ON CONFLICT (id) DO UPDATE SET
					name = EXCLUDED.name, category_id = EXCLUDED.category_id, category = EXCLUDED.category,
					verification_status = EXCLUDED.verification_status, updated_at = NOW();
			`, input.ID, input.Slug, input.Name, dbCategoryID, input.Category, input.CityRegency, input.Description,
				input.Latitude, input.Longitude, input.ElevationM, input.CoverImage, input.CrowdLevel,
				input.DistanceKm, input.TravelTimeMin, input.EstimatedCost, input.IsHiddenGem,
				input.VerificationStatus, input.QRPlacardCode, input.OpeningHours, input.CreatedAt, input.UpdatedAt); legacyErr != nil {
				log.Printf("[Destination WARN] CreateCMS legacy insert failed (%s): %v", input.ID, legacyErr)
			}
		}

		// Persist indikator_medan jika disertakan
		if input.MedanIndicator != nil {
			mID := input.MedanIndicator.ID
			if mID == "" {
				mID = fmt.Sprintf("medan-%s", input.ID)
			}
			_, _ = r.db.Exec(`
				INSERT INTO indikator_medan (id, destination_id, vehicle_access, trekking_level, cellular_signal, facilities, guide_need)
				VALUES ($1, $2, $3, $4, $5, $6, $7)
				ON CONFLICT (destination_id) DO UPDATE SET
					vehicle_access = EXCLUDED.vehicle_access,
					trekking_level = EXCLUDED.trekking_level,
					cellular_signal = EXCLUDED.cellular_signal,
					facilities = EXCLUDED.facilities,
					guide_need = EXCLUDED.guide_need;
			`, mID, input.ID, input.MedanIndicator.VehicleAccess, input.MedanIndicator.TrekkingLevel,
				input.MedanIndicator.CellularSignal, input.MedanIndicator.Facilities, input.MedanIndicator.GuideNeed)
		}

		// Persist aturan_destinasi / tips jika disertakan
		r.persistTipsTx(input.ID, input.Tips)

		// Persist panorama_scenes 360° jika disertakan (termasuk foto 360° dari usulan baru)
		if len(input.Scenes360) > 0 {
			for idx := range input.Scenes360 {
				sc := &input.Scenes360[idx]
				sc.DestinationID = input.ID
				sc.ID = strings.TrimSpace(sc.ID)
				if sc.ID == "" {
					sc.ID = fmt.Sprintf("sc-%s-%02d", input.ID, idx+1)
				}
				if len(sc.ID) > 36 {
					sc.ID = sc.ID[:36]
				}
				if sc.Type != "aerial" && sc.Type != "ground" {
					sc.Type = "ground"
				}
				if strings.TrimSpace(sc.Title) == "" {
					sc.Title = fmt.Sprintf("Panorama 360° %s", input.Name)
				}
				if strings.TrimSpace(sc.UploadFormat) == "" {
					sc.UploadFormat = "url"
				}
				if idx == 0 {
					sc.IsDefaultScene = true
				}
				if _, scErr := r.db.Exec(`
					INSERT INTO panorama_scenes (
						id, destination_id, title, scene_type, panorama_url, taken_by, upload_format,
						spatial_audio_url, initial_pitch, initial_yaw, is_default_scene
					) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
					ON CONFLICT (id) DO UPDATE SET
						title = EXCLUDED.title,
						scene_type = EXCLUDED.scene_type,
						panorama_url = EXCLUDED.panorama_url,
						taken_by = COALESCE(NULLIF(EXCLUDED.taken_by, ''), panorama_scenes.taken_by),
						upload_format = EXCLUDED.upload_format,
						spatial_audio_url = EXCLUDED.spatial_audio_url,
						initial_pitch = EXCLUDED.initial_pitch,
						initial_yaw = EXCLUDED.initial_yaw,
						is_default_scene = EXCLUDED.is_default_scene;
				`, sc.ID, sc.DestinationID, sc.Title, sc.Type, sc.PanoramaURL, strings.TrimSpace(sc.TakenBy),
					sc.UploadFormat, sc.SpatialAudioURL, sc.InitialPitch, sc.InitialYaw, sc.IsDefaultScene); scErr != nil {
					log.Printf("[Destination WARN] CreateCMS panorama_scenes insert failed (%s): %v", sc.ID, scErr)
				}
			}
		}
	}

	_ = r.fallback.CreateCMS(input)
	return input
}

func mapRuleCategoryID(catID, category string) string {
	combined := strings.ToLower(strings.TrimSpace(catID) + " " + strings.TrimSpace(category))
	switch {
	case strings.Contains(combined, "adat"):
		return "cat_rul_adat"
	case strings.Contains(combined, "medan") || strings.Contains(combined, "keselamatan"):
		return "cat_rul_medan"
	default:
		return "cat_rul_alam"
	}
}

func (r *postgresRepository) persistTipsTx(destID string, tips []models.LocalTip) {
	if r.db == nil || len(tips) == 0 {
		return
	}
	for idx, tip := range tips {
		tID := strings.TrimSpace(tip.ID)
		if tID == "" {
			tID = fmt.Sprintf("tip-%s-%d", destID, idx+1)
		}
		content := strings.TrimSpace(tip.Aturan)
		if content == "" {
			content = strings.TrimSpace(tip.Content)
		}
		ruleCatID := mapRuleCategoryID(tip.CategoryID, tip.Category)
		if _, err := r.db.Exec(`
			INSERT INTO aturan_destinasi (id, destination_id, category_id, title, content)
			VALUES ($1, $2, $3, $4, $5)
			ON CONFLICT (id) DO UPDATE SET
				category_id = EXCLUDED.category_id,
				title = EXCLUDED.title,
				content = EXCLUDED.content;
		`, tID, destID, ruleCatID, tip.Title, content); err != nil {
			_, _ = r.db.Exec(`
				INSERT INTO aturan_destinasi (id, destination_id, category_id, title, aturan)
				VALUES ($1, $2, $3, $4, $5)
				ON CONFLICT (id) DO UPDATE SET
					category_id = EXCLUDED.category_id,
					title = EXCLUDED.title,
					aturan = EXCLUDED.aturan;
			`, tID, destID, ruleCatID, tip.Title, content)
		}
	}
}

func (r *postgresRepository) UpdateCMS(id string, payload models.Destination) (*models.Destination, error) {
	d, err := r.FindByID(id, false, 0, 0)
	if err != nil {
		return nil, err
	}

	applyCMSUpdateFields(d, payload)
	if payload.MedanIndicator != nil {
		d.MedanIndicator = mergeUpdatedMedan(d.MedanIndicator, payload.MedanIndicator, d.ID)
	}
	if len(payload.Tips) > 0 {
		d.Tips = normalizeUpdatedTips(payload.Tips, d.ID)
	}
	if r.db != nil {
		dbCategoryID := r.resolveDBCategoryID(d.CategoryID)
		normalizeDestinationCheckIn(d)
		if _, err := r.db.Exec(`
			UPDATE destinations
			SET name = $1, slug = $2, category_id = $3, category = $4, city_regency = $5, description = $6,
				crowd_level = $7, cover_image = $8, taken_by = $9, latitude = $10, longitude = $11, distance_km = $12,
				travel_time_min = $13, estimated_cost = $14, opening_hours = $15, elevation_m = $16,
				checkin_enabled = $17, checkin_radius_m = $18, checkin_points = $19, updated_at = $20
			WHERE id = $21;
		`, d.Name, d.Slug, dbCategoryID, d.Category, d.CityRegency, d.Description,
			d.CrowdLevel, d.CoverImage, strings.TrimSpace(d.TakenBy), d.Latitude, d.Longitude, d.DistanceKm,
			d.TravelTimeMin, d.EstimatedCost, d.OpeningHours, d.ElevationM,
			*d.CheckInEnabled, d.CheckInRadiusM, d.CheckInPoints, d.UpdatedAt, d.ID); err != nil {
			log.Printf("[Destination WARN] UpdateCMS primary update failed (%s), trying legacy: %v", d.ID, err)
			if _, legacyErr := r.db.Exec(`
				UPDATE destinations
				SET name = $1, slug = $2, category_id = $3, category = $4, city_regency = $5, description = $6,
					crowd_level = $7, cover_image = $8, latitude = $9, longitude = $10, distance_km = $11,
					travel_time_min = $12, estimated_cost = $13, opening_hours = $14, elevation_m = $15, updated_at = $16
				WHERE id = $17;
			`, d.Name, d.Slug, dbCategoryID, d.Category, d.CityRegency, d.Description,
				d.CrowdLevel, d.CoverImage, d.Latitude, d.Longitude, d.DistanceKm,
				d.TravelTimeMin, d.EstimatedCost, d.OpeningHours, d.ElevationM, d.UpdatedAt, d.ID); legacyErr != nil {
				log.Printf("[Destination WARN] UpdateCMS legacy update failed (%s): %v", d.ID, legacyErr)
			}
		} else if *d.CheckInEnabled {
			_, _ = r.db.Exec(`
				UPDATE passport_iconic_spots
				SET xp_reward = $2, updated_at = NOW()
				WHERE destination_id = $1 AND is_active = TRUE;
			`, d.ID, d.CheckInPoints)
		} else {
			_, _ = r.db.Exec(`
				UPDATE passport_iconic_spots
				SET is_active = FALSE, updated_at = NOW()
				WHERE destination_id = $1 AND is_active = TRUE;
			`, d.ID)
		}

		if payload.MedanIndicator != nil && d.MedanIndicator != nil {
			_, _ = r.db.Exec(`
				INSERT INTO indikator_medan (id, destination_id, vehicle_access, trekking_level, cellular_signal, facilities, guide_need)
				VALUES ($1, $2, $3, $4, $5, $6, $7)
				ON CONFLICT (destination_id) DO UPDATE SET
					vehicle_access = EXCLUDED.vehicle_access,
					trekking_level = EXCLUDED.trekking_level,
					cellular_signal = COALESCE(NULLIF(EXCLUDED.cellular_signal, ''), indikator_medan.cellular_signal),
					facilities = EXCLUDED.facilities,
					guide_need = EXCLUDED.guide_need;
			`, d.MedanIndicator.ID, d.ID, d.MedanIndicator.VehicleAccess, d.MedanIndicator.TrekkingLevel,
				d.MedanIndicator.CellularSignal, d.MedanIndicator.Facilities, d.MedanIndicator.GuideNeed)
		}

		if len(payload.Tips) > 0 {
			_, _ = r.db.Exec(`DELETE FROM aturan_destinasi WHERE destination_id = $1;`, d.ID)
			r.persistTipsTx(d.ID, d.Tips)
		}
	}

	_, _ = r.fallback.UpdateCMS(id, payload)
	return d, nil
}

func (r *postgresRepository) DeleteCMS(id string) (string, error) {
	d, err := r.FindByID(id, false, 0, 0)
	if err != nil {
		return "", err
	}

	_, _ = r.db.Exec(`DELETE FROM destinations WHERE id = $1;`, d.ID)
	_, _ = r.fallback.DeleteCMS(id)
	return d.ID, nil
}

func (r *postgresRepository) SyncTariffsCMS(id string, tariffs []models.OfficialTariff) (*models.Destination, error) {
	d, err := r.FindByID(id, false, 0, 0)
	if err != nil {
		return nil, err
	}

	_, _ = r.db.Exec(`DELETE FROM official_tariffs WHERE destination_id = $1;`, d.ID)
	for _, trf := range tariffs {
		if trf.ID == "" {
			trf.ID = fmt.Sprintf("trf-%d", time.Now().UnixNano())
		}
		_, _ = r.db.Exec(`
			INSERT INTO official_tariffs (id, destination_id, item_name, category, price, unit, regulation_ref)
			VALUES ($1, $2, $3, $4, $5, $6, $7);
		`, trf.ID, d.ID, trf.ItemName, trf.Category, trf.Price, trf.Unit, trf.RegulationRef)
	}

	d.Tariffs = tariffs
	_, _ = r.fallback.SyncTariffsCMS(id, tariffs)
	return d, nil
}

func (r *postgresRepository) populateRelations(d *models.Destination) {
	// 1. Indikator Medan (tabel indikator_medan + terrain_note & facilities_list)
	var m models.MedanIndicator
	var terrainNote sql.NullString
	var facListJSON []byte
	err := r.db.QueryRow(`
		SELECT id, destination_id, vehicle_access, trekking_level, cellular_signal, facilities, guide_need,
		       COALESCE(terrain_note, ''), COALESCE(facilities_list, '[]'::jsonb)
		FROM indikator_medan WHERE destination_id = $1;
	`, d.ID).Scan(
		&m.ID, &m.DestinationID, &m.VehicleAccess, &m.TrekkingLevel, &m.CellularSignal, &m.Facilities, &m.GuideNeed,
		&terrainNote, &facListJSON,
	)
	if err != nil {
		err = r.db.QueryRow(`
			SELECT id, destination_id, vehicle_access, trekking_level, cellular_signal, facilities, guide_need
			FROM indikator_medan WHERE destination_id = $1;
		`, d.ID).Scan(
			&m.ID, &m.DestinationID, &m.VehicleAccess, &m.TrekkingLevel, &m.CellularSignal, &m.Facilities, &m.GuideNeed,
		)
	}
	if err == nil && m.ID != "" {
		if terrainNote.Valid {
			m.TerrainNote = terrainNote.String
		}
		if parsed := ParseFacilitiesListJSON(facListJSON); len(parsed) > 0 {
			m.FacilitiesList = parsed
		}
		d.MedanIndicator = &m
	}

	// 2. Aturan Destinasi / Tips (tabel aturan_destinasi sesuai DBML v2)
	tipRows, err := r.db.Query(`
		SELECT id, destination_id, category_id, title, content
		FROM aturan_destinasi WHERE destination_id = $1;
	`, d.ID)
	if err != nil {
		tipRows, err = r.db.Query(`
			SELECT id, destination_id, category_id, title, aturan
			FROM aturan_destinasi WHERE destination_id = $1;
		`, d.ID)
	}
	if err == nil {
		defer tipRows.Close()
		for tipRows.Next() {
			var t models.LocalTip
			var catID sql.NullString
			if err := tipRows.Scan(&t.ID, &t.DestinationID, &catID, &t.Title, &t.Aturan); err == nil {
				if catID.Valid {
					t.CategoryID = catID.String
					t.Category = catID.String
				}
				t.Content = t.Aturan
				t.IsImportant = true
				d.Tips = append(d.Tips, t)
			}
		}
	}

	// 3. Official Tariffs (beserta sub_note & fair_max_price_idr)
	trfRows, err := r.db.Query(`
		SELECT id, destination_id, category_id, item_name, COALESCE(sub_note, ''), price,
		       COALESCE(fair_max_price_idr, price), unit, COALESCE(tariff_type, 'Resmi Perda'), regulation_ref
		FROM official_tariffs WHERE destination_id = $1;
	`, d.ID)
	if err == nil {
		defer trfRows.Close()
		for trfRows.Next() {
			var trf models.OfficialTariff
			var catID sql.NullString
			if err := trfRows.Scan(
				&trf.ID, &trf.DestinationID, &catID, &trf.ItemName, &trf.SubNote, &trf.Price,
				&trf.FairMaxPrice, &trf.Unit, &trf.TariffType, &trf.RegulationRef,
			); err == nil {
				if catID.Valid {
					trf.CategoryID = catID.String
					trf.Category = catID.String
				}
				d.Tariffs = append(d.Tariffs, trf)
			}
		}
	} else {
		trfRowsFallback, errFb := r.db.Query(`
			SELECT id, destination_id, category_id, item_name, price, unit, regulation_ref
			FROM official_tariffs WHERE destination_id = $1;
		`, d.ID)
		if errFb == nil {
			defer trfRowsFallback.Close()
			for trfRowsFallback.Next() {
				var trf models.OfficialTariff
				var catID sql.NullString
				if err := trfRowsFallback.Scan(&trf.ID, &trf.DestinationID, &catID, &trf.ItemName, &trf.Price, &trf.Unit, &trf.RegulationRef); err == nil {
					if catID.Valid {
						trf.CategoryID = catID.String
						trf.Category = catID.String
					}
					d.Tariffs = append(d.Tariffs, trf)
				}
			}
		}
	}

	// Lengkapi field Tab 1, Tab 2, & Tab 3 (FacilitiesList, TerrainNote, SubNote, & Reviews)
	EnrichDestinationFullDetail(d, "")

	// 4. Panorama Scenes 360° (Poin 9)
	scRows, err := r.db.Query(`
		SELECT id, destination_id, title, scene_type, panorama_url, COALESCE(taken_by, ''), upload_format, spatial_audio_url, initial_pitch, initial_yaw, is_default_scene
		FROM panorama_scenes WHERE destination_id = $1 ORDER BY is_default_scene DESC, id ASC;
	`, d.ID)
	if err == nil {
		defer scRows.Close()
		for scRows.Next() {
			var sc models.Scene360
			if err := scRows.Scan(
				&sc.ID, &sc.DestinationID, &sc.Title, &sc.Type, &sc.PanoramaURL, &sc.TakenBy,
				&sc.UploadFormat, &sc.SpatialAudioURL, &sc.InitialPitch, &sc.InitialYaw, &sc.IsDefaultScene,
			); err == nil {
				d.Scenes360 = append(d.Scenes360, sc)
			}
		}
	}

	// 5. Informasi Cuaca Real-Time WeatherAPI (Poin 7)
	if d.Weather == nil {
		d.Weather = GetRealtimeWeather(d.Latitude, d.Longitude, d.CityRegency)
		if d.Weather != nil {
			d.WeatherStatus = d.Weather.WeatherStatus
		}
	}
}

// populateRelationsBatch memuat seluruh relasi untuk banyak destinasi sekaligus dalam
// tepat 5 batch SQL query tetap (O(1), anti N+1) + cuaca non-blocking.
func (r *postgresRepository) populateRelationsBatch(dests []models.Destination) {
	if len(dests) == 0 {
		return
	}

	destIDs := make([]string, 0, len(dests))
	for i := range dests {
		destIDs = append(destIDs, dests[i].ID)
	}
	idArray := pq.Array(destIDs)

	// 1. Batch Indikator Medan (1 query)
	medanMap := make(map[string]*models.MedanIndicator, len(dests))
	mRows, err := r.db.Query(`
		SELECT id, destination_id, vehicle_access, trekking_level, cellular_signal, facilities, guide_need,
		       COALESCE(terrain_note, ''), COALESCE(facilities_list, '[]'::jsonb)
		FROM indikator_medan
		WHERE destination_id = ANY($1);
	`, idArray)
	if err == nil {
		for mRows.Next() {
			var m models.MedanIndicator
			var terrainNote sql.NullString
			var facListJSON []byte
			if scanErr := mRows.Scan(
				&m.ID, &m.DestinationID, &m.VehicleAccess, &m.TrekkingLevel, &m.CellularSignal, &m.Facilities, &m.GuideNeed,
				&terrainNote, &facListJSON,
			); scanErr == nil && m.ID != "" {
				if terrainNote.Valid {
					m.TerrainNote = terrainNote.String
				}
				if parsed := ParseFacilitiesListJSON(facListJSON); len(parsed) > 0 {
					m.FacilitiesList = parsed
				}
				mc := m
				medanMap[m.DestinationID] = &mc
			}
		}
		_ = mRows.Close()
	} else {
		mRowsFb, errFb := r.db.Query(`
			SELECT id, destination_id, vehicle_access, trekking_level, cellular_signal, facilities, guide_need
			FROM indikator_medan
			WHERE destination_id = ANY($1);
		`, idArray)
		if errFb == nil {
			for mRowsFb.Next() {
				var m models.MedanIndicator
				if scanErr := mRowsFb.Scan(
					&m.ID, &m.DestinationID, &m.VehicleAccess, &m.TrekkingLevel, &m.CellularSignal, &m.Facilities, &m.GuideNeed,
				); scanErr == nil && m.ID != "" {
					mc := m
					medanMap[m.DestinationID] = &mc
				}
			}
			_ = mRowsFb.Close()
		}
	}

	// 2. Batch Aturan Destinasi / Tips (1 query)
	tipsMap := make(map[string][]models.LocalTip, len(dests))
	tipRows, err := r.db.Query(`
		SELECT id, destination_id, category_id, title, content
		FROM aturan_destinasi
		WHERE destination_id = ANY($1);
	`, idArray)
	if err != nil {
		tipRows, err = r.db.Query(`
			SELECT id, destination_id, category_id, title, aturan
			FROM aturan_destinasi
			WHERE destination_id = ANY($1);
		`, idArray)
	}
	if err == nil {
		for tipRows.Next() {
			var t models.LocalTip
			var catID sql.NullString
			if scanErr := tipRows.Scan(&t.ID, &t.DestinationID, &catID, &t.Title, &t.Aturan); scanErr == nil {
				if catID.Valid {
					t.CategoryID = catID.String
					t.Category = catID.String
				}
				t.Content = t.Aturan
				t.IsImportant = true
				tipsMap[t.DestinationID] = append(tipsMap[t.DestinationID], t)
			}
		}
		_ = tipRows.Close()
	}

	// 3. Batch Official Tariffs (1 query)
	tariffsMap := make(map[string][]models.OfficialTariff, len(dests))
	trfRows, err := r.db.Query(`
		SELECT id, destination_id, category_id, item_name, COALESCE(sub_note, ''), price,
		       COALESCE(fair_max_price_idr, price), unit, COALESCE(tariff_type, 'Resmi Perda'), regulation_ref
		FROM official_tariffs
		WHERE destination_id = ANY($1);
	`, idArray)
	if err == nil {
		for trfRows.Next() {
			var trf models.OfficialTariff
			var catID sql.NullString
			if scanErr := trfRows.Scan(
				&trf.ID, &trf.DestinationID, &catID, &trf.ItemName, &trf.SubNote, &trf.Price,
				&trf.FairMaxPrice, &trf.Unit, &trf.TariffType, &trf.RegulationRef,
			); scanErr == nil {
				if catID.Valid {
					trf.CategoryID = catID.String
					trf.Category = catID.String
				}
				tariffsMap[trf.DestinationID] = append(tariffsMap[trf.DestinationID], trf)
			}
		}
		_ = trfRows.Close()
	} else {
		trfRowsFb, errFb := r.db.Query(`
			SELECT id, destination_id, category_id, item_name, price, unit, regulation_ref
			FROM official_tariffs
			WHERE destination_id = ANY($1);
		`, idArray)
		if errFb == nil {
			for trfRowsFb.Next() {
				var trf models.OfficialTariff
				var catID sql.NullString
				if scanErr := trfRowsFb.Scan(
					&trf.ID, &trf.DestinationID, &catID, &trf.ItemName, &trf.Price, &trf.Unit, &trf.RegulationRef,
				); scanErr == nil {
					if catID.Valid {
						trf.CategoryID = catID.String
						trf.Category = catID.String
					}
					tariffsMap[trf.DestinationID] = append(tariffsMap[trf.DestinationID], trf)
				}
			}
			_ = trfRowsFb.Close()
		}
	}

	// 4. Batch Panorama Scenes 360° (1 query)
	scenesMap := make(map[string][]models.Scene360, len(dests))
	scRows, err := r.db.Query(`
		SELECT id, destination_id, title, scene_type, panorama_url, COALESCE(taken_by, ''), upload_format, spatial_audio_url, initial_pitch, initial_yaw, is_default_scene
		FROM panorama_scenes
		WHERE destination_id = ANY($1)
		ORDER BY is_default_scene DESC, id ASC;
	`, idArray)
	if err == nil {
		for scRows.Next() {
			var sc models.Scene360
			if scanErr := scRows.Scan(
				&sc.ID, &sc.DestinationID, &sc.Title, &sc.Type, &sc.PanoramaURL, &sc.TakenBy,
				&sc.UploadFormat, &sc.SpatialAudioURL, &sc.InitialPitch, &sc.InitialYaw, &sc.IsDefaultScene,
			); scanErr == nil {
				scenesMap[sc.DestinationID] = append(scenesMap[sc.DestinationID], sc)
			}
		}
		_ = scRows.Close()
	}

	// 5. Batch Destination Reviews (1 query)
	reviewsMap := LoadDestinationReviewsBatch(r.db, destIDs)

	// Gabungkan seluruh hasil batch di memori (0 query SQL tambahan)
	for i := range dests {
		d := &dests[i]
		if m, ok := medanMap[d.ID]; ok {
			d.MedanIndicator = m
		}
		if tips, ok := tipsMap[d.ID]; ok {
			d.Tips = tips
		}
		if trfs, ok := tariffsMap[d.ID]; ok {
			d.Tariffs = trfs
		}
		if scs, ok := scenesMap[d.ID]; ok {
			d.Scenes360 = scs
		}
		if revs, ok := reviewsMap[d.ID]; ok && len(revs) > 0 {
			d.Reviews = revs
		} else {
			d.Reviews = fallbackDestinationReviews(d.ID, d.Name, d.CityRegency)
		}

		// EnrichDestinationFullDetail tidak akan melakukan query DB lagi karena d.Reviews sudah terisi & userID == ""
		EnrichDestinationFullDetail(d, "")

		// Cuaca non-blocking (cache/fallback langsung + background warm)
		if d.Weather == nil {
			d.Weather = GetCachedOrFallbackWeather(d.Latitude, d.Longitude, d.CityRegency)
			if d.Weather != nil {
				d.WeatherStatus = d.Weather.WeatherStatus
			}
		}
	}
}

func (r *postgresRepository) queryDestinationCategories(includeInactive bool) []models.Category {
	defaults := models.GetDefaultCategories()
	canonicalBySlug := make(map[string]int, len(defaults))
	categories := make([]models.Category, len(defaults))
	copy(categories, defaults)
	for i, c := range categories {
		canonicalBySlug[strings.ToLower(c.Slug)] = i
	}

	if r.db != nil {
		catRows, err := r.db.Query(`
			SELECT id, COALESCE(slug, ''), COALESCE(name, ''), COALESCE(description, ''),
			       COALESCE(icon_url, ''), COALESCE(requires_trekking, FALSE), COALESCE(is_active, TRUE), created_at
			FROM categories
			WHERE module_type = 'destination'
			ORDER BY sort_order ASC, name ASC;
		`)
		if err == nil {
			defer catRows.Close()
			seenIDs := make(map[string]bool, len(categories))
			for _, c := range categories {
				seenIDs[strings.ToLower(c.ID)] = true
			}
			for catRows.Next() {
				var c models.Category
				if sErr := catRows.Scan(&c.ID, &c.Slug, &c.Name, &c.Description, &c.IconURL, &c.RequiresTrekking, &c.IsActive, &c.CreatedAt); sErr != nil {
					continue
				}
				slugKey := strings.ToLower(strings.TrimSpace(c.Slug))
				if idx, isCanonical := canonicalBySlug[slugKey]; isCanonical {
					// Pertahankan ID kanonis (cat-alam-geopark, dll.) namun sinkronkan nilai live dari DB
					categories[idx].Name = strings.TrimSpace(c.Name)
					if strings.TrimSpace(c.Description) != "" {
						categories[idx].Description = strings.TrimSpace(c.Description)
					}
					if strings.TrimSpace(c.IconURL) != "" {
						categories[idx].IconURL = strings.TrimSpace(c.IconURL)
					}
					categories[idx].RequiresTrekking = c.RequiresTrekking
					categories[idx].IsActive = c.IsActive
					continue
				}
				// Abaikan baris legacy cat_dst_* yang sudah digantikan kategori induk kanonis
				if strings.HasPrefix(strings.ToLower(c.ID), "cat_dst_") {
					continue
				}
				if seenIDs[strings.ToLower(c.ID)] {
					continue
				}
				seenIDs[strings.ToLower(c.ID)] = true
				categories = append(categories, c)
			}
		}

		rows, err := r.db.Query(`
			SELECT COALESCE(category_id, ''), COALESCE(category, ''), COALESCE(name, ''), COALESCE(is_hidden_gem, FALSE)
			FROM destinations
			WHERE COALESCE(verification_status, 'verified') = 'verified' OR verification_status = '';
		`)
		if err == nil {
			defer rows.Close()
			countsByID := make(map[string]int)
			countsByName := make(map[string]int)
			total := 0
			for rows.Next() {
				var catID, catName, name string
				var isHiddenGem bool
				if err := rows.Scan(&catID, &catName, &name, &isHiddenGem); err == nil {
					if catID == "" || (!strings.HasPrefix(catID, "cat-") && !strings.HasPrefix(catID, "cat_")) {
						catID = mapCategoryNameToID(catName, name, isHiddenGem)
					}
					countsByID[strings.ToLower(catID)]++
					if cn := strings.ToLower(strings.TrimSpace(catName)); cn != "" {
						countsByName[cn]++
					}
					total++
				}
			}
			if total > 0 {
				for i := range categories {
					if cnt, ok := countsByID[strings.ToLower(categories[i].ID)]; ok {
						categories[i].DestinationCount = cnt
					} else if cnt, ok := countsByName[strings.ToLower(categories[i].Name)]; ok {
						categories[i].DestinationCount = cnt
					} else {
						categories[i].DestinationCount = 0
					}
				}
			}
		}
	}

	if includeInactive {
		return categories
	}
	active := make([]models.Category, 0, len(categories))
	for _, c := range categories {
		if c.IsActive {
			active = append(active, c)
		}
	}
	return active
}

func (r *postgresRepository) GetCategories() []models.Category {
	if r.db == nil {
		return r.fallback.GetCategories()
	}
	return r.queryDestinationCategories(false)
}

func (r *postgresRepository) ListAllCategories() []models.Category {
	if r.db == nil {
		return r.fallback.ListAllCategories()
	}
	return r.queryDestinationCategories(true)
}

func (r *postgresRepository) CreateCategory(cat models.Category) (models.Category, error) {
	if r.db == nil {
		return r.fallback.CreateCategory(cat)
	}
	_, err := r.db.Exec(`
		INSERT INTO categories (id, slug, name, module_type, description, icon_url, color_hex, sort_order, is_active, requires_trekking)
		VALUES ($1, $2, $3, 'destination', $4, $5, '#2E7D32',
		        COALESCE((SELECT MAX(sort_order) + 1 FROM categories WHERE module_type = 'destination'), 10),
		        $6, $7);
	`, cat.ID, cat.Slug, cat.Name, cat.Description, cat.IconURL, cat.IsActive, cat.RequiresTrekking)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "unique") || strings.Contains(strings.ToLower(err.Error()), "duplicate") {
			return models.Category{}, fmt.Errorf("Kategori '%s' sudah terdaftar", cat.Name)
		}
		return models.Category{}, err
	}
	return cat, nil
}

func (r *postgresRepository) UpdateCategory(id string, cat models.Category) (*models.Category, error) {
	if r.db == nil {
		return r.fallback.UpdateCategory(id, cat)
	}
	// Cocokkan baik lewat ID langsung maupun slug kanonis (mis. cat-alam-geopark -> slug alam-geopark pada row cat_dst_alam)
	slugLookup := strings.TrimPrefix(strings.ToLower(strings.TrimSpace(id)), "cat-")
	res, err := r.db.Exec(`
		UPDATE categories
		SET name = $1,
		    slug = $2,
		    description = $3,
		    icon_url = $4,
		    requires_trekking = $5,
		    is_active = $6,
		    updated_at = CURRENT_TIMESTAMP
		WHERE module_type = 'destination'
		  AND (LOWER(id) = LOWER($7) OR LOWER(slug) = LOWER($8));
	`, cat.Name, cat.Slug, cat.Description, cat.IconURL, cat.RequiresTrekking, cat.IsActive, id, slugLookup)
	if err != nil {
		if strings.Contains(strings.ToLower(err.Error()), "unique") || strings.Contains(strings.ToLower(err.Error()), "duplicate") {
			return nil, fmt.Errorf("Kategori '%s' sudah terdaftar", cat.Name)
		}
		return nil, err
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return nil, fmt.Errorf("Kategori '%s' tidak ditemukan", id)
	}
	cp := cat
	return &cp, nil
}

func (r *postgresRepository) DeleteCategory(id string) error {
	if r.db == nil {
		return r.fallback.DeleteCategory(id)
	}
	slugLookup := strings.TrimPrefix(strings.ToLower(strings.TrimSpace(id)), "cat-")
	res, err := r.db.Exec(`
		UPDATE categories
		SET is_active = FALSE, updated_at = CURRENT_TIMESTAMP
		WHERE module_type = 'destination'
		  AND (LOWER(id) = LOWER($1) OR LOWER(slug) = LOWER($2));
	`, id, slugLookup)
	if err != nil {
		return err
	}
	affected, _ := res.RowsAffected()
	if affected == 0 {
		return fmt.Errorf("Kategori '%s' tidak ditemukan", id)
	}
	return nil
}

func (r *postgresRepository) FindPending() []models.Destination {
	return r.FindAllWithSpatial(SpatialFilterParams{
		IncludePending:     true,
		VerificationStatus: "pending",
	})
}

func (r *postgresRepository) FindSubmissions(status string) []models.Destination {
	if r.db == nil {
		return r.fallback.FindSubmissions(status)
	}

	normStatus, ok := normalizeSubmissionStatusFilter(status)
	if !ok {
		normStatus = "all"
	}

	query := `
		SELECT 
			d.id, d.slug, d.name, COALESCE(d.category_id, ''), d.category, d.city_regency, d.description,
			d.latitude, d.longitude, d.elevation_m, d.cover_image, d.crowd_level,
			d.distance_km, d.travel_time_min, d.estimated_cost, d.is_hidden_gem,
			COALESCE(d.verification_status, 'verified'),
			d.verified_at, d.notification_sent_at,
			COALESCE(d.admin_notes, ''), COALESCE(d.submitted_by_user_id, ''), COALESCE(d.contributor_name, ''), COALESCE(d.taken_by, ''),
			COALESCE(d.checkin_enabled, FALSE), COALESCE(NULLIF(d.checkin_radius_m, 0), 200), COALESCE(NULLIF(d.checkin_points, 0), 50),
			d.qr_placard_code, d.opening_hours, d.created_at, d.updated_at
		FROM destinations d
		WHERE (
			COALESCE(d.submitted_by_user_id, '') <> ''
			OR COALESCE(d.contributor_name, '') <> ''
			OR LOWER(COALESCE(d.verification_status, 'verified')) IN ('pending', 'rejected')
		)
	`
	var args []interface{}
	if normStatus != "all" {
		query += " AND LOWER(COALESCE(d.verification_status, 'verified')) = $1"
		args = append(args, normStatus)
	}
	query += " ORDER BY GREATEST(COALESCE(d.verified_at, d.created_at), COALESCE(d.updated_at, d.created_at), d.created_at) DESC, d.created_at DESC, d.id DESC;"

	rows, err := r.db.Query(query, args...)
	if err != nil {
		return r.fallback.FindSubmissions(status)
	}
	defer rows.Close()

	results := make([]models.Destination, 0)
	for rows.Next() {
		d, scanErr := scanDestinationMetaRow(rows)
		if scanErr != nil {
			log.Printf("[Destination WARN] FindSubmissions scan failed: %v", scanErr)
			continue
		}
		r.populateRelations(&d)
		results = append(results, d)
	}
	sortSubmissionsDesc(results)
	return results
}

func (r *postgresRepository) FindBySubmittedUser(userID string) []models.Destination {
	trimmed := strings.TrimSpace(userID)
	if trimmed == "" {
		return make([]models.Destination, 0)
	}
	if r.db == nil {
		return r.fallback.FindBySubmittedUser(trimmed)
	}

	rows, err := r.db.Query(`
		SELECT 
			d.id, d.slug, d.name, COALESCE(d.category_id, ''), d.category, d.city_regency, d.description,
			d.latitude, d.longitude, d.elevation_m, d.cover_image, d.crowd_level,
			d.distance_km, d.travel_time_min, d.estimated_cost, d.is_hidden_gem,
			COALESCE(d.verification_status, 'verified'),
			d.verified_at, d.notification_sent_at,
			COALESCE(d.admin_notes, ''), COALESCE(d.submitted_by_user_id, ''), COALESCE(d.contributor_name, ''), COALESCE(d.taken_by, ''),
			COALESCE(d.checkin_enabled, FALSE), COALESCE(NULLIF(d.checkin_radius_m, 0), 200), COALESCE(NULLIF(d.checkin_points, 0), 50),
			d.qr_placard_code, d.opening_hours, d.created_at, d.updated_at
		FROM destinations d
		WHERE LOWER(COALESCE(d.submitted_by_user_id, '')) = LOWER($1)
		ORDER BY d.created_at DESC, d.id DESC;
	`, trimmed)
	if err != nil {
		return r.fallback.FindBySubmittedUser(trimmed)
	}
	defer rows.Close()

	results := make([]models.Destination, 0)
	for rows.Next() {
		d, scanErr := scanDestinationMetaRow(rows)
		if scanErr != nil {
			log.Printf("[Destination WARN] FindBySubmittedUser scan failed: %v", scanErr)
			continue
		}
		r.populateRelations(&d)
		results = append(results, d)
	}
	return results
}

func (r *postgresRepository) VerifyDestination(id string, status string) (*models.Destination, error) {
	return r.VerifyDestinationWithNotes(id, status, "")
}

func (r *postgresRepository) VerifyDestinationWithNotes(id string, status string, adminNotes string) (*models.Destination, error) {
	d, err := r.FindByID(id, false, 0, 0)
	if err != nil {
		return nil, err
	}

	now := time.Now()
	trimmedNotes := strings.TrimSpace(adminNotes)
	d.VerificationStatus = status
	d.AdminNotes = trimmedNotes
	d.UpdatedAt = now

	if r.db != nil {
		if strings.EqualFold(status, "verified") {
			var verifiedAt sql.NullTime
			err := r.db.QueryRow(`
				UPDATE destinations
				SET verification_status = $1, admin_notes = $2, verified_at = COALESCE(verified_at, NOW()), updated_at = NOW()
				WHERE id = $3
				RETURNING verified_at;
			`, status, trimmedNotes, d.ID).Scan(&verifiedAt)
			if err == nil && verifiedAt.Valid {
				vt := verifiedAt.Time
				d.VerifiedAt = &vt
			} else {
				if err != nil {
					_, _ = r.db.Exec(`UPDATE destinations SET verification_status = $1, updated_at = NOW() WHERE id = $2;`, status, d.ID)
				}
				if d.VerifiedAt == nil {
					vt := now
					d.VerifiedAt = &vt
				}
			}
		} else {
			if _, err := r.db.Exec(`UPDATE destinations SET verification_status = $1, admin_notes = $2, updated_at = NOW() WHERE id = $3;`, status, trimmedNotes, d.ID); err != nil {
				_, _ = r.db.Exec(`UPDATE destinations SET verification_status = $1, updated_at = NOW() WHERE id = $2;`, status, d.ID)
			}
		}
	}

	_, _ = r.fallback.VerifyDestinationWithNotes(id, status, trimmedNotes)
	d.IsNew = isDestinationNew(d.VerifiedAt)

	return d, nil
}

func (r *postgresRepository) MarkNotificationSent(id string) bool {
	key := strings.ToLower(strings.TrimSpace(id))
	if key == "" {
		return false
	}
	if r.db != nil {
		res, err := r.db.Exec(`
			UPDATE destinations
			SET notification_sent_at = NOW()
			WHERE (LOWER(id) = $1 OR LOWER(slug) = $1)
			  AND notification_sent_at IS NULL;
		`, key)
		if err == nil {
			if affected, affErr := res.RowsAffected(); affErr == nil {
				if affected > 0 {
					_ = r.fallback.MarkNotificationSent(id)
					return true
				}
				return false
			}
		}
	}
	return r.fallback.MarkNotificationSent(id)
}

func (r *postgresRepository) SaveOfflineBundle(destID, version string, payloadJSON []byte) {
	if len(payloadJSON) == 0 {
		return
	}
	bundleID := fmt.Sprintf("bundle-%s", destID)
	sizeKB := len(payloadJSON) / 1024
	if sizeKB <= 0 {
		sizeKB = 12
	}
	_, err := r.db.Exec(`
		INSERT INTO offline_bundles (id, destination_id, bundle_version, file_size_kb, map_tiles_url, compressed_payload, updated_at)
		VALUES ($1, $2, $3, $4, $5, $6::jsonb, NOW())
		ON CONFLICT (destination_id) DO UPDATE SET
			bundle_version = EXCLUDED.bundle_version,
			file_size_kb = EXCLUDED.file_size_kb,
			compressed_payload = EXCLUDED.compressed_payload,
			updated_at = NOW();
	`, bundleID, destID, version, sizeKB, fmt.Sprintf("https://cdn.wisgo.sumbarprov.go.id/tiles/%s.mbtiles", destID), string(payloadJSON))
	if err != nil {
		_, _ = r.db.Exec(`
			INSERT INTO offline_bundles (id, destination_id, bundle_version, map_tiles_url, compressed_package)
			VALUES ($1, $2, $3, $4, $5::jsonb)
			ON CONFLICT (destination_id) DO UPDATE SET
				bundle_version = EXCLUDED.bundle_version,
				compressed_package = EXCLUDED.compressed_package;
		`, bundleID, destID, version, fmt.Sprintf("https://cdn.wisgo.sumbarprov.go.id/tiles/%s.mbtiles", destID), string(payloadJSON))
	}
}

func (r *postgresRepository) ListNewTours(statusFilter string) []models.NewTour {
	rows, err := r.db.Query(`
		SELECT id, COALESCE(user_id, 'usr-tourist-01'), name, COALESCE(category_id, 'cat-hidden-gem'),
		       city_regency, COALESCE(description, ''), latitude, longitude,
		       COALESCE(tips_menjaga, ''), COALESCE(is_sensitive, FALSE), COALESCE(status, 'pending'),
		       COALESCE(created_at::text, NOW()::text)
		FROM new_tour
		ORDER BY created_at DESC;
	`)
	if err != nil {
		return r.fallback.ListNewTours(statusFilter)
	}
	defer rows.Close()

	fallbackMap := make(map[string]models.NewTour)
	for _, fb := range r.fallback.ListNewTours("") {
		fallbackMap[strings.ToLower(fb.ID)] = fb
	}

	st := strings.ToLower(strings.TrimSpace(statusFilter))
	var list []models.NewTour
	for rows.Next() {
		var n models.NewTour
		if err := rows.Scan(
			&n.ID, &n.UserID, &n.Name, &n.CategoryID,
			&n.CityRegency, &n.Description, &n.Latitude, &n.Longitude,
			&n.TipsMenjaga, &n.IsSensitive, &n.Status, &n.CreatedAt,
		); err == nil {
			n.Category = mapCategoryIDToName(n.CategoryID)
			if fb, ok := fallbackMap[strings.ToLower(n.ID)]; ok {
				n.Facilities = fb.Facilities
				n.EstimatedPrice = fb.EstimatedPrice
				n.PhotoURL = fb.PhotoURL
				n.SubmitterName = fb.SubmitterName
				n.SubmitterPhone = fb.SubmitterPhone
				n.AdminNotes = fb.AdminNotes
				n.MergedIntoDestinationID = fb.MergedIntoDestinationID
				n.MergedRole = fb.MergedRole
			} else {
				n.Facilities = []string{"Jalur Trekking", "Spot Foto Alami"}
				n.EstimatedPrice = "Rp 10.000 / orang"
				n.PhotoURL = "https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=900&q=80"
				n.SubmitterName = "Wisatawan Komunitas WISGO"
				n.SubmitterPhone = "6281234567890"
			}
			if st != "" && st != "all" && strings.ToLower(n.Status) != st {
				continue
			}
			list = append(list, n)
		}
	}

	if len(list) == 0 {
		return r.fallback.ListNewTours(statusFilter)
	}
	return list
}

func (r *postgresRepository) UpsertNewTour(tour models.NewTour) models.NewTour {
	saved := r.fallback.UpsertNewTour(tour)
	if r.db == nil {
		return saved
	}
	if _, err := r.db.Exec(`
		INSERT INTO new_tour (
			id, user_id, name, category_id, city_regency, description,
			latitude, longitude, tips_menjaga, is_sensitive, status,
			merged_into_destination_id, submitter_name, created_at
		) VALUES (
			$1, $2, $3, $4, $5, $6,
			$7, $8, $9, $10, $11,
			$12, $13, NOW()
		) ON CONFLICT (id) DO UPDATE SET
			name = EXCLUDED.name,
			category_id = EXCLUDED.category_id,
			city_regency = EXCLUDED.city_regency,
			description = EXCLUDED.description,
			latitude = EXCLUDED.latitude,
			longitude = EXCLUDED.longitude,
			tips_menjaga = EXCLUDED.tips_menjaga,
			is_sensitive = EXCLUDED.is_sensitive,
			status = EXCLUDED.status,
			merged_into_destination_id = COALESCE(NULLIF(EXCLUDED.merged_into_destination_id, ''), new_tour.merged_into_destination_id),
			submitter_name = COALESCE(NULLIF(EXCLUDED.submitter_name, ''), new_tour.submitter_name);
	`, saved.ID, saved.UserID, saved.Name, saved.CategoryID, saved.CityRegency,
		saved.Description, saved.Latitude, saved.Longitude, saved.TipsMenjaga,
		saved.IsSensitive, saved.Status, strings.TrimSpace(saved.MergedIntoDestinationID), strings.TrimSpace(saved.SubmitterName)); err != nil {
		_, _ = r.db.Exec(`
			INSERT INTO new_tour (
				id, user_id, name, category_id, city_regency, description,
				latitude, longitude, tips_menjaga, is_sensitive, status, created_at
			) VALUES (
				$1, $2, $3, $4, $5, $6,
				$7, $8, $9, $10, $11, NOW()
			) ON CONFLICT (id) DO UPDATE SET
				name = EXCLUDED.name,
				category_id = EXCLUDED.category_id,
				city_regency = EXCLUDED.city_regency,
				description = EXCLUDED.description,
				latitude = EXCLUDED.latitude,
				longitude = EXCLUDED.longitude,
				tips_menjaga = EXCLUDED.tips_menjaga,
				is_sensitive = EXCLUDED.is_sensitive,
				status = EXCLUDED.status;
		`, saved.ID, saved.UserID, saved.Name, saved.CategoryID, saved.CityRegency,
			saved.Description, saved.Latitude, saved.Longitude, saved.TipsMenjaga,
			saved.IsSensitive, saved.Status)
	}
	return saved
}

func (r *postgresRepository) fetchNewTourByIDFromDB(id string) (models.NewTour, bool) {
	if r.db == nil || strings.TrimSpace(id) == "" {
		return models.NewTour{}, false
	}
	var n models.NewTour
	err := r.db.QueryRow(`
		SELECT
			id,
			COALESCE(user_id, 'usr-tourist-01'),
			name,
			COALESCE(category_id, 'cat-hidden-gem'),
			city_regency,
			COALESCE(description, ''),
			latitude,
			longitude,
			COALESCE(tips_menjaga, ''),
			COALESCE(is_sensitive, FALSE),
			COALESCE(status, 'pending'),
			COALESCE(merged_into_destination_id, ''),
			COALESCE(submitter_name, ''),
			COALESCE(created_at::text, NOW()::text)
		FROM new_tour
		WHERE LOWER(id) = LOWER($1)
		LIMIT 1;
	`, strings.TrimSpace(id)).Scan(
		&n.ID, &n.UserID, &n.Name, &n.CategoryID,
		&n.CityRegency, &n.Description, &n.Latitude, &n.Longitude,
		&n.TipsMenjaga, &n.IsSensitive, &n.Status,
		&n.MergedIntoDestinationID, &n.SubmitterName, &n.CreatedAt,
	)
	if err != nil {
		// Fallback schema lama sebelum kolom merged_into_destination_id & submitter_name ditambahkan
		err = r.db.QueryRow(`
			SELECT
				id,
				COALESCE(user_id, 'usr-tourist-01'),
				name,
				COALESCE(category_id, 'cat-hidden-gem'),
				city_regency,
				COALESCE(description, ''),
				latitude,
				longitude,
				COALESCE(tips_menjaga, ''),
				COALESCE(is_sensitive, FALSE),
				COALESCE(status, 'pending'),
				COALESCE(created_at::text, NOW()::text)
			FROM new_tour
			WHERE LOWER(id) = LOWER($1)
			LIMIT 1;
		`, strings.TrimSpace(id)).Scan(
			&n.ID, &n.UserID, &n.Name, &n.CategoryID,
			&n.CityRegency, &n.Description, &n.Latitude, &n.Longitude,
			&n.TipsMenjaga, &n.IsSensitive, &n.Status, &n.CreatedAt,
		)
		if err != nil {
			return models.NewTour{}, false
		}
	}
	n.Category = mapCategoryIDToName(n.CategoryID)
	n.Facilities = []string{"Jalur Trekking", "Spot Foto Alami"}
	n.EstimatedPrice = "Rp 10.000 / orang"
	n.PhotoURL = "https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=900&q=80"
	if strings.TrimSpace(n.SubmitterName) == "" {
		n.SubmitterName = "Wisatawan Komunitas WISGO"
	}
	n.SubmitterPhone = "6281234567890"
	return n, true
}

func (r *postgresRepository) findExistingDestinationForNewTour(tour models.NewTour) *models.Destination {
	if r.db == nil {
		return nil
	}
	// 1. Cek merged_into_destination_id tersimpan
	if targetID := strings.TrimSpace(tour.MergedIntoDestinationID); targetID != "" {
		if existing, err := r.FindByID(targetID, false, 0, 0); err == nil && existing != nil {
			return existing
		}
	}
	// 2. Cek mirror dual-write nt-<destID> dari CreateHiddenGem
	if strings.HasPrefix(strings.ToLower(strings.TrimSpace(tour.ID)), "nt-") {
		mirrorID := strings.TrimSpace(tour.ID)[3:]
		if mirrorID != "" {
			if existing, err := r.FindByID(mirrorID, false, 0, 0); err == nil && existing != nil {
				return existing
			}
		}
	}
	// 3. Cek fallback nama destinasi terverifikasi saat sudah approved (lintas restart)
	if strings.EqualFold(tour.Status, "approved") {
		for _, existing := range r.FindAllWithSpatial(SpatialFilterParams{}) {
			if strings.EqualFold(strings.TrimSpace(existing.Name), strings.TrimSpace(tour.Name)) &&
				strings.EqualFold(existing.VerificationStatus, "verified") {
				cp := existing
				return &cp
			}
		}
	}
	return nil
}

func (r *postgresRepository) markNewTourApprovedInDB(id, destID string) {
	if r.db == nil || strings.TrimSpace(id) == "" {
		return
	}
	if _, err := r.db.Exec(
		`UPDATE new_tour SET status = 'approved', merged_into_destination_id = COALESCE(NULLIF($2, ''), merged_into_destination_id) WHERE LOWER(id) = LOWER($1);`,
		strings.TrimSpace(id), strings.TrimSpace(destID),
	); err != nil {
		_, _ = r.db.Exec(`UPDATE new_tour SET status = 'approved' WHERE LOWER(id) = LOWER($1);`, strings.TrimSpace(id))
	}
}

func (r *postgresRepository) hydrateNewTourIfMissing(id string) {
	for _, fb := range r.fallback.ListNewTours("") {
		if strings.EqualFold(fb.ID, strings.TrimSpace(id)) {
			return
		}
	}
	if tour, ok := r.fetchNewTourByIDFromDB(id); ok {
		_ = r.fallback.UpsertNewTour(tour)
	}
}

func (r *postgresRepository) ApproveNewTourToDestination(id string) (*models.Destination, *models.NewTour, error) {
	r.hydrateNewTourIfMissing(id)

	// Guard idempotency lintas restart & mirror dual-write nt-<destID>
	if r.db != nil {
		if tour, ok := r.fetchNewTourByIDFromDB(id); ok {
			if existing := r.findExistingDestinationForNewTour(tour); existing != nil {
				cp := *existing
				if !strings.EqualFold(cp.VerificationStatus, "verified") {
					if verified, err := r.VerifyDestinationWithNotes(cp.ID, "verified", ""); err == nil && verified != nil {
						cp = *verified
					}
				}
				tour.Status = "approved"
				tour.MergedIntoDestinationID = cp.ID
				r.markNewTourApprovedInDB(tour.ID, cp.ID)
				_ = r.fallback.UpsertNewTour(tour)
				return &cp, &tour, nil
			}
		}
	}

	dest, tour, err := r.fallback.ApproveNewTourToDestination(id)
	if err != nil {
		return nil, nil, err
	}
	if dest != nil {
		created := r.CreateCMS(*dest)
		dest = &created
		if tour != nil {
			tour.MergedIntoDestinationID = dest.ID
		}
		r.markNewTourApprovedInDB(id, dest.ID)
	} else {
		r.markNewTourApprovedInDB(id, "")
	}
	return dest, tour, nil
}

func (r *postgresRepository) RejectNewTour(id string, reason string) (*models.NewTour, error) {
	r.hydrateNewTourIfMissing(id)
	tour, err := r.fallback.RejectNewTour(id, reason)
	if err != nil {
		return nil, err
	}
	if r.db != nil {
		_, _ = r.db.Exec(`UPDATE new_tour SET status = 'rejected' WHERE LOWER(id) = LOWER($1);`, id)
	}
	return tour, nil
}

func (r *postgresRepository) MergeNewToursToDestination(req MergeNewToursInput) (*models.Destination, []models.NewTour, error) {
	for _, sid := range req.SubmissionIDs {
		r.hydrateNewTourIfMissing(sid)
	}

	// Guard idempotency lintas restart & mirror dual-write nt-<destID>
	if r.db != nil {
		primaryID := strings.TrimSpace(req.PrimaryDataSubmissionID)
		if primaryID == "" && len(req.SubmissionIDs) > 0 {
			primaryID = strings.TrimSpace(req.SubmissionIDs[0])
		}
		if primaryID != "" {
			if primaryTour, ok := r.fetchNewTourByIDFromDB(primaryID); ok {
				if existing := r.findExistingDestinationForNewTour(primaryTour); existing != nil {
					cp := *existing
					if !strings.EqualFold(cp.VerificationStatus, "verified") {
						if verified, err := r.VerifyDestinationWithNotes(cp.ID, "verified", ""); err == nil && verified != nil {
							cp = *verified
						}
					}
					updatedTours := make([]models.NewTour, 0, len(req.SubmissionIDs))
					for _, sid := range req.SubmissionIDs {
						if t, found := r.fetchNewTourByIDFromDB(sid); found {
							t.Status = "approved"
							t.MergedIntoDestinationID = cp.ID
							r.markNewTourApprovedInDB(t.ID, cp.ID)
							_ = r.fallback.UpsertNewTour(t)
							updatedTours = append(updatedTours, t)
						}
					}
					if len(updatedTours) == 0 {
						primaryTour.Status = "approved"
						primaryTour.MergedIntoDestinationID = cp.ID
						r.markNewTourApprovedInDB(primaryTour.ID, cp.ID)
						_ = r.fallback.UpsertNewTour(primaryTour)
						updatedTours = append(updatedTours, primaryTour)
					}
					return &cp, updatedTours, nil
				}
			}
		}
	}

	dest, tours, err := r.fallback.MergeNewToursToDestination(req)
	if err != nil {
		return nil, nil, err
	}
	destID := ""
	if dest != nil {
		created := r.CreateCMS(*dest)
		dest = &created
		destID = dest.ID
	}
	if r.db != nil {
		for i := range tours {
			tours[i].MergedIntoDestinationID = destID
			r.markNewTourApprovedInDB(tours[i].ID, destID)
		}
	}
	return dest, tours, nil
}


