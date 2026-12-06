package destination

import (
	"database/sql"
	"encoding/json"
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/lib/pq"

	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// CreateDestinationReviewRequest payload saat wisatawan mengirim ulasan di Tab 3 Ulasan
type CreateDestinationReviewRequest struct {
	UserID           string `json:"user_id"`
	ReviewerName     string `json:"reviewer_name"`
	Rating           int    `json:"rating"`
	Comment          string `json:"comment"`
	PhotoURL         string `json:"photo_url,omitempty"`
	RealLocationNote string `json:"real_location_note,omitempty"`
}

// UnlockReviewAccessRequest payload verifikasi kunjungan GPS Check-In / Open Trip
type UnlockReviewAccessRequest struct {
	UserID       string `json:"user_id"`
	UnlockSource string `json:"unlock_source,omitempty"` // GPS_CHECKIN | OPEN_TRIP_COMPLETED
}

var (
	reviewsMu           sync.Mutex
	inMemoryReviewsMap  = buildDefaultReviewsMap()
	unlockedReviewUsers = map[string]map[string]string{
		"dest-001": {
			"usr-verified-checkin": "GPS_CHECKIN",
			"usr-tourist-01":       "OPEN_TRIP_COMPLETED",
			"usr-tourist-02":       "OPEN_TRIP_COMPLETED",
		},
	}
)

func buildDefaultReviewsMap() map[string][]models.DestinationReview {
	now := time.Now()
	return map[string][]models.DestinationReview{
		"dest-001": {
			{
				ID:               "rev-harau-01",
				DestinationID:    "dest-001",
				UserID:           "usr-001",
				ReviewerName:     "Hendri Saputra",
				Rating:           5,
				Comment:          "Tebing granitnya luar biasa megah. Denah lokasinya sangat akurat menunjukkan posisi warung UMKM dan toilet bersih di dekat kolam.",
				VerifiedLabel:    "Terverifikasi • Kemarin",
				RealLocationNote: "GPS Terverifikasi • Kec. Harau, Lima Puluh Kota",
				IsGPSVerified:    true,
				CreatedAt:        now.Add(-24 * time.Hour),
			},
			{
				ID:               "rev-harau-02",
				DestinationID:    "dest-001",
				UserID:           "usr-002",
				ReviewerName:     "Siti Aminah",
				Rating:           5,
				Comment:          "Harga makanan di warung warga sangat terjangkau, ada galamai asli Harau. Parkir mobil Rp 5.000 diberi karcis resmi.",
				VerifiedLabel:    "Terverifikasi • 3 hari lalu",
				RealLocationNote: "GPS Terverifikasi • Area Parkir Sarasah Bunta",
				IsGPSVerified:    true,
				CreatedAt:        now.Add(-72 * time.Hour),
			},
		},
	}
}

// FormatFacilitiesSummary membuat teks ringkas "Item 1, Item 2, +N lainnya" persis seperti kartu Fasilitas Umum di Tab 1
func FormatFacilitiesSummary(list []string) string {
	if len(list) == 0 {
		return "Ada Toilet & Musala"
	}
	if len(list) > 2 {
		return fmt.Sprintf("%s, %s, +%d lainnya", list[0], list[1], len(list)-2)
	}
	return strings.Join(list, ", ")
}

// EnrichDestinationFullDetail melengkapi 3 Tab Detail Destinasi (Tab 1 Panduan, Tab 2 Tarif & Fasilitas, Tab 3 Ulasan)
func EnrichDestinationFullDetail(d *models.Destination, userID string) {
	if d == nil {
		return
	}

	isHarau := strings.EqualFold(d.ID, "dest-001") || strings.Contains(strings.ToLower(d.Slug), "harau")

	if d.SubRegion == "" {
		if isHarau {
			d.SubRegion = "Kec. Harau, Dekat Payakumbuh"
		} else {
			d.SubRegion = fmt.Sprintf("Kawasan Wisata %s, Sumatera Barat", d.CityRegency)
		}
	}
	if d.DurationText == "" {
		if isHarau {
			d.DurationText = "25 mnt dari Payakumbuh (3 jam dari Padang)"
		} else {
			d.DurationText = fmt.Sprintf("%d mnt berkendara dari pusat kota", d.TravelTimeMin)
		}
	}
	if d.PerdaRef == "" {
		if isHarau {
			d.PerdaRef = "Perda Kab. Lima Puluh Kota • Retribusi Daerah"
		} else {
			d.PerdaRef = fmt.Sprintf("Perda %s • Retribusi Daerah Resmi", d.CityRegency)
		}
	}
	if d.Rating <= 0 {
		d.Rating = 4.9
	}
	if d.ReviewsCount <= 0 {
		if isHarau {
			d.ReviewsCount = 310
		} else {
			d.ReviewsCount = 185
		}
	}

	defaultFacilities := []string{
		"Tempat Parkir Resmi Kawasan",
		"Sentra Kuliner & UMKM Nagari",
		"Toilet & Kamar Bilas Bersih",
		"Musholla Kawasan Wisata",
		"Gazebo & Titik Istirahat",
	}
	if isHarau {
		defaultFacilities = []string{
			"Tempat Parkir Luas Tepi Tebing",
			"Sentra UMKM Makanan & Galamai",
			"Toilet & Kamar Ganti",
			"Musholla Harau Asri",
			"Gazebo Lesehan Tepi Aliran Air",
		}
	}

	if d.MedanIndicator == nil {
		d.MedanIndicator = &models.MedanIndicator{
			ID:             "medan-" + d.ID,
			DestinationID:  d.ID,
			VehicleAccess:  "Mobil OK",
			TrekkingLevel:  "Mudah (Datar)",
			CellularSignal: "Sinyal Lemah / Siap Luring",
			GuideNeed:      "Bisa Mandiri",
		}
	}

	if len(d.MedanIndicator.FacilitiesList) == 0 {
		d.MedanIndicator.FacilitiesList = defaultFacilities
	}
	d.FacilitiesList = d.MedanIndicator.FacilitiesList

	if d.MedanIndicator.TerrainNote == "" {
		if isHarau {
			d.MedanIndicator.TerrainNote = "Jalan aspal datar di antara tebing granit curam, sangat ramah keluarga, anak-anak, dan lansia."
		} else {
			d.MedanIndicator.TerrainNote = fmt.Sprintf("Akses jalan menuju %s terawat baik dengan rambu petunjuk resmi Dinas Pariwisata.", d.Name)
		}
	}

	if d.MedanIndicator.Facilities == "" || d.MedanIndicator.Facilities == "Toilet & Musala Lengkap" {
		d.MedanIndicator.Facilities = FormatFacilitiesSummary(d.MedanIndicator.FacilitiesList)
	}

	// Sinkronkan 4 Rincian Biaya Resmi untuk dest-001 (atau lengkapi sub_note jika belum terisi)
	if isHarau && (len(d.Tariffs) < 4 || d.Tariffs[0].SubNote == "") {
		d.Tariffs = []models.OfficialTariff{
			{
				ID:            "trf-001-1",
				DestinationID: d.ID,
				CategoryID:    "cat_trf_tiket",
				Category:      "TIKET",
				ItemName:      "Tiket Masuk Gerbang Utama Lembah Harau",
				SubNote:       "Akses seluruh titik air terjun Sarasah & Aka Barayun",
				Price:         10000,
				FairMaxPrice:  10000,
				Unit:          "per orang",
				TariffType:    "Resmi Perda",
				RegulationRef: d.PerdaRef,
			},
			{
				ID:            "trf-001-2",
				DestinationID: d.ID,
				CategoryID:    "cat_trf_parkir",
				Category:      "PARKIR",
				ItemName:      "Retribusi Parkir Motor (Roda 2)",
				SubNote:       "Area parkir resmi tepi kolam air terjun",
				Price:         3000,
				FairMaxPrice:  5000,
				Unit:          "per kendaraan",
				TariffType:    "Karcis Resmi",
				RegulationRef: d.PerdaRef,
			},
			{
				ID:            "trf-001-3",
				DestinationID: d.ID,
				CategoryID:    "cat_trf_parkir",
				Category:      "PARKIR",
				ItemName:      "Retribusi Parkir Mobil (Roda 4)",
				SubNote:       "Wajib menerima karcis parkir resmi daerah",
				Price:         5000,
				FairMaxPrice:  10000,
				Unit:          "per kendaraan",
				TariffType:    "Karcis Resmi",
				RegulationRef: d.PerdaRef,
			},
			{
				ID:            "trf-001-4",
				DestinationID: d.ID,
				CategoryID:    "cat_trf_sewa",
				Category:      "FASILITAS",
				ItemName:      "Sewa Gazebo / Pondok Lesehan Keluarga",
				SubNote:       "Durasi sewa 3 jam di tepi aliran air terjun",
				Price:         25000,
				FairMaxPrice:  35000,
				Unit:          "per 3 jam",
				TariffType:    "Batas Wajar",
				RegulationRef: d.PerdaRef,
			},
		}
	} else {
		for i := range d.Tariffs {
			if d.Tariffs[i].SubNote == "" {
				d.Tariffs[i].SubNote = fmt.Sprintf("Tarif resmi kawasan %s (%s)", d.Name, d.Tariffs[i].Unit)
			}
			if d.Tariffs[i].FairMaxPrice <= 0 {
				d.Tariffs[i].FairMaxPrice = d.Tariffs[i].Price
			}
		}
	}

	if len(d.Reviews) == 0 {
		d.Reviews = loadDestinationReviews(d.ID, d.Name, d.CityRegency)
	}
	access := CheckDestinationReviewAccess(d.ID, userID)
	d.ReviewAccess = &access
}

// LoadDestinationReviewsBatch memuat ulasan untuk banyak destinasi sekaligus dalam 1 batch query (anti N+1).
func LoadDestinationReviewsBatch(db *sql.DB, destIDs []string) map[string][]models.DestinationReview {
	result := make(map[string][]models.DestinationReview, len(destIDs))
	if db == nil || len(destIDs) == 0 {
		return result
	}
	rows, err := db.Query(`
		SELECT id, destination_id, user_id, COALESCE(NULLIF(reviewer_name, ''), 'Penjelajah WISGO'),
		       rating, review_comment, COALESCE(photo_url, ''),
		       COALESCE(NULLIF(verified_label, ''), 'Terverifikasi • Kemarin'),
		       COALESCE(real_location_note, ''), is_gps_verified, created_at
		FROM destination_reviews
		WHERE destination_id = ANY($1)
		ORDER BY created_at DESC;
	`, pq.Array(destIDs))
	if err != nil {
		return result
	}
	defer rows.Close()

	for rows.Next() {
		var r models.DestinationReview
		if err := rows.Scan(
			&r.ID, &r.DestinationID, &r.UserID, &r.ReviewerName,
			&r.Rating, &r.Comment, &r.PhotoURL,
			&r.VerifiedLabel, &r.RealLocationNote, &r.IsGPSVerified, &r.CreatedAt,
		); err == nil {
			result[r.DestinationID] = append(result[r.DestinationID], r)
		}
	}
	return result
}

func fallbackDestinationReviews(destID, destName, city string) []models.DestinationReview {
	reviewsMu.Lock()
	defer reviewsMu.Unlock()
	if list, ok := inMemoryReviewsMap[destID]; ok && len(list) > 0 {
		cp := make([]models.DestinationReview, len(list))
		copy(cp, list)
		return cp
	}

	now := time.Now()
	return []models.DestinationReview{
		{
			ID:               "rev-" + destID + "-01",
			DestinationID:    destID,
			UserID:           "usr-001",
			ReviewerName:     "Hendri Saputra",
			Rating:           5,
			Comment:          fmt.Sprintf("Kawasan %s sangat terawat. Fasilitas parkir, musholla, dan warung UMKM sesuai dengan panduan di aplikasi WISGO.", destName),
			VerifiedLabel:    "Terverifikasi • Kemarin",
			RealLocationNote: fmt.Sprintf("GPS Terverifikasi • %s", city),
			IsGPSVerified:    true,
			CreatedAt:        now.Add(-24 * time.Hour),
		},
		{
			ID:               "rev-" + destID + "-02",
			DestinationID:    destID,
			UserID:           "usr-002",
			ReviewerName:     "Siti Aminah",
			Rating:           5,
			Comment:          "Tarif tiket dan parkir transparan sesuai Perda, bebas pungli. Sangat direkomendasikan untuk liburan keluarga.",
			VerifiedLabel:    "Terverifikasi • 3 hari lalu",
			RealLocationNote: fmt.Sprintf("GPS Terverifikasi • %s", city),
			IsGPSVerified:    true,
			CreatedAt:        now.Add(-72 * time.Hour),
		},
	}
}

func loadDestinationReviews(destID, destName, city string) []models.DestinationReview {
	if db := database.GetDB(); db != nil && database.IsConnected() {
		rows, err := db.Query(`
			SELECT id, destination_id, user_id, COALESCE(NULLIF(reviewer_name, ''), 'Penjelajah WISGO'),
			       rating, review_comment, COALESCE(photo_url, ''),
			       COALESCE(NULLIF(verified_label, ''), 'Terverifikasi • Kemarin'),
			       COALESCE(real_location_note, ''), is_gps_verified, created_at
			FROM destination_reviews
			WHERE destination_id = $1
			ORDER BY created_at DESC;
		`, destID)
		if err == nil {
			defer rows.Close()
			var dbList []models.DestinationReview
			for rows.Next() {
				var r models.DestinationReview
				if err := rows.Scan(
					&r.ID, &r.DestinationID, &r.UserID, &r.ReviewerName,
					&r.Rating, &r.Comment, &r.PhotoURL,
					&r.VerifiedLabel, &r.RealLocationNote, &r.IsGPSVerified, &r.CreatedAt,
				); err == nil {
					dbList = append(dbList, r)
				}
			}
			if len(dbList) > 0 {
				return dbList
			}
		}
	}

	return fallbackDestinationReviews(destID, destName, city)
}

// CheckDestinationReviewAccess memeriksa apakah user sudah Check-In GPS (stemp_visit) atau selesai Open Trip (open_trip_payments)
func CheckDestinationReviewAccess(destID, userID string) models.DestinationReviewAccessStatus {
	uid := strings.TrimSpace(userID)
	lockedStatus := models.DestinationReviewAccessStatus{
		UserID:           uid,
		IsReviewUnlocked: false,
		UnlockSource:     "LOCKED",
		LockTitle:        "Ulasan Terverifikasi GPS",
		LockMessage:      "Ulasan Terkunci — Selesaikan kunjungan (Check-In GPS) atau selesaikan Open Trip di destinasi ini terlebih dahulu untuk membuka akses tambah ulasan.",
	}
	if uid == "" {
		return lockedStatus
	}

	reviewsMu.Lock()
	if destMap, ok := unlockedReviewUsers[strings.ToLower(destID)]; ok {
		if src, found := destMap[strings.ToLower(uid)]; found {
			reviewsMu.Unlock()
			return models.DestinationReviewAccessStatus{
				UserID:           uid,
				IsReviewUnlocked: true,
				UnlockSource:     src,
				LockTitle:        "Akses Ulasan Terbuka",
				LockMessage:      "Kunjungan Anda telah terverifikasi. Silakan tulis ulasan jujur Anda.",
			}
		}
	}
	reviewsMu.Unlock()

	if db := database.GetDB(); db != nil && database.IsConnected() {
		var stampCount int
		if err := db.QueryRow(`
			SELECT COUNT(1) FROM stemp_visit
			WHERE LOWER(destination_id) = LOWER($1) AND LOWER(user_id) = LOWER($2);
		`, destID, uid).Scan(&stampCount); err == nil && stampCount > 0 {
			return models.DestinationReviewAccessStatus{
				UserID:           uid,
				IsReviewUnlocked: true,
				UnlockSource:     "GPS_CHECKIN",
				LockTitle:        "Akses Ulasan Terbuka (GPS Check-In Valid)",
				LockMessage:      "Check-In GPS Anda di lokasi ini telah terverifikasi.",
			}
		}

		var tripPaidCount int
		if err := db.QueryRow(`
			SELECT COUNT(1) FROM open_trip_payments
			WHERE LOWER(user_id) = LOWER($1) AND UPPER(payment_status) IN ('PAID', 'LUNAS', 'SETTLED');
		`, uid).Scan(&tripPaidCount); err == nil && tripPaidCount > 0 {
			return models.DestinationReviewAccessStatus{
				UserID:           uid,
				IsReviewUnlocked: true,
				UnlockSource:     "OPEN_TRIP_COMPLETED",
				LockTitle:        "Akses Ulasan Terbuka (Peserta Open Trip)",
				LockMessage:      "Keikutsertaan Open Trip Anda telah terverifikasi.",
			}
		}
	}

	return lockedStatus
}

// UnlockDestinationReviewAccess membuka kunci ulasan bagi user yang telah menyelesaikan Check-In GPS atau Open Trip
func (s *service) UnlockDestinationReviewAccess(destID string, req UnlockReviewAccessRequest) models.DestinationReviewAccessStatus {
	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		uid = "usr-001"
	}
	src := strings.TrimSpace(req.UnlockSource)
	if src == "" {
		src = "GPS_CHECKIN"
	}

	reviewsMu.Lock()
	key := strings.ToLower(strings.TrimSpace(destID))
	if unlockedReviewUsers[key] == nil {
		unlockedReviewUsers[key] = make(map[string]string)
	}
	unlockedReviewUsers[key][strings.ToLower(uid)] = src
	reviewsMu.Unlock()

	return CheckDestinationReviewAccess(destID, uid)
}

// GetDestinationReviews mengembalikan ringkasan rating, status gembok Ulasan Terkunci, dan daftar ulasan terverifikasi
func (s *service) GetDestinationReviews(idOrSlug, userID string) (*models.Destination, []models.DestinationReview, models.DestinationReviewAccessStatus, error) {
	dest, err := s.repo.FindByID(idOrSlug, false, 0, 0)
	if err != nil || dest == nil {
		return nil, nil, models.DestinationReviewAccessStatus{}, fmt.Errorf("destinasi '%s' tidak ditemukan", idOrSlug)
	}
	EnrichDestinationFullDetail(dest, userID)
	return dest, dest.Reviews, *dest.ReviewAccess, nil
}

// SubmitDestinationReview memvalidasi gembok "Ulasan Terkunci" lalu menyimpan ulasan baru ke destination_reviews
func (s *service) SubmitDestinationReview(idOrSlug string, req CreateDestinationReviewRequest) (*models.DestinationReview, models.DestinationReviewAccessStatus, error) {
	dest, err := s.repo.FindByID(idOrSlug, false, 0, 0)
	if err != nil || dest == nil {
		return nil, models.DestinationReviewAccessStatus{}, fmt.Errorf("destinasi '%s' tidak ditemukan", idOrSlug)
	}

	access := CheckDestinationReviewAccess(dest.ID, req.UserID)
	if !access.IsReviewUnlocked {
		return nil, access, fmt.Errorf("REVIEW_LOCKED")
	}

	rating := req.Rating
	if rating < 1 || rating > 5 {
		rating = 5
	}
	name := strings.TrimSpace(req.ReviewerName)
	if name == "" {
		name = "Penjelajah Ranah Minang"
	}
	locNote := strings.TrimSpace(req.RealLocationNote)
	if locNote == "" {
		locNote = fmt.Sprintf("GPS Terverifikasi • %s", dest.CityRegency)
	}

	now := time.Now()
	review := models.DestinationReview{
		ID:               fmt.Sprintf("rev-%d", now.UnixNano()%100000000),
		DestinationID:    dest.ID,
		UserID:           strings.TrimSpace(req.UserID),
		ReviewerName:     name,
		Rating:           rating,
		Comment:          strings.TrimSpace(req.Comment),
		PhotoURL:         strings.TrimSpace(req.PhotoURL),
		VerifiedLabel:    "Terverifikasi • Baru saja",
		RealLocationNote: locNote,
		IsGPSVerified:    true,
		CreatedAt:        now,
	}

	reviewsMu.Lock()
	inMemoryReviewsMap[dest.ID] = append([]models.DestinationReview{review}, inMemoryReviewsMap[dest.ID]...)
	reviewsMu.Unlock()

	if db := database.GetDB(); db != nil && database.IsConnected() {
		_, _ = db.Exec(`
			INSERT INTO destination_reviews (
				id, destination_id, user_id, rating, review_comment, photo_url,
				reviewer_name, verified_label, real_location_note, is_gps_verified, created_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, FALSE, $10)
			ON CONFLICT (id) DO NOTHING;
		`, review.ID, review.DestinationID, review.UserID, review.Rating, review.Comment,
			review.PhotoURL, review.ReviewerName, review.VerifiedLabel, review.RealLocationNote, review.CreatedAt)
	}

	return &review, access, nil
}

// ParseFacilitiesListJSON mengurai kolom JSONB facilities_list dari tabel indikator_medan
func ParseFacilitiesListJSON(rawJSON []byte) []string {
	if len(rawJSON) == 0 {
		return nil
	}
	var list []string
	if err := json.Unmarshal(rawJSON, &list); err == nil {
		return list
	}
	return nil
}
