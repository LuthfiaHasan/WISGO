package destination

import (
	"encoding/json"
	"errors"
	"fmt"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// Service antarmuka logika bisnis destinasi, detail agregat, offline bundle, dan CMS
type Service interface {
	FindAllWithSpatial(params SpatialFilterParams) []models.Destination
	FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error)
	GetCategories() *CategoriesResponse
	GetTariffs(idOrSlug string) (*TariffsResponse, error)
	GetOfflineBundle(idOrSlug string) (*OfflineBundleResponse, error)
	GetOfflineBundleWithRadius(idOrSlug string, radiusKm float64) (*OfflineBundleResponse, error)
	GetOfflineMapRegions() []OfflineMapRegionPreset
	EstimateOfflineMapArea(destID string, lat, lng, radiusKm float64) (*OfflineMapPackMetadata, string)
	UpsertUserOfflineMap(req SaveUserOfflineMapRequest) (*UserOfflineMapArea, error)
	ListUserOfflineMaps(userID string) *UserOfflineMapsSummaryResponse
	DeleteUserOfflineMap(idOrAreaID, userID string) error
	ListDestinationTrails() []DestinationTrail
	GetDestinationTrail(idOrSlugOrName string) (*DestinationTrail, bool)
	UpsertDestinationTrail(destID string, req UpsertDestinationTrailRequest) (*DestinationTrail, error)
	CreateCMS(input models.Destination) (models.Destination, error)
	CreateHiddenGem(input CreateHiddenGemInput) (models.Destination, error)
	GetPendingSubmissions() []models.Destination
	VerifySubmission(id string, status string) (*models.Destination, error)
	UpdateCMS(id string, payload models.Destination) (*models.Destination, error)
	DeleteCMS(id string) (string, error)
	SyncTariffsCMS(id string, tariffs []models.OfficialTariff) (*models.Destination, error)

	// Meja Kurasi Usulan Destinasi Wisatawan (Tabel new_tour)
	ListNewTours(statusFilter string) []models.NewTour
	CreateNewTour(input models.NewTour) (models.NewTour, error)
	ApproveNewTour(id string) (*models.Destination, *models.NewTour, error)
	RejectNewTour(id string, reason string) (*models.NewTour, error)
	MergeNewTours(req MergeNewToursInput) (*models.Destination, []models.NewTour, error)

	// Kartu Berbagi Foto Visual Tanpa Link (Stiker Transparan PNG, Kartu Penuh, Jejak Petualanganku, Upload Foto, Preset, & Riwayat Cloud)
	GenerateDestinationShareCard(idOrSlug string, req DestinationShareCardRequest) (*DestinationShareCardResponse, []byte, []byte, error)
	GenerateExplorerFootprintShareCard(req ExplorerFootprintShareRequest) (*ExplorerFootprintShareResponse, []byte, []byte)
	GetShareCardPhotoPresets(destinationID string) []ShareCardPhotoPreset
	SaveUploadedSharePhoto(rawBytes []byte, originalName, contentType, uploadFormat string) (*UploadedSharePhotoResponse, error)
	ListSavedShareCards(userID, destinationID, mode string) []SavedShareCardRecord
	DeleteSavedShareCard(cardID, userID string) error

	// Sistem Pelaporan & Penutupan Lokasi Wisata yang Sudah Hilang / Tertutup Bencana (Galodo, Banjir, Longsor, Tutup Permanen)
	SubmitClosureReport(destIDParam string, req CreateClosureReportRequest) (*models.DestinationClosureReport, error)
	ListClosureReports(statusFilter, reasonFilter string) []models.DestinationClosureReport
	ApproveClosureReport(reportID string, req ReviewClosureReportRequest) (*models.DestinationClosureReport, *models.Destination, error)
	RejectClosureReport(reportID string, req ReviewClosureReportRequest) (*models.DestinationClosureReport, error)
	ReopenClosedDestination(reportOrDestID string, req ReviewClosureReportRequest) (*models.Destination, *models.DestinationClosureReport, error)

	// Ulasan Terverifikasi GPS & Proteksi Gembok "Ulasan Terkunci" (Tab 3 Detail Destinasi)
	GetDestinationReviews(idOrSlug, userID string) (*models.Destination, []models.DestinationReview, models.DestinationReviewAccessStatus, error)
	SubmitDestinationReview(idOrSlug string, req CreateDestinationReviewRequest) (*models.DestinationReview, models.DestinationReviewAccessStatus, error)
	UnlockDestinationReviewAccess(destID string, req UnlockReviewAccessRequest) models.DestinationReviewAccessStatus
}

type service struct {
	repo Repository
}

// NewService membuat instance service baru
func NewService(repo Repository) Service {
	return &service{repo: repo}
}

func (s *service) FindAllWithSpatial(params SpatialFilterParams) []models.Destination {
	return s.repo.FindAllWithSpatial(params)
}

func (s *service) FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error) {
	return s.repo.FindByID(idOrSlugOrQR, hasUserGPS, userLat, userLng)
}

func (s *service) GetCategories() *CategoriesResponse {
	categories := s.repo.GetCategories()
	return &CategoriesResponse{
		Status:     "success",
		Total:      len(categories),
		Categories: categories,
	}
}

func (s *service) GetTariffs(idOrSlug string) (*TariffsResponse, error) {
	dest, err := s.repo.FindByID(idOrSlug, false, 0, 0)
	if err != nil {
		return nil, err
	}

	return &TariffsResponse{
		DestinationID:   dest.ID,
		DestinationName: dest.Name,
		CityRegency:     dest.CityRegency,
		Tariffs:         dest.Tariffs,
	}, nil
}

func (s *service) GetOfflineBundle(idOrSlug string) (*OfflineBundleResponse, error) {
	return s.GetOfflineBundleWithRadius(idOrSlug, 15.0)
}

func (s *service) GetOfflineBundleWithRadius(idOrSlug string, radiusKm float64) (*OfflineBundleResponse, error) {
	dest, err := s.repo.FindByID(idOrSlug, false, 0, 0)
	if err != nil {
		return nil, err
	}

	microMap := &models.ScenicMicroMap{
		ID:                  fmt.Sprintf("micromap-%s", dest.ID),
		DestinationID:       dest.ID,
		DestinationName:     dest.Name,
		AreaSizeHectare:     15.0,
		WalkwayGeoJSON:      fmt.Sprintf(`{"type":"FeatureCollection","features":[{"type":"Feature","properties":{"name":"Jalur Pejalan Kaki %s"},"geometry":{"type":"LineString","coordinates":[[%f,%f],[%f,%f]]}}]}`, dest.Name, dest.Longitude, dest.Latitude, dest.Longitude+0.0008, dest.Latitude+0.0008),
		ChildFriendlyPath:   true,
		ElderlyFriendlyPath: true,
		InternalPOIs:        []models.MicroMapPOI{},
		AudioTriggers: []models.AudioTriggerPoint{
			{
				ID:              fmt.Sprintf("audio-%s-01", dest.ID),
				DestinationID:   dest.ID,
				Title:           fmt.Sprintf("Pintu Masuk %s", dest.Name),
				Latitude:        dest.Latitude,
				Longitude:       dest.Longitude,
				TriggerRadiusM:  15.0,
				AudioURLID:      fmt.Sprintf("https://cdn.wisgo.sumbarprov.go.id/audio/%s-intro.mp3", dest.Slug),
				TranscriptShort: fmt.Sprintf("Selamat datang di %s nan rancak.", dest.Name),
			},
		},
	}

	contacts := models.GetDefaultEmergencyContacts()
	callProtocol := models.GetDefaultEmergencyCallProtocol()
	mapPack := ComputeOfflineMapPack(dest.Latitude, dest.Longitude, radiusKm)
	trail, _ := s.GetDestinationTrail(dest.ID)
	if trail == nil {
		trail, _ = s.GetDestinationTrail(dest.Name)
	}

	resp := &OfflineBundleResponse{
		BundleVersion:         OfflineMapBundleVersion,
		GeneratedAt:           time.Now().Format(time.RFC3339),
		LocalStorageSDK:       "Flutter OfflineTileStore + Hive / Sqflite Ready",
		OfflineBanner:         "⚡ Mode offline aktif · Peta, Jalur Trekking, Tempat & Nomor Darurat siap dibuka tanpa sinyal.",
		Destination:           dest,
		Scenes360:             dest.Scenes360,
		MicroMap:              microMap,
		AudioTriggers:         microMap.AudioTriggers,
		EmergencyContacts:     contacts,
		EmergencyCallProtocol: &callProtocol,
		MapPack:               mapPack,
		TrekkingTrail:         trail,
	}

	if rawBytes, err := json.Marshal(resp); err == nil {
		s.repo.SaveOfflineBundle(dest.ID, resp.BundleVersion, rawBytes)
		persistOfflineBundleMapMetadata(dest.ID, mapPack, rawBytes)
	}

	return resp, nil
}

func (s *service) CreateCMS(input models.Destination) (models.Destination, error) {
	if strings.TrimSpace(input.Name) == "" {
		return models.Destination{}, errors.New("Body JSON tidak valid; field 'name' wajib diisi.")
	}
	if input.VerificationStatus == "" {
		input.VerificationStatus = "verified"
	}
	return s.repo.CreateCMS(input), nil
}

func (s *service) UpdateCMS(id string, payload models.Destination) (*models.Destination, error) {
	return s.repo.UpdateCMS(id, payload)
}

func (s *service) DeleteCMS(id string) (string, error) {
	return s.repo.DeleteCMS(id)
}

func (s *service) SyncTariffsCMS(id string, tariffs []models.OfficialTariff) (*models.Destination, error) {
	if len(tariffs) == 0 {
		return nil, errors.New("Wajib menyertakan minimal 1 item tarif resmi Perda pada array 'tariffs' atau 'official_tariffs'.")
	}
	return s.repo.SyncTariffsCMS(id, tariffs)
}

func (s *service) CreateHiddenGem(input CreateHiddenGemInput) (models.Destination, error) {
	if strings.TrimSpace(input.Name) == "" {
		return models.Destination{}, errors.New("Field 'name' wajib diisi untuk menginput wisata hidden gem.")
	}

	crowd := "Sepi"
	if strings.TrimSpace(input.CrowdLevel) != "" {
		crowd = input.CrowdLevel
	}

	dest := models.Destination{
		Name:               strings.TrimSpace(input.Name),
		Category:           "Hidden Gem",
		CityRegency:        strings.TrimSpace(input.CityRegency),
		Description:        strings.TrimSpace(input.Description),
		Latitude:           input.Latitude,
		Longitude:          input.Longitude,
		ElevationM:         input.ElevationM,
		CoverImage:         strings.TrimSpace(input.CoverImage),
		CrowdLevel:         crowd,
		IsHiddenGem:        true,
		VerificationStatus: "pending", // Wajib kurasi verifikasi admin sebelum tayang publik
		EstimatedCost:      0,
	}

	if dest.CityRegency == "" {
		dest.CityRegency = "Sumatera Barat"
	}

	if dest.CoverImage == "" {
		dest.CoverImage = "https://images.unsplash.com/photo-1518457607834-6e8d80c183c5?auto=format&fit=crop&w=1200&q=80"
	}

	// Buat Tips Menjaga Tempat & Kelestarian (Wajib Hidden Gem)
	var tips []models.LocalTip
	if strings.TrimSpace(input.TipsMenjaga) != "" {
		tips = append(tips, models.LocalTip{
			ID:          fmt.Sprintf("tip-%d", time.Now().UnixNano()),
			Title:       "Tips Menjaga Kelestarian Alam",
			Category:    "kelestarian_alam",
			Content:     strings.TrimSpace(input.TipsMenjaga),
			IsImportant: true,
		})
	} else {
		tips = append(tips, models.LocalTip{
			ID:          fmt.Sprintf("tip-%d", time.Now().UnixNano()),
			Title:       "Edukasi Kelestarian Hidden Gem",
			Category:    "kelestarian_alam",
			Content:     "Bawa pulang sampah Anda, jaga keasrian alam, dan hormati kearifan lokal Minangkabau.",
			IsImportant: true,
		})
	}

	if strings.TrimSpace(input.TipsAdat) != "" {
		tips = append(tips, models.LocalTip{
			ID:          fmt.Sprintf("tip-%d-adat", time.Now().UnixNano()),
			Title:       "Etika Adat Minangkabau",
			Category:    "etika_adat",
			Content:     strings.TrimSpace(input.TipsAdat),
			IsImportant: true,
		})
	}
	dest.Tips = tips

	// 5 Indikator Medan Lapangan
	medan := &models.MedanIndicator{
		VehicleAccess:  "Hanya Motor / Jalan Kaki",
		TrekkingLevel:  "Sedang",
		CellularSignal: "Blank Spot",
		Facilities:     "Belum Ada",
		GuideNeed:      "Disarankan",
	}
	if strings.TrimSpace(input.VehicleAccess) != "" {
		medan.VehicleAccess = input.VehicleAccess
	}
	if strings.TrimSpace(input.TrekkingLevel) != "" {
		medan.TrekkingLevel = input.TrekkingLevel
	}
	if strings.TrimSpace(input.CellularSignal) != "" {
		medan.CellularSignal = input.CellularSignal
	}
	if strings.TrimSpace(input.Facilities) != "" {
		medan.Facilities = input.Facilities
	}
	if strings.TrimSpace(input.GuideNeed) != "" {
		medan.GuideNeed = input.GuideNeed
	}
	dest.MedanIndicator = medan

	created := s.repo.CreateCMS(dest)
	// Sinkronkan juga ke tabel new_tour agar langsung tampil di Meja Kurasi UgcSubmissionsSubTab.tsx
	_ = s.repo.UpsertNewTour(models.NewTour{
		ID:             fmt.Sprintf("nt-%s", created.ID),
		UserID:         input.UserID,
		Name:           created.Name,
		CategoryID:     "cat-hidden-gem",
		Category:       "Hidden Gem",
		CityRegency:    created.CityRegency,
		Description:    created.Description,
		Latitude:       created.Latitude,
		Longitude:      created.Longitude,
		TipsMenjaga:    input.TipsMenjaga,
		Facilities:     []string{"Jalur Trekking", "Spot Foto Alami"},
		EstimatedPrice: "Rp 10.000 / orang",
		PhotoURL:       created.CoverImage,
		IsSensitive:    true,
		Status:         "pending",
		SubmitterName:  input.Contributor,
		SubmitterPhone: "6281234567890",
		CreatedAt:      time.Now().Format(time.RFC3339),
	})
	return created, nil
}

func (s *service) GetPendingSubmissions() []models.Destination {
	return s.repo.FindPending()
}

func (s *service) VerifySubmission(id string, status string) (*models.Destination, error) {
	st := strings.ToLower(strings.TrimSpace(status))
	if st == "approved" {
		st = "verified"
	}
	if st != "verified" && st != "rejected" && st != "pending" {
		return nil, errors.New("Status verifikasi harus 'verified', 'approved', atau 'rejected'.")
	}
	return s.repo.VerifyDestination(id, st)
}

func (s *service) ListNewTours(statusFilter string) []models.NewTour {
	return s.repo.ListNewTours(statusFilter)
}

func (s *service) CreateNewTour(input models.NewTour) (models.NewTour, error) {
	if strings.TrimSpace(input.Name) == "" {
		return models.NewTour{}, errors.New("Field 'name' (nama destinasi usulan) wajib diisi.")
	}
	if strings.TrimSpace(input.TipsMenjaga) == "" {
		input.TipsMenjaga = "Bawa pulang sampah pribadi, jaga keasrian alam, dan patuhi adat nagari setempat."
	}
	return s.repo.UpsertNewTour(input), nil
}

func (s *service) ApproveNewTour(id string) (*models.Destination, *models.NewTour, error) {
	return s.repo.ApproveNewTourToDestination(id)
}

func (s *service) RejectNewTour(id string, reason string) (*models.NewTour, error) {
	return s.repo.RejectNewTour(id, reason)
}

func (s *service) MergeNewTours(req MergeNewToursInput) (*models.Destination, []models.NewTour, error) {
	return s.repo.MergeNewToursToDestination(req)
}

