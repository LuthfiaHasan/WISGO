package destination

import (
	"bytes"
	"crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"html"
	"image"
	"image/color"
	"image/draw"
	"image/png"
	"math"
	"net/http"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// ShareCardFacilityChip pill fasilitas yang tampil di bagian "Fasilitas Tersedia" Kartu/Stiker Jejak WISGO
type ShareCardFacilityChip struct {
	Key   string `json:"key"`   // parking | musholla | toilet | photo_spot | umkm | gazebo | wifi
	Label string `json:"label"` // Parkir | Musholla | Toilet | Spot Foto
	Icon  string `json:"icon"`  // parking | mosque | wc | camera | storefront | deck | wifi
}

// ShareCardPhotoPreset katalog preset foto wisata Sumbar untuk fitur "Ganti Foto Sendiri"
type ShareCardPhotoPreset struct {
	ID            string `json:"id"`
	DestinationID string `json:"destination_id,omitempty"`
	Title         string `json:"title"`
	Region        string `json:"region"`
	Category      string `json:"category"`
	PhotoURL      string `json:"photo_url"`
	Description   string `json:"description"`
}

// UploadedSharePhotoResponse respons setelah wisatawan mengunggah foto pribadi (multipart / base64 / url)
type UploadedSharePhotoResponse struct {
	PhotoID      string `json:"photo_id"`
	PhotoURL     string `json:"photo_url"`
	UploadFormat string `json:"upload_format"` // multipart | base64 | url
	MimeType     string `json:"mime_type"`
	SizeBytes    int    `json:"size_bytes"`
	UploadedAt   string `json:"uploaded_at"`
}

// SavedShareCardRecord arsip kartu/stiker Jejak WISGO yang tersimpan di cloud (tabel user_share_cards)
type SavedShareCardRecord struct {
	CardID          string                  `json:"card_id"`
	UserID          string                  `json:"user_id"`
	TripID          string                  `json:"trip_id,omitempty"`
	DestinationID   string                  `json:"destination_id"`
	DestinationName string                  `json:"destination_name"`
	LocationRegion  string                  `json:"location_region"`
	CategoryBadge   string                  `json:"category_badge"`
	Mode            string                  `json:"mode"` // full_card | transparent_sticker | explorer_footprint_card
	ShowQRCode      bool                    `json:"show_qr_code"`
	CustomPhotoURL  string                  `json:"custom_photo_url"`
	ProposerName    string                  `json:"proposer_name"`
	Caption         string                  `json:"caption"`
	Tagline         string                  `json:"tagline"`
	RatingScore     float64                 `json:"rating_score"`
	ExplorerCount   int                     `json:"explorer_count"`
	Facilities      []ShareCardFacilityChip `json:"facilities"`
	SVGImageURL     string                  `json:"svg_image_url"`
	PNGImageURL     string                  `json:"png_image_url"`
	CreatedAt       string                  `json:"created_at"`
}

// DestinationShareCardRequest opsional override saat GET/POST /api/v1/destinations/:id/share-card
type DestinationShareCardRequest struct {
	UserID            string   `json:"user_id,omitempty"`
	TripID            string   `json:"trip_id,omitempty"`
	Mode              string   `json:"mode,omitempty"` // full_card (default) | transparent_sticker
	ShowQRCode        *bool    `json:"show_qr_code,omitempty"`
	ProposerName      string   `json:"proposer_name,omitempty"`
	CustomPhotoURL    string   `json:"custom_photo_url,omitempty"`
	CustomPhotoBase64 string   `json:"custom_photo_base64,omitempty"`
	CategoryLabel     string   `json:"category_label,omitempty"`
	Rating            float64  `json:"rating,omitempty"`
	ExplorerCount     int      `json:"explorer_count,omitempty"`
	Caption           string   `json:"caption,omitempty"`
	Tagline           string   `json:"tagline,omitempty"`
	Facilities        []string `json:"facilities,omitempty"`
	StampNumber       int      `json:"stamp_number,omitempty"`
	VisitedCount      int      `json:"visited_count,omitempty"`
	TotalDestinations int      `json:"total_destinations,omitempty"`
	LevelTitle        string   `json:"level_title,omitempty"`
	TripDate          string   `json:"trip_date,omitempty"`
	BadgeTitle        string   `json:"badge_title,omitempty"`
	QRPayload         string   `json:"qr_payload,omitempty"`
	RequestBaseURL    string   `json:"-"`
	SaveToCloud       *bool    `json:"save_to_cloud,omitempty"`
}

// DestinationShareCardResponse struktur JSON + Gambar Visual untuk Tab "Stiker & Kartu" Jejak WISGO
type DestinationShareCardResponse struct {
	CardID            string                  `json:"card_id"`
	CardType          string                  `json:"card_type"`  // DESTINATION_PHOTO_CARD | DESTINATION_TRANSPARENT_STICKER
	ShareMode         string                  `json:"share_mode"` // PHOTO_ONLY_NO_LINK
	Mode              string                  `json:"mode"`       // full_card | transparent_sticker
	IsTransparent     bool                    `json:"is_transparent"`
	ShowQRCode        bool                    `json:"show_qr_code"`
	BrandLogoText     string                  `json:"brand_logo_text"`
	CategoryBadge     string                  `json:"category_badge"`
	DestinationID     string                  `json:"destination_id"`
	LocationNameLabel string                  `json:"location_name_label"`
	LocationName      string                  `json:"location_name"`
	LocationSubLabel  string                  `json:"location_sub_label"`
	LocationRegion    string                  `json:"location_region"`
	HeroPhotoURL      string                  `json:"hero_photo_url"`
	RatingLabel       string                  `json:"rating_label"`
	RatingScore       float64                 `json:"rating_score"`
	ExplorerCount     int                     `json:"explorer_count"`
	RatingSummaryText string                  `json:"rating_summary_text"`
	FacilitiesLabel   string                  `json:"facilities_label"`
	Facilities        []ShareCardFacilityChip `json:"facilities"`
	ProposerLabel     string                  `json:"proposer_label"`
	ProposerName      string                  `json:"proposer_name"`
	ProposerDisplay   string                  `json:"proposer_display"`
	Caption           string                  `json:"caption"`
	FooterTagline     string                  `json:"footer_tagline"`
	QRPlacardCode     string                  `json:"qr_placard_code"`
	QRPayload         string                  `json:"qr_payload"`
	QRImageURL        string                  `json:"qr_image_url"`
	QRSVGURL          string                  `json:"qr_svg_url"`
	SharePreviewURL   string                  `json:"share_preview_url"`
	StampNumber       int                     `json:"stamp_number"`
	VisitedCount      int                     `json:"visited_count"`
	TotalDestinations int                     `json:"total_destinations"`
	LevelTitle        string                  `json:"level_title"`
	TripDate          string                  `json:"trip_date"`
	BadgeTitle        string                  `json:"badge_title"`
	MedanIndicator    *models.MedanIndicator  `json:"medan_indicator,omitempty"`
	TicketPriceText   string                  `json:"ticket_price_text"`
	SavedToCloud      bool                    `json:"saved_to_cloud"`
	SVGImageURL       string                  `json:"svg_image_url"`
	PNGImageURL       string                  `json:"png_image_url"`
	SVGDataURI        string                  `json:"svg_data_uri"`
	PNGDataURI        string                  `json:"png_data_uri"`
	GeneratedAt       string                  `json:"generated_at"`
}

// ExplorerMapPin titik merah pada siluet Peta Sumatera Barat di Kartu Kanan (sudah bebas tumpuk / anti-dempet)
type ExplorerMapPin struct {
	DestinationID   string  `json:"destination_id"`
	DestinationName string  `json:"destination_name"`
	CityRegency     string  `json:"city_regency"`
	Latitude        float64 `json:"latitude"`
	Longitude       float64 `json:"longitude"`
	CanvasX         int     `json:"canvas_x"`
	CanvasY         int     `json:"canvas_y"`
	NormX           float64 `json:"norm_x"` // 0.0..1.0 relatif kanvas peta (siap pakai FE tanpa tumpuk)
	NormY           float64 `json:"norm_y"` // 0.0..1.0 relatif kanvas peta (siap pakai FE tanpa tumpuk)
}

// ExplorerMapCluster bulatan cluster lokasi wisata yang dijamin anti-dempet (jarak >= 44px antar bulatan)
type ExplorerMapCluster struct {
	ID           string   `json:"id"`
	Label        string   `json:"label"`
	Count        int      `json:"count"`
	CanvasX      int      `json:"canvas_x"`
	CanvasY      int      `json:"canvas_y"`
	NormX        float64  `json:"norm_x"`
	NormY        float64  `json:"norm_y"`
	RadiusPx     int      `json:"radius_px"`
	Destinations []string `json:"destinations"`
}

// ExplorerFootprintShareRequest input opsional saat POST /api/v1/gamification/share-card
type ExplorerFootprintShareRequest struct {
	UserID                string `json:"user_id,omitempty"`
	TripID                string `json:"trip_id,omitempty"`
	DestinationID         string `json:"destination_id,omitempty"`
	FullName              string `json:"full_name,omitempty"`
	AvatarURL             string `json:"avatar_url,omitempty"`
	LevelNumber           int    `json:"level_number,omitempty"`
	LevelTitle            string `json:"level_title,omitempty"`
	VisitedLocationsCount int    `json:"visited_locations_count,omitempty"`
	VisitedRegenciesCount int    `json:"visited_regencies_count,omitempty"`
	FavoriteCategory      string `json:"favorite_category,omitempty"`
	Mode                  string `json:"mode,omitempty"`
	ShowQRCode            *bool  `json:"show_qr_code,omitempty"`
	CustomPhotoURL        string `json:"custom_photo_url,omitempty"`
	Caption               string `json:"caption,omitempty"`
	QRPayload             string `json:"qr_payload,omitempty"`
	RequestBaseURL        string `json:"-"`
}

// ExplorerFootprintShareResponse struktur JSON + Gambar Visual untuk Kartu Kanan (Jejak Petualanganku)
type ExplorerFootprintShareResponse struct {
	CardID                string               `json:"card_id"`
	CardType              string               `json:"card_type"`  // EXPLORER_FOOTPRINT_PHOTO_CARD
	ShareMode             string               `json:"share_mode"` // PHOTO_ONLY_NO_LINK
	UserID                string               `json:"user_id"`
	FullName              string               `json:"full_name"`
	AvatarURL             string               `json:"avatar_url"`
	LevelNumber           int                  `json:"level_number"`
	LevelBadgeText        string               `json:"level_badge_text"` // Penjelajah Lv. 4
	SectionTitle          string               `json:"section_title"`    // Jejak Petualanganku
	VisitedLocationsCount int                  `json:"visited_locations_count"`
	VisitedRegenciesCount int                  `json:"visited_regencies_count"`
	FavoriteCategory      string               `json:"favorite_category"`
	PinSpacingPolicy      string               `json:"pin_spacing_policy"` // ANTI_OVERLAP_REPULSION_32PX_CLUSTER_52PX
	MapPins               []ExplorerMapPin     `json:"map_pins"`
	MapClusters           []ExplorerMapCluster `json:"map_clusters"`
	FooterBrand           string               `json:"footer_brand"`
	FooterCTA             string               `json:"footer_cta"`
	QRVerifyCode          string               `json:"qr_verify_code"`
	QRPayload             string               `json:"qr_payload"`
	QRImageURL            string               `json:"qr_image_url"`
	SharePreviewURL       string               `json:"share_preview_url"`
	SVGImageURL           string               `json:"svg_image_url"`
	PNGImageURL           string               `json:"png_image_url"`
	SVGDataURI            string               `json:"svg_data_uri"`
	PNGDataURI            string               `json:"png_data_uri"`
	GeneratedAt           string               `json:"generated_at"`
}

// In-memory store riwayat kartu (fallback saat offline / unit test & mirror cepat)
var (
	savedShareCardsMu  sync.RWMutex
	savedShareCardsMem = []SavedShareCardRecord{
		{
			CardID:          "share-dest-001-seed",
			UserID:          "usr-001",
			TripID:          "dest-001",
			DestinationID:   "dest-001",
			DestinationName: "Lembah Harau",
			LocationRegion:  "Kab. Lima Puluh Kota, Sumatera Barat",
			CategoryBadge:   "Wisata Alam",
			Mode:            "full_card",
			ShowQRCode:      true,
			CustomPhotoURL:  "https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=1200&q=80",
			ProposerName:    "fia",
			Caption:         "Menikmati megahnya tebing granit Lembah Harau tanpa khawatir hilang sinyal bersama WISGO!",
			Tagline:         "Jelajahi tanpa sinyal di WISGO",
			RatingScore:     4.9,
			ExplorerCount:   240,
			Facilities: []ShareCardFacilityChip{
				{Key: "parking", Label: "Parkir", Icon: "parking"},
				{Key: "musholla", Label: "Musholla", Icon: "mosque"},
				{Key: "toilet", Label: "Toilet", Icon: "wc"},
				{Key: "photo_spot", Label: "Spot Foto", Icon: "camera"},
			},
			SVGImageURL: "/api/v1/destinations/dest-001/share-card.svg?mode=full_card&show_qr_code=true",
			PNGImageURL: "/api/v1/destinations/dest-001/share-card.png?mode=full_card&show_qr_code=true",
			CreatedAt:   time.Now().Add(-2 * time.Hour).Format(time.RFC3339),
		},
	}
)

func normalizeShareCardMode(raw string) string {
	lower := strings.ToLower(strings.TrimSpace(raw))
	switch lower {
	case "transparent_sticker", "sticker", "transparent", "png_transparent", "stiker_transparan":
		return "transparent_sticker"
	default:
		return "full_card"
	}
}

func resolveShowQRCode(ptr *bool) bool {
	if ptr == nil {
		return true
	}
	return *ptr
}

// extractShareCardFacilities mengekstrak maksimal 4 chip "Fasilitas Tersedia" (Parkir, Musholla, Toilet, Spot Foto, dll.)
func extractShareCardFacilities(medan *models.MedanIndicator, custom []string) []ShareCardFacilityChip {
	var rawItems []string
	if len(custom) > 0 {
		rawItems = custom
	} else if medan != nil {
		if len(medan.FacilitiesList) > 0 {
			rawItems = append(rawItems, medan.FacilitiesList...)
		}
		if strings.TrimSpace(medan.Facilities) != "" {
			for _, part := range strings.Split(medan.Facilities, ",") {
				p := strings.TrimSpace(part)
				if p != "" && !strings.HasPrefix(p, "+") {
					rawItems = append(rawItems, p)
				}
			}
		}
	}

	seen := make(map[string]bool)
	var chips []ShareCardFacilityChip
	addChip := func(chip ShareCardFacilityChip) {
		if seen[chip.Key] || len(chips) >= 4 {
			return
		}
		seen[chip.Key] = true
		chips = append(chips, chip)
	}

	for _, item := range rawItems {
		lower := strings.ToLower(strings.TrimSpace(item))
		if lower == "" {
			continue
		}
		switch {
		case strings.Contains(lower, "parkir"):
			addChip(ShareCardFacilityChip{Key: "parking", Label: "Parkir", Icon: "parking"})
		case strings.Contains(lower, "mushol") || strings.Contains(lower, "masjid") || strings.Contains(lower, "surau") || strings.Contains(lower, "ibadah"):
			addChip(ShareCardFacilityChip{Key: "musholla", Label: "Musholla", Icon: "mosque"})
		case strings.Contains(lower, "toilet") || strings.Contains(lower, "wc") || strings.Contains(lower, "kamar mandi"):
			addChip(ShareCardFacilityChip{Key: "toilet", Label: "Toilet", Icon: "wc"})
		case strings.Contains(lower, "foto") || strings.Contains(lower, "spot") || strings.Contains(lower, "menara") || strings.Contains(lower, "view") || strings.Contains(lower, "gazebo"):
			addChip(ShareCardFacilityChip{Key: "photo_spot", Label: "Spot Foto", Icon: "camera"})
		case strings.Contains(lower, "warung") || strings.Contains(lower, "umkm") || strings.Contains(lower, "kuliner") || strings.Contains(lower, "kopi") || strings.Contains(lower, "kafe"):
			addChip(ShareCardFacilityChip{Key: "umkm", Label: "Kuliner UMKM", Icon: "storefront"})
		case strings.Contains(lower, "wifi") || strings.Contains(lower, "internet"):
			addChip(ShareCardFacilityChip{Key: "wifi", Label: "Wi-Fi", Icon: "wifi"})
		default:
			// Ambil label ringkas maksimal 14 karakter jika user mengirim fasilitas khusus
			if len(custom) > 0 {
				label := strings.TrimSpace(item)
				if len(label) > 14 {
					label = strings.TrimSpace(label[:14])
				}
				addChip(ShareCardFacilityChip{
					Key:   "custom_" + strings.ToLower(strings.ReplaceAll(label, " ", "_")),
					Label: label,
					Icon:  "check_circle",
				})
			}
		}
	}

	// Lengkapi hingga 4 chip default standar WISGO agar tampilan selalu proporsional seperti di desain UI
	defaults := []ShareCardFacilityChip{
		{Key: "parking", Label: "Parkir", Icon: "parking"},
		{Key: "musholla", Label: "Musholla", Icon: "mosque"},
		{Key: "toilet", Label: "Toilet", Icon: "wc"},
		{Key: "photo_spot", Label: "Spot Foto", Icon: "camera"},
	}
	if len(custom) == 0 {
		for _, def := range defaults {
			if len(chips) >= 4 {
				break
			}
			addChip(def)
		}
	}
	return chips
}

// GenerateDestinationShareCard menyusun data Tab "Stiker & Kartu" (Kartu Penuh & Stiker Transparan PNG) + merender SVG & PNG
func (s *service) GenerateDestinationShareCard(idOrSlug string, req DestinationShareCardRequest) (*DestinationShareCardResponse, []byte, []byte, error) {
	dest, err := s.repo.FindByID(idOrSlug, false, 0, 0)
	if err != nil || dest == nil {
		return nil, nil, nil, fmt.Errorf("destinasi '%s' tidak ditemukan", idOrSlug)
	}

	mode := normalizeShareCardMode(req.Mode)
	isTransparent := mode == "transparent_sticker"
	showQR := resolveShowQRCode(req.ShowQRCode)

	// 1. Default cerdas berbasis data destinasi BE-1
	ratingScore := dest.Rating
	if ratingScore <= 0 {
		ratingScore = 4.9
	}
	explorerCount := 240
	proposerName := "Budi"

	switch dest.ID {
	case "dest-001":
		if ratingScore <= 0 {
			ratingScore = 4.9
		}
		explorerCount = 240
		proposerName = "Budi"
	case "dest-002":
		explorerCount = 315
		proposerName = "Siti Rahma"
	case "dest-003", "dest-004":
		explorerCount = 420
		proposerName = "Doni Pratama"
	case "dest-005":
		explorerCount = 285
		proposerName = "Hendra Saputra"
	default:
		explorerCount = 180
		proposerName = "Komunitas Pokdarwis"
	}

	// 2. Cek data pengusul dari tabel new_tour (di memori maupun DB)
	for _, nt := range s.repo.ListNewTours("") {
		if strings.EqualFold(nt.Name, dest.Name) && strings.TrimSpace(nt.SubmitterName) != "" {
			proposerName = strings.TrimSpace(nt.SubmitterName)
			break
		}
	}

	// 3. Tarik langsung dari PostgreSQL (destination_reviews, stemp_visit, gaode_behavior_rankings, new_tour, users) bila terkoneksi
	stampNum := req.StampNumber
	visitedCount := req.VisitedCount
	totalDests := req.TotalDestinations
	if totalDests <= 0 {
		totalDests = 20
	}

	if db := database.GetDB(); db != nil && database.IsConnected() {
		var dbAvgRating float64
		var dbReviewCount int
		if err := db.QueryRow(`
			SELECT COALESCE(ROUND(AVG(rating)::numeric, 1), 0), COUNT(1)
			FROM destination_reviews
			WHERE destination_id = $1;
		`, dest.ID).Scan(&dbAvgRating, &dbReviewCount); err == nil && dbAvgRating > 0 {
			ratingScore = dbAvgRating
		}

		var dbStampCount int
		if err := db.QueryRow(`
			SELECT COUNT(1) FROM stemp_visit WHERE destination_id = $1;
		`, dest.ID).Scan(&dbStampCount); err == nil && dbStampCount > 0 {
			explorerCount = 235 + dbStampCount*5
		}

		var dbNavCount int
		if err := db.QueryRow(`
			SELECT COALESCE(active_nav_count_30d, 0)
			FROM gaode_behavior_rankings
			WHERE destination_id = $1;
		`, dest.ID).Scan(&dbNavCount); err == nil && dbNavCount > explorerCount {
			explorerCount = dbNavCount
		}

		var dbProposer string
		if err := db.QueryRow(`
			SELECT COALESCE(u.full_name, '')
			FROM new_tour n
			LEFT JOIN users u ON n.user_id = u.id
			WHERE LOWER(n.name) = LOWER($1)
			LIMIT 1;
		`, dest.Name).Scan(&dbProposer); err == nil && strings.TrimSpace(dbProposer) != "" {
			proposerName = strings.TrimSpace(dbProposer)
		}

		// Jika user_id diberikan dan belum ada override proposer_name, cek nama user & progres stempel user
		if uid := strings.TrimSpace(req.UserID); uid != "" {
			if strings.TrimSpace(req.ProposerName) == "" {
				var uName string
				if err := db.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, uid).Scan(&uName); err == nil && strings.TrimSpace(uName) != "" {
					proposerName = strings.TrimSpace(uName)
				}
			}
			if visitedCount <= 0 {
				var uStamps int
				if err := db.QueryRow(`SELECT COUNT(1) FROM stemp_visit WHERE user_id = $1;`, uid).Scan(&uStamps); err == nil && uStamps > 0 {
					visitedCount = uStamps
				}
			}
		}
	}

	if visitedCount <= 0 {
		visitedCount = 14
	}
	if stampNum <= 0 {
		stampNum = 4
	}

	// 4. Terapkan override bila dikirim lewat parameter/body
	if req.Rating > 0 {
		ratingScore = math.Round(req.Rating*10) / 10
	}
	if req.ExplorerCount > 0 {
		explorerCount = req.ExplorerCount
	}
	if strings.TrimSpace(req.ProposerName) != "" {
		proposerName = strings.TrimSpace(req.ProposerName)
	}

	// 5. Resolusi foto custom: bisa dari inline base64, URL custom, foto bawaan destinasi, atau fallback preset
	heroPhoto := strings.TrimSpace(dest.CoverImage)
	if heroPhoto == "" {
		if presets := s.GetShareCardPhotoPresets(dest.ID); len(presets) > 0 {
			heroPhoto = presets[0].PhotoURL
		}
	}
	if strings.TrimSpace(req.CustomPhotoBase64) != "" {
		if uploaded, upErr := s.saveBase64SharePhoto(req.CustomPhotoBase64); upErr == nil && uploaded != nil {
			heroPhoto = uploaded.PhotoURL
		}
	} else if strings.TrimSpace(req.CustomPhotoURL) != "" {
		customURL := strings.TrimSpace(req.CustomPhotoURL)
		if strings.HasPrefix(customURL, "data:image/") {
			if uploaded, upErr := s.saveBase64SharePhoto(customURL); upErr == nil && uploaded != nil {
				heroPhoto = uploaded.PhotoURL
			} else {
				heroPhoto = customURL
			}
		} else {
			heroPhoto = customURL
		}
	}

	catBadge := mapCategoryBadgeLabel(dest.Category)
	if strings.TrimSpace(req.CategoryLabel) != "" {
		catBadge = strings.TrimSpace(req.CategoryLabel)
	}

	// Pertahankan format rapi seperti screenshot: "Kab. Lima Puluh Kota, Sumatera Barat"
	cityDisplay := strings.TrimSpace(dest.CityRegency)
	if cityDisplay == "" {
		cityDisplay = "Sumatera Barat"
	}
	locationRegion := cityDisplay
	if !strings.Contains(strings.ToLower(cityDisplay), "sumatera barat") {
		locationRegion = fmt.Sprintf("%s, Sumatera Barat", cityDisplay)
	}

	tagline := "Jelajahi tanpa sinyal di WISGO"
	if isTransparent {
		tagline = "Dijelajahi bersama WISGO"
	}
	if strings.TrimSpace(req.Tagline) != "" {
		tagline = strings.TrimSpace(req.Tagline)
	}

	caption := strings.TrimSpace(req.Caption)
	if caption == "" {
		caption = fmt.Sprintf("Menjelajahi keindahan %s (%s) tanpa khawatir hilang sinyal bersama WISGO!", dest.Name, locationRegion)
	}

	levelTitle := strings.TrimSpace(req.LevelTitle)
	if levelTitle == "" {
		levelTitle = fmt.Sprintf("Penjelajah Lv. %d", stampNum)
	}
	tripDate := strings.TrimSpace(req.TripDate)
	if tripDate == "" {
		tripDate = time.Now().Format("02 Jan 2006")
	}
	badgeTitle := strings.TrimSpace(req.BadgeTitle)
	if badgeTitle == "" {
		badgeTitle = fmt.Sprintf("Terverifikasi %s", catBadge)
	}

	qrCode := dest.QRPlacardCode
	if qrCode == "" {
		qrCode = fmt.Sprintf("WISGO-%s", strings.ToUpper(dest.ID))
	}
	sharePreviewURL := BuildShareDestinationQRPayload(req.RequestBaseURL, dest.ID, "")
	qrPayload := BuildShareDestinationQRPayload(req.RequestBaseURL, dest.ID, req.QRPayload)
	qrImageURL := fmt.Sprintf("/api/v1/destinations/%s/qr.png", dest.ID)
	qrSVGURL := fmt.Sprintf("/api/v1/destinations/%s/qr.svg", dest.ID)
	if strings.TrimSpace(req.QRPayload) != "" {
		encP := url.QueryEscape(strings.TrimSpace(req.QRPayload))
		qrImageURL += "?qr_payload=" + encP
		qrSVGURL += "?qr_payload=" + encP
	}

	ticketSummary := "Gratis / Area Publik"
	if dest.EstimatedCost > 0 {
		ticketSummary = fmt.Sprintf("Rp %d / orang (Sesuai Perda)", int(dest.EstimatedCost))
	}

	facilities := extractShareCardFacilities(dest.MedanIndicator, req.Facilities)

	cardType := "DESTINATION_PHOTO_CARD"
	if isTransparent {
		cardType = "DESTINATION_TRANSPARENT_STICKER"
	}

	now := time.Now()
	cardID := fmt.Sprintf("share-%s-%s-%d", dest.ID, mode, now.UnixNano()%1000000)

	qParams := url.Values{}
	qParams.Set("mode", mode)
	qParams.Set("show_qr_code", fmt.Sprintf("%t", showQR))
	if strings.TrimSpace(req.ProposerName) != "" {
		qParams.Set("proposer_name", strings.TrimSpace(req.ProposerName))
	}
	if strings.TrimSpace(req.CustomPhotoURL) != "" && !strings.HasPrefix(strings.TrimSpace(req.CustomPhotoURL), "data:") {
		qParams.Set("custom_photo_url", strings.TrimSpace(req.CustomPhotoURL))
	}
	querySuffix := "?" + qParams.Encode()

	shouldSave := true
	if req.SaveToCloud != nil {
		shouldSave = *req.SaveToCloud
	}

	card := &DestinationShareCardResponse{
		CardID:            cardID,
		CardType:          cardType,
		ShareMode:         "PHOTO_ONLY_NO_LINK",
		Mode:              mode,
		IsTransparent:     isTransparent,
		ShowQRCode:        showQR,
		BrandLogoText:     "WISGO",
		CategoryBadge:     catBadge,
		DestinationID:     dest.ID,
		LocationNameLabel: "Nama Lokasi",
		LocationName:      dest.Name,
		LocationSubLabel:  "Lokasi",
		LocationRegion:    locationRegion,
		HeroPhotoURL:      heroPhoto,
		RatingLabel:       "Rating & Aktivitas",
		RatingScore:       ratingScore,
		ExplorerCount:     explorerCount,
		RatingSummaryText: fmt.Sprintf("%.1f • %d+ Penjelajah Telah Berkunjung", ratingScore, explorerCount),
		FacilitiesLabel:   "Fasilitas Tersedia",
		Facilities:        facilities,
		ProposerLabel:     "Pengusul",
		ProposerName:      proposerName,
		ProposerDisplay:   fmt.Sprintf("Diusulkan oleh: %s", proposerName),
		Caption:           caption,
		FooterTagline:     tagline,
		QRPlacardCode:     qrCode,
		QRPayload:         qrPayload,
		QRImageURL:        qrImageURL,
		QRSVGURL:          qrSVGURL,
		SharePreviewURL:   sharePreviewURL,
		StampNumber:       stampNum,
		VisitedCount:      visitedCount,
		TotalDestinations: totalDests,
		LevelTitle:        levelTitle,
		TripDate:          tripDate,
		BadgeTitle:        badgeTitle,
		MedanIndicator:    dest.MedanIndicator,
		TicketPriceText:   ticketSummary,
		SavedToCloud:      shouldSave,
		SVGImageURL:       fmt.Sprintf("/api/v1/destinations/%s/share-card.svg%s", dest.ID, querySuffix),
		PNGImageURL:       fmt.Sprintf("/api/v1/destinations/%s/share-card.png%s", dest.ID, querySuffix),
		GeneratedAt:       now.Format(time.RFC3339),
	}

	svgBytes := RenderDestinationShareCardSVG(card)
	pngBytes := RenderDestinationShareCardPNG(card)

	card.SVGDataURI = "data:image/svg+xml;base64," + base64.StdEncoding.EncodeToString(svgBytes)
	card.PNGDataURI = "data:image/png;base64," + base64.StdEncoding.EncodeToString(pngBytes)

	if shouldSave {
		uid := strings.TrimSpace(req.UserID)
		if uid == "" {
			uid = "usr-001"
		}
		tripID := strings.TrimSpace(req.TripID)
		if tripID == "" {
			tripID = dest.ID
		}
		record := SavedShareCardRecord{
			CardID:          card.CardID,
			UserID:          uid,
			TripID:          tripID,
			DestinationID:   dest.ID,
			DestinationName: card.LocationName,
			LocationRegion:  card.LocationRegion,
			CategoryBadge:   card.CategoryBadge,
			Mode:            card.Mode,
			ShowQRCode:      card.ShowQRCode,
			CustomPhotoURL:  card.HeroPhotoURL,
			ProposerName:    card.ProposerName,
			Caption:         card.Caption,
			Tagline:         card.FooterTagline,
			RatingScore:     card.RatingScore,
			ExplorerCount:   card.ExplorerCount,
			Facilities:      card.Facilities,
			SVGImageURL:     card.SVGImageURL,
			PNGImageURL:     card.PNGImageURL,
			CreatedAt:       card.GeneratedAt,
		}
		persistSavedShareCard(record)
	}

	return card, svgBytes, pngBytes, nil
}

// GetShareCardPhotoPresets mengembalikan katalog foto wisata Sumbar untuk fitur "Ganti Foto Sendiri"
func (s *service) GetShareCardPhotoPresets(destinationID string) []ShareCardPhotoPreset {
	presets := []ShareCardPhotoPreset{
		{
			ID:            "preset-harau-tebing",
			DestinationID: "dest-001",
			Title:         "Tebing Granit Lembah Harau",
			Region:        "Kab. Lima Puluh Kota",
			Category:      "Wisata Alam",
			PhotoURL:      "https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=1200&q=80",
			Description:   "Lanskap lembah hijau dengan tebing granit menjulang di bawah langit cerah.",
		},
		{
			ID:            "preset-maninjau-sunrise",
			DestinationID: "dest-003",
			Title:         "Kabut Pagi Danau Maninjau",
			Region:        "Kab. Agam",
			Category:      "Wisata Alam",
			PhotoURL:      "https://images.unsplash.com/photo-1470071459604-3b5ec3a7fe05?auto=format&fit=crop&w=1200&q=80",
			Description:   "Panorama danau kaldera dan perbukitan berkabut dari Kelok 44 & Puncak Lawang.",
		},
		{
			ID:            "preset-jam-gadang",
			DestinationID: "dest-002",
			Title:         "Ikon Jam Gadang Bukittinggi",
			Region:        "Kota Bukittinggi",
			Category:      "Wisata Budaya",
			PhotoURL:      "https://images.unsplash.com/photo-1588668214407-6ea9a6d8c272?auto=format&fit=crop&w=1200&q=80",
			Description:   "Suasana senja hangat di jantung kota wisata Bukittinggi.",
		},
		{
			ID:            "preset-carocok-senja",
			DestinationID: "dest-005",
			Title:         "Teluk & Pantai Carocok Painan",
			Region:        "Kab. Pesisir Selatan",
			Category:      "Wisata Alam",
			PhotoURL:      "https://images.unsplash.com/photo-1507525428034-b723cf961d3e?auto=format&fit=crop&w=1200&q=80",
			Description:   "Air laut jernih kebiruan di pesisir selatan Ranah Minang.",
		},
		{
			ID:            "preset-pagaruyung-adat",
			DestinationID: "dest-004",
			Title:         "Istano Basa Pagaruyung",
			Region:        "Kab. Tanah Datar",
			Category:      "Wisata Budaya",
			PhotoURL:      "https://images.unsplash.com/photo-1501785888041-af3ef285b470?auto=format&fit=crop&w=1200&q=80",
			Description:   "Kemegahan arsitektur Rumah Gadang di dataran tinggi Tanah Datar.",
		},
		{
			ID:            "preset-kelok-sembilan",
			DestinationID: "dest-006",
			Title:         "Jembatan Layang Kelok 9",
			Region:        "Kab. Lima Puluh Kota",
			Category:      "Wisata Alam",
			PhotoURL:      "https://images.unsplash.com/photo-1464822759023-fed622ff2c3b?auto=format&fit=crop&w=1200&q=80",
			Description:   "Liku ikonik perbukitan hijau penghubung Sumatera Barat dan Riau.",
		},
	}

	destID := strings.TrimSpace(destinationID)
	if destID == "" {
		return presets
	}

	// Tambahkan foto resmi destinasi target (jika ada di repo) di posisi paling atas
	var prioritized []ShareCardPhotoPreset
	if dest, err := s.repo.FindByID(destID, false, 0, 0); err == nil && dest != nil && strings.TrimSpace(dest.CoverImage) != "" {
		prioritized = append(prioritized, ShareCardPhotoPreset{
			ID:            "preset-official-" + dest.ID,
			DestinationID: dest.ID,
			Title:         "Foto Resmi " + dest.Name,
			Region:        dest.CityRegency,
			Category:      mapCategoryBadgeLabel(dest.Category),
			PhotoURL:      dest.CoverImage,
			Description:   "Foto sampul resmi katalog WISGO untuk " + dest.Name,
		})
	}
	for _, p := range presets {
		if strings.EqualFold(p.DestinationID, destID) {
			prioritized = append(prioritized, p)
		}
	}
	for _, p := range presets {
		if !strings.EqualFold(p.DestinationID, destID) {
			prioritized = append(prioritized, p)
		}
	}
	return prioritized
}

// SaveUploadedSharePhoto menyimpan file foto pribadi hasil upload (multipart / base64) ke ./uploads/share-cards/
func (s *service) SaveUploadedSharePhoto(rawBytes []byte, originalName, contentType, uploadFormat string) (*UploadedSharePhotoResponse, error) {
	const maxSize = 8 << 20 // 8 MB
	if len(rawBytes) == 0 {
		return nil, fmt.Errorf("file foto kosong")
	}
	if len(rawBytes) > maxSize {
		return nil, fmt.Errorf("ukuran foto melebihi batas maksimal 8 MB")
	}

	detectedMime := strings.ToLower(strings.TrimSpace(contentType))
	if detectedMime == "" || detectedMime == "application/octet-stream" {
		detectedMime = strings.ToLower(http.DetectContentType(rawBytes))
	}

	ext := ".jpg"
	switch {
	case strings.Contains(detectedMime, "png") || strings.HasSuffix(strings.ToLower(originalName), ".png"):
		ext = ".png"
		detectedMime = "image/png"
	case strings.Contains(detectedMime, "webp") || strings.HasSuffix(strings.ToLower(originalName), ".webp"):
		ext = ".webp"
		detectedMime = "image/webp"
	case strings.Contains(detectedMime, "jpeg") || strings.Contains(detectedMime, "jpg") ||
		strings.HasSuffix(strings.ToLower(originalName), ".jpg") || strings.HasSuffix(strings.ToLower(originalName), ".jpeg"):
		ext = ".jpg"
		detectedMime = "image/jpeg"
	default:
		return nil, fmt.Errorf("format foto tidak didukung (%s): gunakan JPG, PNG, atau WEBP", detectedMime)
	}

	randBuf := make([]byte, 6)
	_, _ = rand.Read(randBuf)
	photoID := fmt.Sprintf("scphoto-%d-%s", time.Now().Unix(), hex.EncodeToString(randBuf))
	fileName := photoID + ext

	uploadDir := filepath.Join("uploads", "share-cards")
	if err := os.MkdirAll(uploadDir, 0o755); err != nil {
		return nil, fmt.Errorf("gagal menyiapkan direktori upload: %w", err)
	}

	fullPath := filepath.Join(uploadDir, fileName)
	if err := os.WriteFile(fullPath, rawBytes, 0o644); err != nil {
		return nil, fmt.Errorf("gagal menyimpan file foto: %w", err)
	}

	if uploadFormat == "" {
		uploadFormat = "multipart"
	}

	return &UploadedSharePhotoResponse{
		PhotoID:      photoID,
		PhotoURL:     "/uploads/share-cards/" + fileName,
		UploadFormat: uploadFormat,
		MimeType:     detectedMime,
		SizeBytes:    len(rawBytes),
		UploadedAt:   time.Now().Format(time.RFC3339),
	}, nil
}

func (s *service) saveBase64SharePhoto(raw string) (*UploadedSharePhotoResponse, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return nil, fmt.Errorf("data base64 kosong")
	}

	mimeType := "image/png"
	payload := trimmed
	if strings.HasPrefix(trimmed, "data:") {
		parts := strings.SplitN(trimmed, ",", 2)
		if len(parts) != 2 {
			return nil, fmt.Errorf("format data URI base64 tidak valid")
		}
		header := parts[0]
		payload = parts[1]
		if strings.Contains(header, "image/jpeg") || strings.Contains(header, "image/jpg") {
			mimeType = "image/jpeg"
		} else if strings.Contains(header, "image/webp") {
			mimeType = "image/webp"
		} else if strings.Contains(header, "image/png") {
			mimeType = "image/png"
		}
	}

	decoded, err := base64.StdEncoding.DecodeString(strings.TrimSpace(payload))
	if err != nil {
		decoded, err = base64.RawStdEncoding.DecodeString(strings.TrimSpace(payload))
		if err != nil {
			return nil, fmt.Errorf("gagal mendekode gambar base64: %w", err)
		}
	}

	return s.SaveUploadedSharePhoto(decoded, "upload", mimeType, "base64")
}

func persistSavedShareCard(rec SavedShareCardRecord) {
	// 1. Simpan ke memori (terbaru di paling atas)
	savedShareCardsMu.Lock()
	filtered := make([]SavedShareCardRecord, 0, len(savedShareCardsMem)+1)
	filtered = append(filtered, rec)
	for _, existing := range savedShareCardsMem {
		if existing.CardID != rec.CardID {
			filtered = append(filtered, existing)
		}
	}
	if len(filtered) > 200 {
		filtered = filtered[:200]
	}
	savedShareCardsMem = filtered
	savedShareCardsMu.Unlock()

	// 2. Simpan persisten ke PostgreSQL (tabel user_share_cards) bila terkoneksi
	if db := database.GetDB(); db != nil && database.IsConnected() {
		facBytes, _ := json.Marshal(rec.Facilities)
		if len(facBytes) == 0 {
			facBytes = []byte("[]")
		}
		_, _ = db.Exec(`
			INSERT INTO user_share_cards (
				id, user_id, trip_id, destination_id, destination_name, location_region,
				category_badge, mode, show_qr_code, custom_photo_url, proposer_name,
				caption, tagline, rating_score, explorer_count, facilities_json,
				svg_url, png_url, created_at, updated_at
			)
			VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16::jsonb, $17, $18, NOW(), NOW())
			ON CONFLICT (id) DO UPDATE SET
				mode = EXCLUDED.mode,
				show_qr_code = EXCLUDED.show_qr_code,
				custom_photo_url = EXCLUDED.custom_photo_url,
				proposer_name = EXCLUDED.proposer_name,
				caption = EXCLUDED.caption,
				facilities_json = EXCLUDED.facilities_json,
				svg_url = EXCLUDED.svg_url,
				png_url = EXCLUDED.png_url,
				updated_at = NOW();
		`, rec.CardID, rec.UserID, rec.TripID, rec.DestinationID, rec.DestinationName, rec.LocationRegion,
			rec.CategoryBadge, rec.Mode, rec.ShowQRCode, rec.CustomPhotoURL, rec.ProposerName,
			rec.Caption, rec.Tagline, rec.RatingScore, rec.ExplorerCount, string(facBytes),
			rec.SVGImageURL, rec.PNGImageURL)
	}
}

// ListSavedShareCards mengambil riwayat kartu & stiker Jejak WISGO tersimpan milik user
func (s *service) ListSavedShareCards(userID, destinationID, mode string) []SavedShareCardRecord {
	uid := strings.TrimSpace(userID)
	destID := strings.TrimSpace(destinationID)
	modeFilter := strings.TrimSpace(mode)
	if modeFilter != "" {
		modeFilter = normalizeShareCardMode(modeFilter)
	}

	if db := database.GetDB(); db != nil && database.IsConnected() {
		query := `
			SELECT id, user_id, COALESCE(trip_id, ''), COALESCE(destination_id, ''),
			       COALESCE(destination_name, ''), COALESCE(location_region, ''),
			       COALESCE(category_badge, ''), COALESCE(mode, 'full_card'),
			       COALESCE(show_qr_code, TRUE), COALESCE(custom_photo_url, ''),
			       COALESCE(proposer_name, ''), COALESCE(caption, ''),
			       COALESCE(tagline, 'Jelajahi tanpa sinyal di WISGO'),
			       COALESCE(rating_score, 4.9), COALESCE(explorer_count, 240),
			       COALESCE(facilities_json::text, '[]'),
			       COALESCE(svg_url, ''), COALESCE(png_url, ''), created_at
			FROM user_share_cards
			WHERE ($1 = '' OR user_id = $1)
			  AND ($2 = '' OR destination_id = $2)
			  AND ($3 = '' OR mode = $3)
			ORDER BY created_at DESC
			LIMIT 50;
		`
		rows, err := db.Query(query, uid, destID, modeFilter)
		if err == nil {
			defer rows.Close()
			var list []SavedShareCardRecord
			for rows.Next() {
				var r SavedShareCardRecord
				var facJSON string
				var createdAt time.Time
				if err := rows.Scan(
					&r.CardID, &r.UserID, &r.TripID, &r.DestinationID,
					&r.DestinationName, &r.LocationRegion, &r.CategoryBadge, &r.Mode,
					&r.ShowQRCode, &r.CustomPhotoURL, &r.ProposerName, &r.Caption,
					&r.Tagline, &r.RatingScore, &r.ExplorerCount, &facJSON,
					&r.SVGImageURL, &r.PNGImageURL, &createdAt,
				); err == nil {
					_ = json.Unmarshal([]byte(facJSON), &r.Facilities)
					r.CreatedAt = createdAt.Format(time.RFC3339)
					list = append(list, r)
				}
			}
			if list != nil {
				return list
			}
		}
	}

	// Fallback in-memory
	savedShareCardsMu.RLock()
	defer savedShareCardsMu.RUnlock()
	var out []SavedShareCardRecord
	for _, r := range savedShareCardsMem {
		if uid != "" && !strings.EqualFold(r.UserID, uid) {
			continue
		}
		if destID != "" && !strings.EqualFold(r.DestinationID, destID) {
			continue
		}
		if modeFilter != "" && !strings.EqualFold(r.Mode, modeFilter) {
			continue
		}
		out = append(out, r)
	}
	if out == nil {
		return []SavedShareCardRecord{}
	}
	return out
}

// DeleteSavedShareCard menghapus kartu/stiker dari arsip cloud user
func (s *service) DeleteSavedShareCard(cardID, userID string) error {
	cid := strings.TrimSpace(cardID)
	uid := strings.TrimSpace(userID)
	if cid == "" {
		return fmt.Errorf("card_id tidak boleh kosong")
	}

	deleted := false
	if db := database.GetDB(); db != nil && database.IsConnected() {
		res, err := db.Exec(`
			DELETE FROM user_share_cards
			WHERE id = $1 AND ($2 = '' OR user_id = $2);
		`, cid, uid)
		if err == nil {
			if n, _ := res.RowsAffected(); n > 0 {
				deleted = true
			}
		}
	}

	savedShareCardsMu.Lock()
	var kept []SavedShareCardRecord
	for _, r := range savedShareCardsMem {
		if r.CardID == cid && (uid == "" || strings.EqualFold(r.UserID, uid)) {
			deleted = true
			continue
		}
		kept = append(kept, r)
	}
	savedShareCardsMem = kept
	savedShareCardsMu.Unlock()

	if !deleted {
		return fmt.Errorf("kartu '%s' tidak ditemukan", cid)
	}
	return nil
}

// GenerateExplorerFootprintShareCard menyusun data Kartu Kanan (Jejak Petualanganku) dari DB + merender SVG & PNG
func (s *service) GenerateExplorerFootprintShareCard(req ExplorerFootprintShareRequest) (*ExplorerFootprintShareResponse, []byte, []byte) {
	userID := strings.TrimSpace(req.UserID)
	if userID == "" {
		userID = "usr-001"
	}

	fullName := strings.TrimSpace(req.FullName)
	if fullName == "" {
		fullName = "Latifa Keysha"
	}
	avatarURL := strings.TrimSpace(req.AvatarURL)
	if avatarURL == "" {
		avatarURL = "https://images.unsplash.com/photo-1534528741775-53994a69daeb?auto=format&fit=crop&w=300&q=80"
	}

	allDests := s.repo.FindAllWithSpatial(SpatialFilterParams{})
	visitedDests := allDests
	if len(visitedDests) > 14 {
		visitedDests = visitedDests[:14]
	}

	// Cek data asli user & stemp_visit dari PostgreSQL bila terkoneksi
	if db := database.GetDB(); db != nil && database.IsConnected() {
		if strings.TrimSpace(req.FullName) == "" {
			var dbName string
			if err := db.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, userID).Scan(&dbName); err == nil && strings.TrimSpace(dbName) != "" {
				fullName = strings.TrimSpace(dbName)
			}
		}

		rows, err := db.Query(`
			SELECT d.id, d.name, d.city_regency, d.category, d.latitude, d.longitude
			FROM stemp_visit sv
			JOIN destinations d ON sv.destination_id = d.id
			WHERE sv.user_id = $1
			ORDER BY sv.checked_in_at DESC;
		`, userID)
		if err == nil {
			defer rows.Close()
			var dbVisited []models.Destination
			for rows.Next() {
				var d models.Destination
				if err := rows.Scan(&d.ID, &d.Name, &d.CityRegency, &d.Category, &d.Latitude, &d.Longitude); err == nil {
					dbVisited = append(dbVisited, d)
				}
			}
			if len(dbVisited) >= 5 {
				visitedDests = dbVisited
			}
		}
	}

	// Hitung jumlah lokasi, kabupaten/kota unik, dan kategori favorit
	regencySet := make(map[string]bool)
	categoryCount := make(map[string]int)
	var pins []ExplorerMapPin

	for _, d := range visitedDests {
		if d.CityRegency != "" {
			regencySet[d.CityRegency] = true
		}
		shortCat := mapShortFavoriteCategory(d.Category)
		categoryCount[shortCat]++

		cx, cy := projectSumbarGPSOnCard(d.Latitude, d.Longitude)
		pins = append(pins, ExplorerMapPin{
			DestinationID:   d.ID,
			DestinationName: d.Name,
			CityRegency:     d.CityRegency,
			Latitude:        d.Latitude,
			Longitude:       d.Longitude,
			CanvasX:         cx,
			CanvasY:         cy,
		})
	}

	// Terapkan algoritma Anti-Tumpuk (Minimum Spacing / Force Repulsion) agar titik peta tidak dempet
	pins = spreadOverlappingPins(pins, 32.0)
	clusters := buildNonOverlappingMapClusters(pins, 52.0)

	locCount := len(visitedDests)
	if locCount == 0 {
		locCount = 14
	}
	regCount := len(regencySet)
	if regCount < 6 {
		regCount = 6
	}

	favCat := "Alam"
	maxCatHits := 0
	for cat, hits := range categoryCount {
		if hits > maxCatHits {
			maxCatHits = hits
			favCat = cat
		}
	}

	if req.VisitedLocationsCount > 0 {
		locCount = req.VisitedLocationsCount
	}
	if req.VisitedRegenciesCount > 0 {
		regCount = req.VisitedRegenciesCount
	}
	if strings.TrimSpace(req.FavoriteCategory) != "" {
		favCat = strings.TrimSpace(req.FavoriteCategory)
	}

	levelNum := 4
	if req.LevelNumber > 0 {
		levelNum = req.LevelNumber
	} else if locCount >= 18 {
		levelNum = 5
	} else if locCount >= 12 {
		levelNum = 4
	} else if locCount >= 7 {
		levelNum = 3
	} else if locCount >= 3 {
		levelNum = 2
	}

	levelBadge := fmt.Sprintf("Penjelajah Lv. %d", levelNum)
	if strings.TrimSpace(req.LevelTitle) != "" {
		levelBadge = strings.TrimSpace(req.LevelTitle)
	}

	now := time.Now()
	expPreviewURL := BuildShareExplorerQRPayload(req.RequestBaseURL, userID, "")
	expQRPayload := BuildShareExplorerQRPayload(req.RequestBaseURL, userID, req.QRPayload)
	expQRImageURL := fmt.Sprintf("/api/v1/gamification/qr.png?user_id=%s", url.QueryEscape(userID))
	if strings.TrimSpace(req.QRPayload) != "" {
		expQRImageURL += "&qr_payload=" + url.QueryEscape(strings.TrimSpace(req.QRPayload))
	}
	card := &ExplorerFootprintShareResponse{
		CardID:                fmt.Sprintf("share-footprint-%s-%d", userID, now.UnixNano()%1000000),
		CardType:              "EXPLORER_FOOTPRINT_PHOTO_CARD",
		ShareMode:             "PHOTO_ONLY_NO_LINK",
		UserID:                userID,
		FullName:              fullName,
		AvatarURL:             avatarURL,
		LevelNumber:           levelNum,
		LevelBadgeText:        levelBadge,
		SectionTitle:          "Jejak Petualanganku",
		VisitedLocationsCount: locCount,
		VisitedRegenciesCount: regCount,
		FavoriteCategory:      favCat,
		PinSpacingPolicy:      "ANTI_OVERLAP_REPULSION_32PX_CLUSTER_52PX",
		MapPins:               pins,
		MapClusters:           clusters,
		FooterBrand:           "WISGO",
		FooterCTA:             "Sudah sejauh mana jejakmu? Unduh WISGO sekarang!",
		QRVerifyCode:          fmt.Sprintf("WISGO-PASS-%s-LV%d", strings.ToUpper(userID), levelNum),
		QRPayload:             expQRPayload,
		QRImageURL:            expQRImageURL,
		SharePreviewURL:       expPreviewURL,
		SVGImageURL:           fmt.Sprintf("/api/v1/gamification/share-card.svg?user_id=%s", userID),
		PNGImageURL:           fmt.Sprintf("/api/v1/gamification/share-card.png?user_id=%s", userID),
		GeneratedAt:           now.Format(time.RFC3339),
	}

	svgBytes := RenderExplorerFootprintCardSVG(card)
	pngBytes := RenderExplorerFootprintCardPNG(card)

	card.SVGDataURI = "data:image/svg+xml;base64," + base64.StdEncoding.EncodeToString(svgBytes)
	card.PNGDataURI = "data:image/png;base64," + base64.StdEncoding.EncodeToString(pngBytes)

	// Catat juga ke user_share_cards (kompatibel dengan tombol "Simpan Cloud" Mobile yang mengirim trip_id, mode, caption)
	savedMode := strings.TrimSpace(req.Mode)
	if savedMode == "" {
		savedMode = "explorer_footprint_card"
	}
	savedCaption := strings.TrimSpace(req.Caption)
	if savedCaption == "" {
		savedCaption = fmt.Sprintf("%s (%s) - %d Lokasi Wisata, %d Kab/Kota", card.FullName, card.LevelBadgeText, card.VisitedLocationsCount, card.VisitedRegenciesCount)
	}
	persistSavedShareCard(SavedShareCardRecord{
		CardID:          card.CardID,
		UserID:          userID,
		TripID:          strings.TrimSpace(req.TripID),
		DestinationID:   strings.TrimSpace(req.DestinationID),
		DestinationName: card.SectionTitle,
		LocationRegion:  "Sumatera Barat",
		CategoryBadge:   card.FavoriteCategory,
		Mode:            savedMode,
		ShowQRCode:      resolveShowQRCode(req.ShowQRCode),
		CustomPhotoURL:  strings.TrimSpace(req.CustomPhotoURL),
		ProposerName:    card.FullName,
		Caption:         savedCaption,
		Tagline:         card.FooterCTA,
		RatingScore:     4.9,
		ExplorerCount:   card.VisitedLocationsCount,
		Facilities:      []ShareCardFacilityChip{},
		SVGImageURL:     card.SVGImageURL,
		PNGImageURL:     card.PNGImageURL,
		CreatedAt:       card.GeneratedAt,
	})

	return card, svgBytes, pngBytes
}

func mapCategoryBadgeLabel(raw string) string {
	lower := strings.ToLower(raw)
	switch {
	case strings.Contains(lower, "alam") || strings.Contains(lower, "geopark"):
		return "Wisata Alam"
	case strings.Contains(lower, "budaya") || strings.Contains(lower, "nagari"):
		return "Wisata Budaya"
	case strings.Contains(lower, "hidden"):
		return "Hidden Gem"
	case strings.Contains(lower, "religi"):
		return "Wisata Religi"
	case strings.Contains(lower, "kuliner"):
		return "Wisata Kuliner"
	default:
		return "Wisata Alam"
	}
}

func mapShortFavoriteCategory(raw string) string {
	lower := strings.ToLower(raw)
	switch {
	case strings.Contains(lower, "alam") || strings.Contains(lower, "geopark"):
		return "Alam"
	case strings.Contains(lower, "budaya") || strings.Contains(lower, "nagari"):
		return "Budaya"
	case strings.Contains(lower, "hidden"):
		return "Hidden Gem"
	case strings.Contains(lower, "religi"):
		return "Religi"
	case strings.Contains(lower, "kuliner"):
		return "Kuliner"
	default:
		return "Alam"
	}
}

// projectSumbarGPSOnCard memetakan koordinat GPS Sumatera Barat ke kanvas siluet peta Kartu Kanan (540x960)
func projectSumbarGPSOnCard(lat, lng float64) (int, int) {
	if lng < 99.6 {
		return 125, 470
	}
	normX := (lng - 99.85) / (101.25 - 99.85)
	normY := (0.25 - lat) / (0.25 - (-1.45))
	if normX < 0.08 {
		normX = 0.08
	}
	if normX > 0.92 {
		normX = 0.92
	}
	if normY < 0.08 {
		normY = 0.08
	}
	if normY > 0.92 {
		normY = 0.92
	}
	cx := int(196 + normX*214)
	cy := int(282 + normY*290)
	return cx, cy
}

// spreadOverlappingPins menjalankan algoritma Force-Directed Repulsion (anti-dempet)
func spreadOverlappingPins(pins []ExplorerMapPin, minDistPx float64) []ExplorerMapPin {
	n := len(pins)
	if n == 0 {
		return pins
	}

	xs := make([]float64, n)
	ys := make([]float64, n)
	for i, p := range pins {
		xs[i] = float64(p.CanvasX)
		ys[i] = float64(p.CanvasY)
	}

	const (
		minX, maxX = 188.0, 418.0
		minY, maxY = 278.0, 578.0
	)

	for iter := 0; iter < 45; iter++ {
		moved := false
		for i := 0; i < n; i++ {
			for j := i + 1; j < n; j++ {
				dx := xs[j] - xs[i]
				dy := ys[j] - ys[i]
				dist := math.Hypot(dx, dy)
				if dist < minDistPx {
					moved = true
					if dist < 0.01 {
						angle := float64(i*7+j*13) * 0.65
						dx = math.Cos(angle)
						dy = math.Sin(angle)
						dist = 1.0
					}
					push := (minDistPx - dist) * 0.55
					ux := dx / dist
					uy := dy / dist
					xs[i] -= ux * push
					ys[i] -= uy * push
					xs[j] += ux * push
					ys[j] += uy * push
				}
			}
		}

		for i := 0; i < n; i++ {
			if pins[i].Longitude < 99.6 {
				continue
			}
			if xs[i] < minX {
				xs[i] = minX
			} else if xs[i] > maxX {
				xs[i] = maxX
			}
			if ys[i] < minY {
				ys[i] = minY
			} else if ys[i] > maxY {
				ys[i] = maxY
			}
		}
		if !moved {
			break
		}
	}

	for i := range pins {
		pins[i].CanvasX = int(math.Round(xs[i]))
		pins[i].CanvasY = int(math.Round(ys[i]))
		pins[i].NormX = math.Round(((xs[i]-160.0)/280.0)*1000) / 1000
		pins[i].NormY = math.Round(((ys[i]-260.0)/340.0)*1000) / 1000
	}
	return pins
}

// buildNonOverlappingMapClusters mengelompokkan pin berdekatan (radius >= 52px) dan menjalankan repulsion
func buildNonOverlappingMapClusters(pins []ExplorerMapPin, mergeRadiusPx float64) []ExplorerMapCluster {
	var clusters []ExplorerMapCluster
	used := make([]bool, len(pins))

	for i, p := range pins {
		if used[i] {
			continue
		}
		used[i] = true
		sumX := float64(p.CanvasX)
		sumY := float64(p.CanvasY)
		count := 1
		names := []string{p.DestinationName}
		label := p.CityRegency

		for j := i + 1; j < len(pins); j++ {
			if used[j] {
				continue
			}
			d := math.Hypot(float64(pins[j].CanvasX-p.CanvasX), float64(pins[j].CanvasY-p.CanvasY))
			if d <= mergeRadiusPx {
				used[j] = true
				sumX += float64(pins[j].CanvasX)
				sumY += float64(pins[j].CanvasY)
				count++
				names = append(names, pins[j].DestinationName)
			}
		}

		rad := 12
		if count > 1 {
			rad = 15
		}
		clusters = append(clusters, ExplorerMapCluster{
			ID:           fmt.Sprintf("cluster-%02d", len(clusters)+1),
			Label:        label,
			Count:        count,
			CanvasX:      int(math.Round(sumX / float64(count))),
			CanvasY:      int(math.Round(sumY / float64(count))),
			RadiusPx:     rad,
			Destinations: names,
		})
	}

	const minClusterGap = 46.0
	for iter := 0; iter < 30; iter++ {
		moved := false
		for i := 0; i < len(clusters); i++ {
			for j := i + 1; j < len(clusters); j++ {
				dx := float64(clusters[j].CanvasX - clusters[i].CanvasX)
				dy := float64(clusters[j].CanvasY - clusters[i].CanvasY)
				dist := math.Hypot(dx, dy)
				if dist < minClusterGap {
					moved = true
					if dist < 0.01 {
						dx, dy, dist = 1.0, 0.5, 1.12
					}
					push := (minClusterGap - dist) * 0.55
					clusters[i].CanvasX -= int(math.Round((dx / dist) * push))
					clusters[i].CanvasY -= int(math.Round((dy / dist) * push))
					clusters[j].CanvasX += int(math.Round((dx / dist) * push))
					clusters[j].CanvasY += int(math.Round((dy / dist) * push))
				}
			}
		}
		if !moved {
			break
		}
	}

	for i := range clusters {
		clusters[i].NormX = math.Round(((float64(clusters[i].CanvasX)-160.0)/280.0)*1000) / 1000
		clusters[i].NormY = math.Round(((float64(clusters[i].CanvasY)-260.0)/340.0)*1000) / 1000
	}
	return clusters
}

func buildFacilityBadgeIconChar(icon string) string {
	switch icon {
	case "parking":
		return "P"
	case "mosque":
		return "M"
	case "wc":
		return "W"
	case "camera":
		return "S"
	case "storefront":
		return "U"
	default:
		return "✓"
	}
}

func buildFacilityChipsSVG(chips []ShareCardFacilityChip, startX, startY int) string {
	var b strings.Builder
	x := startX
	y := startY
	for idx, ch := range chips {
		if idx >= 4 {
			break
		}
		pillW := 52 + len(ch.Label)*9
		if pillW < 108 {
			pillW = 108
		}
		if pillW > 165 {
			pillW = 165
		}
		if x+pillW > 504 {
			x = startX
			y += 42
		}
		escLabel := html.EscapeString(ch.Label)
		iconChar := buildFacilityBadgeIconChar(ch.Icon)
		b.WriteString(fmt.Sprintf(`
    <g>
      <rect x="%d" y="%d" width="%d" height="34" rx="17" fill="#0F2C1B" fill-opacity="0.88" stroke="#537D64" stroke-width="1.2"/>
      <rect x="%d" y="%d" width="22" height="22" rx="6" fill="#E6F4EC"/>
      <text x="%d" y="%d" font-family="Arial, sans-serif" font-size="12" font-weight="900" fill="#134E2E" text-anchor="middle">%s</text>
      <text x="%d" y="%d" font-family="Arial, sans-serif" font-size="14" font-weight="700" fill="#FFFFFF">%s</text>
    </g>`, x, y, pillW, x+7, y+6, x+18, y+21, iconChar, x+36, y+22, escLabel))
		x += pillW + 10
	}
	return b.String()
}

// RenderDestinationShareCardSVG merender Kartu Penuh (full_card) ATAU Stiker Transparan (transparent_sticker)
func RenderDestinationShareCardSVG(c *DestinationShareCardResponse) []byte {
	if c.IsTransparent || c.Mode == "transparent_sticker" {
		return renderDestinationTransparentStickerSVG(c)
	}
	return renderDestinationFullCardSVG(c)
}

// renderDestinationFullCardSVG merender Mode "Kartu Penuh" persis sesuai screenshot Jejak WISGO
func renderDestinationFullCardSVG(c *DestinationShareCardResponse) []byte {
	escName := html.EscapeString(c.LocationName)
	escRegion := html.EscapeString(c.LocationRegion)
	escCategory := html.EscapeString(c.CategoryBadge)
	escRating := html.EscapeString(c.RatingSummaryText)
	escProposer := html.EscapeString(c.ProposerDisplay)
	escFooter := html.EscapeString(c.FooterTagline)
	escPhoto := html.EscapeString(c.HeroPhotoURL)

	facilitiesSVG := buildFacilityChipsSVG(c.Facilities, 36, 676)
	qrSVG := ""
	if c.ShowQRCode {
		qrData := c.QRPayload
		if qrData == "" {
			qrData = BuildShareDestinationQRPayload("", c.DestinationID, "")
		}
		qrSVG = RenderRealQRSVG(422, 862, 84, qrData)
	}

	svg := fmt.Sprintf(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 540 960" width="540" height="960">
  <defs>
    <clipPath id="cardClip">
      <rect x="0" y="0" width="540" height="960" rx="36" ry="36"/>
    </clipPath>
    <linearGradient id="forestFade" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%%" stop-color="#0A1F12" stop-opacity="0.25"/>
      <stop offset="22%%" stop-color="#0A1F12" stop-opacity="0.0"/>
      <stop offset="46%%" stop-color="#0D2818" stop-opacity="0.72"/>
      <stop offset="62%%" stop-color="#0B2214" stop-opacity="0.98"/>
      <stop offset="100%%" stop-color="#081A0F" stop-opacity="1.0"/>
    </linearGradient>
    <linearGradient id="scenicSky" x1="0" y1="0" x2="0" y2="1">
      <stop offset="0%%" stop-color="#2B4C3F"/>
      <stop offset="55%%" stop-color="#3E6B48"/>
      <stop offset="100%%" stop-color="#1E4620"/>
    </linearGradient>
  </defs>

  <g clip-path="url(#cardClip)">
    <!-- Latar Belakang Utama -->
    <rect x="0" y="0" width="540" height="960" fill="#0B2214"/>
    <rect x="0" y="0" width="540" height="580" fill="url(#scenicSky)"/>

    <!-- Foto Lokasi Wisata (Bawaan atau Foto Pribadi User) -->
    <image href="%s" x="0" y="0" width="540" height="580" preserveAspectRatio="xMidYMid slice"/>

    <!-- Gradasi Halus Menyatu ke Panel Info Hijau Tua -->
    <rect x="0" y="0" width="540" height="848" fill="url(#forestFade)"/>

    <!-- Header Kiri: Kotak Putih Logo WISGO (sesuai screenshot) -->
    <rect x="30" y="28" width="114" height="104" rx="20" fill="#FFFFFF" fill-opacity="0.96"/>
    <text x="87" y="80" font-family="Arial, sans-serif" font-size="44" font-weight="900" fill="#1F5E36" text-anchor="middle">W</text>
    <text x="87" y="108" font-family="Arial, sans-serif" font-size="22" font-weight="900" fill="#111827" text-anchor="middle" letter-spacing="0.8">WISGO</text>

    <!-- Header Kanan: Pill Kategori (Wisata Alam) -->
    <rect x="364" y="42" width="144" height="40" rx="20" fill="#111827" fill-opacity="0.45" stroke="#FFFFFF" stroke-opacity="0.45" stroke-width="1.2"/>
    <text x="436" y="67" font-family="Arial, sans-serif" font-size="15" font-weight="700" fill="#FFFFFF" text-anchor="middle">%s</text>

    <!-- Informasi Lokasi Wisata -->
    <text x="36" y="446" font-family="Arial, sans-serif" font-size="15" font-weight="500" fill="#A7C4B5">Nama Lokasi</text>
    <text x="36" y="492" font-family="Arial, sans-serif" font-size="40" font-weight="900" fill="#FFFFFF">%s</text>

    <text x="36" y="528" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#A7C4B5">Lokasi</text>
    <circle cx="45" cy="552" r="6" fill="#FFFFFF"/>
    <text x="60" y="558" font-family="Arial, sans-serif" font-size="18" font-weight="600" fill="#E6F2EB">%s</text>

    <text x="36" y="596" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#A7C4B5">Rating &amp; Aktivitas</text>
    <text x="36" y="624" font-family="Arial, sans-serif" font-size="19" font-weight="700" fill="#FBBF24">★</text>
    <text x="60" y="624" font-family="Arial, sans-serif" font-size="18" font-weight="700" fill="#FFFFFF">%s</text>

    <!-- Fasilitas Tersedia (4 Chip Ikon Otomatis dari DB indikator_medan) -->
    <text x="36" y="662" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#A7C4B5">Fasilitas Tersedia</text>
    %s

    <!-- Pengusul -->
    <text x="36" y="786" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#A7C4B5">Pengusul</text>
    <circle cx="46" cy="810" r="10" fill="#3B5E4C"/>
    <circle cx="46" cy="807" r="4" fill="#D9E8DF"/>
    <text x="64" y="816" font-family="Arial, sans-serif" font-size="17" font-weight="600" fill="#E6F2EB">%s</text>

    <!-- Footer Hijau Tua + QR Code Opsional (Sesuai Toggle QR Kode: Aktif/Mati) -->
    <rect x="0" y="848" width="540" height="112" fill="#133A23"/>
    <line x1="0" y1="848" x2="540" y2="848" stroke="#275B3C" stroke-width="1.5"/>
    <text x="36" y="910" font-family="Arial, sans-serif" font-size="17" font-weight="600" fill="#E6F2EB">%s</text>
    %s
  </g>
</svg>`, escPhoto, escCategory, escName, escRegion, escRating, facilitiesSVG, escProposer, escFooter, qrSVG)

	return []byte(svg)
}

// renderDestinationTransparentStickerSVG merender Mode "Stiker Transparan (PNG/SVG)" dengan latar 100% alpha transparan
func renderDestinationTransparentStickerSVG(c *DestinationShareCardResponse) []byte {
	escName := html.EscapeString(c.LocationName)
	escRegion := html.EscapeString(c.LocationRegion)
	escBadge := html.EscapeString(c.BadgeTitle)
	escLevel := html.EscapeString(c.LevelTitle)
	escDate := html.EscapeString(c.TripDate)
	escFooter := html.EscapeString(c.FooterTagline)
	escPhoto := html.EscapeString(c.HeroPhotoURL)

	facilitiesSVG := buildFacilityChipsSVG(c.Facilities, 24, 524)
	qrSVG := ""
	if c.ShowQRCode {
		qrData := c.QRPayload
		if qrData == "" {
			qrData = BuildShareDestinationQRPayload("", c.DestinationID, "")
		}
		qrSVG = RenderRealQRSVG(428, 632, 76, qrData)
	}

	// CATATAN: Tidak ada background rect opaque — kanvas luar 100% transparan siap ditempel ke IG Story / TikTok / WA Status
	svg := fmt.Sprintf(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 540 740" width="540" height="740">
  <defs>
    <clipPath id="stickerPhotoClip">
      <rect x="24" y="132" width="492" height="368" rx="22" ry="22"/>
    </clipPath>
  </defs>

  <!-- Panel Header Transparan Kaca Gelap (3 Kolom: DESTINASI | JEJAK SUMBAR | GELAR) -->
  <rect x="24" y="24" width="492" height="90" rx="18" fill="#0A1B11" fill-opacity="0.72" stroke="#FFFFFF" stroke-opacity="0.28" stroke-width="1.4"/>

  <text x="42" y="50" font-family="Arial, sans-serif" font-size="12" font-weight="800" fill="#D1D5DB" letter-spacing="0.8">DESTINASI</text>
  <text x="42" y="73" font-family="Arial, sans-serif" font-size="17" font-weight="900" fill="#FFFFFF">%s</text>
  <text x="42" y="95" font-family="Arial, sans-serif" font-size="12" font-weight="600" fill="#CBD5E1">%s</text>

  <line x1="215" y1="42" x2="215" y2="96" stroke="#FFFFFF" stroke-opacity="0.24" stroke-width="1"/>
  <text x="292" y="50" font-family="Arial, sans-serif" font-size="12" font-weight="800" fill="#D1D5DB" text-anchor="middle" letter-spacing="0.8">JEJAK SUMBAR</text>
  <text x="292" y="73" font-family="Arial, sans-serif" font-size="17" font-weight="900" fill="#4ADE80" text-anchor="middle">Stempel #%d</text>
  <text x="292" y="95" font-family="Arial, sans-serif" font-size="12" font-weight="600" fill="#CBD5E1" text-anchor="middle">%d / %d Destinasi</text>

  <line x1="368" y1="42" x2="368" y2="96" stroke="#FFFFFF" stroke-opacity="0.24" stroke-width="1"/>
  <text x="498" y="50" font-family="Arial, sans-serif" font-size="12" font-weight="800" fill="#D1D5DB" text-anchor="end" letter-spacing="0.8">GELAR</text>
  <text x="498" y="73" font-family="Arial, sans-serif" font-size="16" font-weight="900" fill="#FDE68A" text-anchor="end">%s</text>
  <text x="498" y="95" font-family="Arial, sans-serif" font-size="12" font-weight="600" fill="#CBD5E1" text-anchor="end">%s</text>

  <!-- Bingkai Foto Destinasi Berpinggir Putih Transparan -->
  <rect x="24" y="132" width="492" height="368" rx="22" fill="#183A26" stroke="#FFFFFF" stroke-opacity="0.55" stroke-width="2"/>
  <image href="%s" x="24" y="132" width="492" height="368" clip-path="url(#stickerPhotoClip)" preserveAspectRatio="xMidYMid slice"/>
  <rect x="40" y="450" width="210" height="34" rx="10" fill="#000000" fill-opacity="0.65" stroke="#FFFFFF" stroke-opacity="0.28"/>
  <text x="56" y="472" font-family="Arial, sans-serif" font-size="13" font-weight="800" fill="#FFFFFF">✓ %s</text>

  <!-- Strip 4 Chip Fasilitas Tersedia (Mengambang di Atas Latar Transparan) -->
  %s

  <!-- Footer Stiker Transparan WISGO + QR Opsional -->
  <rect x="24" y="622" width="492" height="96" rx="18" fill="#0A1B11" fill-opacity="0.74" stroke="#FFFFFF" stroke-opacity="0.28" stroke-width="1.4"/>
  <rect x="42" y="642" width="64" height="56" rx="12" fill="#FFFFFF" fill-opacity="0.96"/>
  <text x="74" y="676" font-family="Arial, sans-serif" font-size="24" font-weight="900" fill="#1F5E36" text-anchor="middle">W</text>
  <text x="122" y="666" font-family="Arial, sans-serif" font-size="22" font-weight="900" fill="#FFFFFF" letter-spacing="1.2">WISGO</text>
  <text x="122" y="690" font-family="Arial, sans-serif" font-size="14" font-weight="600" fill="#86EFAC">%s</text>
  %s
</svg>`, escName, escRegion, c.StampNumber, c.VisitedCount, c.TotalDestinations, escLevel, escDate, escPhoto, escBadge, facilitiesSVG, escFooter, qrSVG)

	return []byte(svg)
}

// RenderExplorerFootprintCardSVG merender Kartu Kanan (Jejak Petualanganku) persis sesuai gambar referensi
func RenderExplorerFootprintCardSVG(c *ExplorerFootprintShareResponse) []byte {
	escName := html.EscapeString(c.FullName)
	escLevel := html.EscapeString(c.LevelBadgeText)
	escTitle := html.EscapeString(c.SectionTitle)
	escFavCat := html.EscapeString(c.FavoriteCategory)
	escAvatar := html.EscapeString(c.AvatarURL)

	var pinsSVG strings.Builder
	for _, p := range c.MapPins {
		pinsSVG.WriteString(fmt.Sprintf(`
    <g transform="translate(%d,%d)">
      <ellipse cx="0" cy="10" rx="5.5" ry="2.2" fill="#06150C" fill-opacity="0.45"/>
      <path d="M0 -11 C-6.2 -11 -10 -6.2 -10 -0.8 C-10 5.5 0 11 0 11 C0 11 10 5.5 10 -0.8 C10 -6.2 6.2 -11 0 -11 Z" fill="#EF4444" stroke="#FFFFFF" stroke-width="1.4"/>
      <circle cx="0" cy="-1.5" r="3.2" fill="#FFFFFF"/>
    </g>`, p.CanvasX, p.CanvasY))
	}

	expQRData := c.QRPayload
	if expQRData == "" {
		expQRData = BuildShareExplorerQRPayload("", c.UserID, "")
	}
	qrSVG := RenderRealQRSVG(422, 862, 84, expQRData)

	svg := fmt.Sprintf(`<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 540 960" width="540" height="960">
  <defs>
    <clipPath id="footprintCardClip">
      <rect x="0" y="0" width="540" height="960" rx="36" ry="36"/>
    </clipPath>
    <clipPath id="avatarCircleClip">
      <circle cx="94" cy="96" r="46"/>
    </clipPath>
    <linearGradient id="bgForest" x1="0" y1="0" x2="1" y2="1">
      <stop offset="0%%" stop-color="#0E341F"/>
      <stop offset="55%%" stop-color="#0B2918"/>
      <stop offset="100%%" stop-color="#081E11"/>
    </linearGradient>
  </defs>

  <g clip-path="url(#footprintCardClip)">
    <!-- Latar Belakang Hijau Hutan Kontur Topografi -->
    <rect x="0" y="0" width="540" height="960" fill="url(#bgForest)"/>
    <circle cx="480" cy="180" r="210" fill="none" stroke="#18472C" stroke-width="1.2" stroke-opacity="0.55"/>
    <circle cx="480" cy="180" r="260" fill="none" stroke="#18472C" stroke-width="1.2" stroke-opacity="0.45"/>
    <circle cx="70" cy="540" r="220" fill="none" stroke="#18472C" stroke-width="1.2" stroke-opacity="0.5"/>

    <!-- Header Profil Wisatawan & Badge Level -->
    <circle cx="94" cy="96" r="48" fill="#1F5135" stroke="#FFFFFF" stroke-width="3"/>
    <image href="%s" x="48" y="50" width="92" height="92" clip-path="url(#avatarCircleClip)" preserveAspectRatio="xMidYMid slice"/>
    <text x="164" y="88" font-family="Arial, sans-serif" font-size="27" font-weight="800" fill="#FFFFFF">%s</text>

    <!-- Pill Badge Level Emas -->
    <rect x="164" y="102" width="194" height="38" rx="19" fill="#3D3818" fill-opacity="0.85" stroke="#D4AF37" stroke-width="1.5"/>
    <circle cx="188" cy="121" r="8" fill="#FBBF24"/>
    <text x="270" y="127" font-family="Arial, sans-serif" font-size="16" font-weight="700" fill="#FEF3C7" text-anchor="middle">%s</text>

    <!-- Subjudul Peta -->
    <text x="270" y="218" font-family="Arial, sans-serif" font-size="20" font-weight="600" fill="#D9E8DF" text-anchor="middle">%s</text>

    <!-- Siluet Peta Sumatera Barat & Kepulauan Mentawai -->
    <path d="M180 260 L225 278 L242 268 L285 272 L308 312 L342 332 L348 378 L372 405 L385 438 L428 452 L416 492 L352 518 L338 568 L314 585 L278 518 L248 456 L220 402 L175 372 L205 335 L188 295 Z"
          fill="#357A5B" stroke="#57A782" stroke-width="2"/>
    <!-- Kepulauan Mentawai -->
    <path d="M108 428 L135 445 L146 492 L122 505 L96 468 Z" fill="#357A5B" stroke="#57A782" stroke-width="1.5"/>
    <path d="M148 532 L166 552 L172 580 L154 585 L142 558 Z" fill="#357A5B" stroke="#57A782" stroke-width="1.5"/>

    <!-- Pin Merah Lokasi Wisata yang Telah Dikunjungi -->
    %s

    <!-- 3 Kotak Statistik Berbingkai -->
    <rect x="34" y="646" width="146" height="156" rx="16" fill="#133A23" stroke="#749E86" stroke-width="1.6"/>
    <text x="107" y="724" font-family="Arial, sans-serif" font-size="44" font-weight="900" fill="#FFFFFF" text-anchor="middle">%d</text>
    <text x="107" y="768" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#C4DDD0" text-anchor="middle">Lokasi Wisata</text>

    <rect x="197" y="646" width="146" height="156" rx="16" fill="#133A23" stroke="#749E86" stroke-width="1.6"/>
    <text x="270" y="724" font-family="Arial, sans-serif" font-size="44" font-weight="900" fill="#FFFFFF" text-anchor="middle">%d</text>
    <text x="270" y="768" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#C4DDD0" text-anchor="middle">Kabupaten/Kota</text>

    <rect x="360" y="646" width="146" height="156" rx="16" fill="#133A23" stroke="#749E86" stroke-width="1.6"/>
    <rect x="411" y="668" width="44" height="40" rx="10" fill="#2A6F58"/>
    <path d="M425 674 L441 674 L445 702 L421 702 Z" fill="#7DD3FC"/>
    <text x="433" y="742" font-family="Arial, sans-serif" font-size="25" font-weight="800" fill="#FFFFFF" text-anchor="middle">%s</text>
    <text x="433" y="768" font-family="Arial, sans-serif" font-size="14" font-weight="500" fill="#C4DDD0" text-anchor="middle">Kategori Favorit</text>

    <!-- Footer Hijau Tua + QR Code (Tanpa Link URL) -->
    <rect x="0" y="848" width="540" height="112" fill="#0B2415"/>
    <line x1="0" y1="848" x2="540" y2="848" stroke="#225436" stroke-width="1.5"/>
    <text x="34" y="914" font-family="Arial, sans-serif" font-size="28" font-weight="900" fill="#FFFFFF">WISGO</text>
    <text x="155" y="898" font-family="Arial, sans-serif" font-size="14.5" font-weight="600" fill="#D9E8DF">Sudah sejauh mana jejakmu?</text>
    <text x="172" y="920" font-family="Arial, sans-serif" font-size="14.5" font-weight="700" fill="#FFFFFF">Unduh WISGO sekarang!</text>
    %s
  </g>
</svg>`, escAvatar, escName, escLevel, escTitle, pinsSVG.String(), c.VisitedLocationsCount, c.VisitedRegenciesCount, escFavCat, qrSVG)

	return []byte(svg)
}

// RenderDestinationShareCardPNG merender file gambar PNG valid (Full Card ATAU True Alpha-Transparent Sticker)
func RenderDestinationShareCardPNG(c *DestinationShareCardResponse) []byte {
	if c.IsTransparent || c.Mode == "transparent_sticker" {
		return renderTransparentStickerRasterPNG(c)
	}
	qrData := c.QRPayload
	if qrData == "" {
		qrData = BuildShareDestinationQRPayload("", c.DestinationID, "")
	}
	return renderShareCardRasterPNG(false, qrData, nil, c.ShowQRCode, len(c.Facilities))
}

// RenderExplorerFootprintCardPNG merender file gambar PNG valid untuk Kartu Kanan (dengan pin peta Sumbar)
func RenderExplorerFootprintCardPNG(c *ExplorerFootprintShareResponse) []byte {
	qrData := c.QRPayload
	if qrData == "" {
		qrData = BuildShareExplorerQRPayload("", c.UserID, "")
	}
	return renderShareCardRasterPNG(true, qrData, c.MapPins, true, 0)
}

// renderTransparentStickerRasterPNG merender Stiker PNG 540x740 dengan background 100% ALPHA TRANSPARAN (RGBA A=0)
func renderTransparentStickerRasterPNG(c *DestinationShareCardResponse) []byte {
	const w, h = 540, 740
	// image.NewRGBA diinisialisasi penuh dengan color.RGBA{0,0,0,0} (100% transparan!)
	img := image.NewRGBA(image.Rect(0, 0, w, h))

	glassDark := color.RGBA{10, 27, 17, 205}
	glassBorder := color.RGBA{255, 255, 255, 90}
	chipBg := color.RGBA{18, 52, 33, 225}
	accentGreen := color.RGBA{31, 122, 76, 255}
	gold := color.RGBA{251, 191, 36, 255}
	white := color.RGBA{255, 255, 255, 255}

	// 1. Top Glass Header Bar (dengan margin transparan 24px di sekeliling!)
	fillRect(img, 24, 24, 516, 114, glassDark)
	drawRectBorder(img, 24, 24, 516, 114, glassBorder)
	// Accent indikator 3 kolom header
	fillRect(img, 42, 46, 150, 56, white)
	fillRect(img, 240, 46, 340, 56, accentGreen)
	fillRect(img, 420, 46, 498, 56, gold)

	// 2. Framed Photo Window (dengan margin transparan kiri/kanan 24px)
	for y := 132; y < 500; y++ {
		g := uint8(58 + ((y-132)*48)/368)
		b := uint8(42 + ((y-132)*30)/368)
		rowCol := color.RGBA{24, g, b, 255}
		for x := 24; x < 516; x++ {
			img.SetRGBA(x, y, rowCol)
		}
	}
	drawRectBorder(img, 24, 132, 516, 500, white)
	// Verified pill di dalam frame foto
	fillRect(img, 40, 450, 240, 484, glassDark)

	// 3. 4 Chip Fasilitas Tersedia (mengambang di atas ruang transparan)
	chipCount := len(c.Facilities)
	if chipCount == 0 {
		chipCount = 4
	}
	if chipCount > 4 {
		chipCount = 4
	}
	for i := 0; i < chipCount; i++ {
		cx1 := 24 + i*124
		cx2 := cx1 + 114
		if cx2 > 516 {
			cx2 = 516
		}
		fillRect(img, cx1, 524, cx2, 562, chipBg)
		drawRectBorder(img, cx1, 524, cx2, 562, glassBorder)
		fillRect(img, cx1+8, 532, cx1+28, 554, white)
	}

	// 4. Bottom Glass WISGO Brand Strip + QR Opsional
	fillRect(img, 24, 622, 516, 718, glassDark)
	drawRectBorder(img, 24, 622, 516, 718, glassBorder)
	fillRect(img, 42, 642, 106, 698, white)
	fillRect(img, 54, 654, 94, 686, accentGreen)

	if c.ShowQRCode {
		qrData := c.QRPayload
		if qrData == "" {
			qrData = BuildShareDestinationQRPayload("", c.DestinationID, "")
		}
		DrawRealQROnRGBA(img, 428, 632, 76, qrData)
	}

	var buf bytes.Buffer
	_ = png.Encode(&buf, img)
	return buf.Bytes()
}

func renderShareCardRasterPNG(isFootprint bool, qrSeed string, pins []ExplorerMapPin, showQR bool, facilityCount int) []byte {
	const w, h = 540, 960
	img := image.NewRGBA(image.Rect(0, 0, w, h))

	bgDark := color.RGBA{11, 34, 20, 255}
	footerGreen := color.RGBA{19, 58, 35, 255}
	accentGreen := color.RGBA{31, 122, 76, 255}
	chipFill := color.RGBA{18, 52, 33, 255}
	mapTeal := color.RGBA{53, 122, 91, 255}
	gold := color.RGBA{251, 191, 36, 255}
	pinRed := color.RGBA{239, 68, 68, 255}
	white := color.RGBA{255, 255, 255, 255}

	draw.Draw(img, img.Bounds(), &image.Uniform{bgDark}, image.Point{}, draw.Src)

	if !isFootprint {
		// Gradasi area foto destinasi di bagian atas
		for y := 0; y < 540; y++ {
			g := uint8(48 + (y*40)/540)
			b := uint8(34 + (y*25)/540)
			rowCol := color.RGBA{20, g, b, 255}
			for x := 0; x < w; x++ {
				img.SetRGBA(x, y, rowCol)
			}
		}
		// Kotak Putih Logo WISGO (sesuai screenshot)
		fillRect(img, 30, 28, 144, 132, white)
		fillRect(img, 54, 46, 120, 96, accentGreen)
		// Bintang Rating Emas
		fillRect(img, 36, 608, 54, 626, gold)
		// 4 Chip Fasilitas Tersedia
		if facilityCount > 4 {
			facilityCount = 4
		}
		for i := 0; i < facilityCount; i++ {
			row := i / 3
			col := i % 3
			fx1 := 36 + col*156
			fy1 := 676 + row*42
			fillRect(img, fx1, fy1, fx1+144, fy1+34, chipFill)
			fillRect(img, fx1+7, fy1+6, fx1+29, fy1+28, white)
		}
	} else {
		fillRect(img, 48, 50, 140, 142, accentGreen)
		fillRect(img, 164, 102, 358, 140, gold)
		fillRect(img, 195, 270, 385, 560, mapTeal)
		for _, p := range pins {
			fillRect(img, p.CanvasX-6, p.CanvasY-6, p.CanvasX+6, p.CanvasY+6, pinRed)
		}
		fillRect(img, 34, 646, 180, 802, footerGreen)
		fillRect(img, 197, 646, 343, 802, footerGreen)
		fillRect(img, 360, 646, 506, 802, footerGreen)
	}

	// Footer Bar & Kotak QR Code ISO/IEC 18004 Asli (kondisional sesuai showQR)
	fillRect(img, 0, 848, w, h, footerGreen)
	if showQR {
		DrawRealQROnRGBA(img, 422, 862, 84, qrSeed)
	}

	var buf bytes.Buffer
	_ = png.Encode(&buf, img)
	return buf.Bytes()
}

func drawRectBorder(img *image.RGBA, x1, y1, x2, y2 int, col color.RGBA) {
	fillRect(img, x1, y1, x2, y1+2, col)
	fillRect(img, x1, y2-2, x2, y2, col)
	fillRect(img, x1, y1, x1+2, y2, col)
	fillRect(img, x2-2, y1, x2, y2, col)
}

func fillRect(img *image.RGBA, x1, y1, x2, y2 int, col color.RGBA) {
	draw.Draw(img, image.Rect(x1, y1, x2, y2), &image.Uniform{col}, image.Point{}, draw.Src)
}
