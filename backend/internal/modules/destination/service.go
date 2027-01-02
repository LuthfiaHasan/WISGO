package destination

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"math"
	"strings"
	"sync"
	"time"
	"unicode"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/push"
)

const (
	defaultNotifyRadiusKm  = 100.0
	minNotifyRadiusKm      = 10.0
	maxNotifyRadiusKm      = 500.0
	asyncNotifyPushTimeout = 15 * time.Second
)

// ErrDuplicateHiddenGem menandakan usulan destinasi duplikat nama atau berada dalam radius <= 200m dari destinasi aktif/pending
var ErrDuplicateHiddenGem = errors.New("destinasi sudah terdaftar atau terlalu berdekatan")

// ErrInvalidCMSPayload menandakan payload CMS create/update gagal validasi domain
var ErrInvalidCMSPayload = errors.New("data destinasi tidak valid")

// DestinationNotifier antarmuka pengiriman notifikasi push saat destinasi baru diverifikasi/dipublikasikan
type DestinationNotifier interface {
	NotifyNewDestination(ctx context.Context, ev push.NewDestinationEvent) push.BroadcastResult
	NotifySubmissionStatus(ctx context.Context, ev push.SubmissionStatusEvent) error
}

// Scene360Creator antarmuka penyimpanan kanvas panorama 360° (diimplementasikan oleh scenes360.Repository)
type Scene360Creator interface {
	AddScene360CMS(scene models.Scene360) models.Scene360
}

// PointCreatorAwarder antarmuka pemberian bonus XP satu kali (idempoten) kepada pembuat titik destinasi
type PointCreatorAwarder interface {
	AwardPointCreatorXP(userID, destinationID, destinationName string) (bool, error)
}

// Service antarmuka logika bisnis destinasi, detail agregat, offline bundle, dan CMS
type Service interface {
	FindAllWithSpatial(params SpatialFilterParams) []models.Destination
	FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error)
	GetCategories() *CategoriesResponse
	ListAdminCategories() *CategoriesResponse
	CreateCategoryAdmin(req CreateCategoryRequest) (*models.Category, error)
	UpdateCategoryAdmin(id string, req UpdateCategoryRequest) (*models.Category, error)
	DeleteCategoryAdmin(id string) error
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
	CreateCMSWithNotify(input models.Destination, notifyNearby bool, notifyRadiusKm float64) (models.Destination, error)
	CreateHiddenGem(input CreateHiddenGemInput) (models.Destination, error)
	GetPendingSubmissions() []models.Destination
	GetAdminSubmissions(status string) AdminSubmissionsResponse
	GetMySubmissions(userID string) []models.Destination
	VerifySubmission(id string, status string) (*models.Destination, error)
	VerifySubmissionWithOptions(id string, status string, notifyRadiusKm float64, adminNotes string) (*models.Destination, error)
	UpdateCMS(id string, payload models.Destination) (*models.Destination, error)
	DeleteCMS(id string) (string, error)
	SyncTariffsCMS(id string, tariffs []models.OfficialTariff) (*models.Destination, error)
	GetActiveDiscoveryRadiusKm() float64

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
	repo                Repository
	notifier            DestinationNotifier
	scene360Creator     Scene360Creator
	pointCreatorAwarder PointCreatorAwarder
	defaultRadiusKm     float64
	dispatchWg          sync.WaitGroup
}

func clampNotifyRadius(radiusKm, fallback float64) float64 {
	if math.IsNaN(fallback) || math.IsInf(fallback, 0) || fallback <= 0 {
		fallback = defaultNotifyRadiusKm
	}
	if fallback < minNotifyRadiusKm {
		fallback = minNotifyRadiusKm
	} else if fallback > maxNotifyRadiusKm {
		fallback = maxNotifyRadiusKm
	}
	if math.IsNaN(radiusKm) || math.IsInf(radiusKm, 0) || radiusKm <= 0 {
		return fallback
	}
	if radiusKm < minNotifyRadiusKm {
		return minNotifyRadiusKm
	}
	if radiusKm > maxNotifyRadiusKm {
		return maxNotifyRadiusKm
	}
	return radiusKm
}

// NewService membuat instance service baru (backward-compatible tanpa notifier)
func NewService(repo Repository) Service {
	return NewServiceWithNotifier(repo, nil, defaultNotifyRadiusKm)
}

// NewServiceWithNotifier membuat instance service baru dengan notifier push berbasis radius
func NewServiceWithNotifier(repo Repository, notifier DestinationNotifier, defaultRadiusKm float64) Service {
	return &service{
		repo:            repo,
		notifier:        notifier,
		defaultRadiusKm: clampNotifyRadius(defaultRadiusKm, defaultNotifyRadiusKm),
	}
}

// WaitPendingNotifications menunggu seluruh dispatch push asinkron selesai (untuk sinkronisasi pengujian)
func (s *service) WaitPendingNotifications() {
	s.dispatchWg.Wait()
}

// AttachScene360Creator menghubungkan repository scenes_360 agar usulan destinasi yang melampirkan
// foto panorama 360° otomatis tersimpan ke tabel panorama_scenes.
func AttachScene360Creator(svc Service, creator Scene360Creator) {
	if impl, ok := svc.(*service); ok {
		impl.scene360Creator = creator
	}
}

// AttachPointCreatorAwarder menghubungkan gamification.Service agar pembuat titik destinasi
// otomatis menerima bonus XP POINT_CREATOR satu kali (idempoten) saat usulan disetujui.
func AttachPointCreatorAwarder(svc Service, awarder PointCreatorAwarder) {
	if impl, ok := svc.(*service); ok {
		impl.pointCreatorAwarder = awarder
	}
}

func (s *service) awardPointCreatorXP(dest models.Destination) {
	if s.pointCreatorAwarder == nil {
		return
	}
	uid := strings.TrimSpace(dest.SubmittedByUserID)
	destID := strings.TrimSpace(dest.ID)
	if uid == "" || destID == "" {
		return
	}
	_, _ = s.pointCreatorAwarder.AwardPointCreatorXP(uid, destID, strings.TrimSpace(dest.Name))
}

func (s *service) GetActiveDiscoveryRadiusKm() float64 {
	if p, ok := s.notifier.(interface{ GetDiscoveryRadiusKm() float64 }); ok {
		return clampNotifyRadius(p.GetDiscoveryRadiusKm(), s.defaultRadiusKm)
	}
	return s.defaultRadiusKm
}

func (s *service) dispatchNewDestinationPush(dest models.Destination, notifyRadiusKm float64) {
	if s.notifier == nil {
		return
	}
	if !s.repo.MarkNotificationSent(dest.ID) {
		return
	}

	ev := push.NewDestinationEvent{
		DestinationID: dest.ID,
		Name:          dest.Name,
		CityRegency:   dest.CityRegency,
		CoverImage:    dest.CoverImage,
		Latitude:      dest.Latitude,
		Longitude:     dest.Longitude,
		RadiusKm:      clampNotifyRadius(notifyRadiusKm, s.GetActiveDiscoveryRadiusKm()),
	}

	s.dispatchWg.Add(1)
	go func() {
		defer s.dispatchWg.Done()
		ctx, cancel := context.WithTimeout(context.Background(), asyncNotifyPushTimeout)
		defer cancel()
		s.notifier.NotifyNewDestination(ctx, ev)
	}()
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

func (s *service) ListAdminCategories() *CategoriesResponse {
	categories := s.repo.ListAllCategories()
	return &CategoriesResponse{
		Status:     "success",
		Total:      len(categories),
		Categories: categories,
	}
}

func slugifyCategoryName(raw string) string {
	var b strings.Builder
	prevDash := false
	for _, r := range strings.ToLower(strings.TrimSpace(raw)) {
		if (r >= 'a' && r <= 'z') || (r >= '0' && r <= '9') {
			b.WriteRune(r)
			prevDash = false
		} else if !prevDash && b.Len() > 0 {
			b.WriteByte('-')
			prevDash = true
		}
	}
	return strings.Trim(b.String(), "-")
}

func (s *service) CreateCategoryAdmin(req CreateCategoryRequest) (*models.Category, error) {
	name := common.SanitizePlainText(req.Name, 120)
	if len(name) < 2 {
		return nil, fmt.Errorf("%w: Nama kategori minimal 2 karakter", ErrInvalidCMSPayload)
	}
	slug := slugifyCategoryName(req.Slug)
	if slug == "" {
		slug = slugifyCategoryName(name)
	}
	if slug == "" {
		return nil, fmt.Errorf("%w: Slug kategori tidak valid", ErrInvalidCMSPayload)
	}
	iconURL := strings.TrimSpace(req.IconURL)
	if iconURL != "" {
		if err := common.ValidateSafeMediaURL(iconURL); err != nil {
			return nil, fmt.Errorf("%w: icon_url tidak valid", ErrInvalidCMSPayload)
		}
	}
	cat := models.Category{
		ID:               "cat-" + slug,
		Name:             name,
		Slug:             slug,
		Description:      common.SanitizePlainText(req.Description, 400),
		IconURL:          iconURL,
		RequiresTrekking: req.RequiresTrekking,
		IsActive:         true,
		CreatedAt:        time.Now(),
	}
	created, err := s.repo.CreateCategory(cat)
	if err != nil {
		return nil, err
	}
	return &created, nil
}

func (s *service) UpdateCategoryAdmin(id string, req UpdateCategoryRequest) (*models.Category, error) {
	targetID := strings.TrimSpace(id)
	if targetID == "" {
		return nil, fmt.Errorf("%w: ID kategori wajib diisi", ErrInvalidCMSPayload)
	}
	var current *models.Category
	for _, c := range s.repo.ListAllCategories() {
		if strings.EqualFold(c.ID, targetID) || strings.EqualFold(c.Slug, targetID) {
			cp := c
			current = &cp
			break
		}
	}
	if current == nil {
		return nil, fmt.Errorf("Kategori '%s' tidak ditemukan", targetID)
	}
	updated := *current
	if req.Name != nil {
		cleanName := common.SanitizePlainText(*req.Name, 120)
		if len(cleanName) < 2 {
			return nil, fmt.Errorf("%w: Nama kategori minimal 2 karakter", ErrInvalidCMSPayload)
		}
		updated.Name = cleanName
	}
	if req.Slug != nil {
		if cleanSlug := slugifyCategoryName(*req.Slug); cleanSlug != "" {
			updated.Slug = cleanSlug
		}
	}
	if req.Description != nil {
		updated.Description = common.SanitizePlainText(*req.Description, 400)
	}
	if req.IconURL != nil {
		iconURL := strings.TrimSpace(*req.IconURL)
		if iconURL != "" {
			if err := common.ValidateSafeMediaURL(iconURL); err != nil {
				return nil, fmt.Errorf("%w: icon_url tidak valid", ErrInvalidCMSPayload)
			}
		}
		updated.IconURL = iconURL
	}
	if req.RequiresTrekking != nil {
		updated.RequiresTrekking = *req.RequiresTrekking
	}
	if req.IsActive != nil {
		updated.IsActive = *req.IsActive
	}
	return s.repo.UpdateCategory(current.ID, updated)
}

func (s *service) DeleteCategoryAdmin(id string) error {
	targetID := strings.TrimSpace(id)
	if targetID == "" {
		return fmt.Errorf("%w: ID kategori wajib diisi", ErrInvalidCMSPayload)
	}
	return s.repo.DeleteCategory(targetID)
}

// NormalizeTrekkingLevel menyeragamkan variasi label trekking ke 3 standar kanonis WISGO.
func NormalizeTrekkingLevel(raw string) (string, bool) {
	v := strings.ToLower(strings.TrimSpace(raw))
	switch v {
	case "", "tidak perlu / opsional", "tidak perlu", "tidak ada", "none", "-":
		return "", true
	case "datar / mudah", "mudah (datar)", "mudah", "sangat mudah", "datar", "mudah (akses aspal)", "mudah (jalan aspal)":
		return "Datar / Mudah", true
	case "sedang", "menengah", "medium":
		return "Sedang", true
	case "curam / ekstrem", "ekstrem (curam)", "ekstrem", "curam", "sulit", "hard":
		return "Curam / Ekstrem", true
	default:
		return "", false
	}
}

func (s *service) resolveCategoryMeta(categoryID, categoryName string) (models.Category, bool) {
	all := s.repo.ListAllCategories()
	qID := strings.ToLower(strings.TrimSpace(categoryID))
	qName := strings.ToLower(strings.TrimSpace(categoryName))
	for _, c := range all {
		if qID != "" && (strings.EqualFold(c.ID, qID) || strings.EqualFold(c.Slug, qID)) {
			return c, true
		}
		if qName != "" && (strings.EqualFold(c.Name, qName) || strings.EqualFold(c.Slug, qName) || strings.EqualFold(c.ID, qName)) {
			return c, true
		}
	}
	// Fallback pencocokan nama kategori legacy (mis. "Kuliner Legendaris", "Alam & Tebing")
	if qName != "" {
		mappedID := mapCategoryNameToID(qName, "", false)
		for _, c := range all {
			if strings.EqualFold(c.ID, mappedID) {
				return c, true
			}
		}
	}
	return models.Category{}, false
}

func (s *service) resolveTrekkingLevel(categoryID, categoryName, raw string, strictRequired bool) (string, error) {
	cat, found := s.resolveCategoryMeta(categoryID, categoryName)
	if !found || !cat.RequiresTrekking {
		return "", nil
	}
	norm, ok := NormalizeTrekkingLevel(raw)
	if !ok {
		return "", fmt.Errorf("%w: Level Jalur tidak valid; pilih 'Datar / Mudah', 'Sedang', atau 'Curam / Ekstrem'", ErrInvalidCMSPayload)
	}
	if norm == "" && strictRequired {
		label := strings.TrimSpace(categoryName)
		if label == "" {
			label = cat.Name
		}
		return "", fmt.Errorf("%w: Kategori '%s' mewajibkan pengisian Level Jalur (Datar / Mudah, Sedang, atau Curam / Ekstrem)", ErrInvalidCMSPayload, label)
	}
	return norm, nil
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
	return s.CreateCMSWithNotify(input, true, 0)
}

func (s *service) CreateCMSWithNotify(input models.Destination, notifyNearby bool, notifyRadiusKm float64) (models.Destination, error) {
	if strings.TrimSpace(input.Name) == "" {
		return models.Destination{}, errors.New("Body JSON tidak valid; field 'name' wajib diisi.")
	}
	if strings.TrimSpace(input.CityRegency) == "" {
		return models.Destination{}, fmt.Errorf("%w: Wilayah Kabupaten / Kota ('city_regency') wajib dipilih.", ErrInvalidCMSPayload)
	}
	if strings.TrimSpace(input.Category) == "" && strings.TrimSpace(input.CategoryID) == "" {
		return models.Destination{}, fmt.Errorf("%w: Kategori destinasi ('category') wajib dipilih.", ErrInvalidCMSPayload)
	}
	coverImage := strings.TrimSpace(input.CoverImage)
	if err := common.ValidatePhotoURL(coverImage, common.DefaultMaxPhotoDataURILen, true); err != nil {
		return models.Destination{}, fmt.Errorf("%w: Foto cover tidak valid: %v", ErrInvalidCMSPayload, err)
	}
	if coverImage != "" {
		extURL, err := common.ExternalizePhotoDataURI("destinations", coverImage)
		if err != nil {
			return models.Destination{}, fmt.Errorf("%w: Gagal menyimpan foto cover: %v", ErrInvalidCMSPayload, err)
		}
		coverImage = extURL
	}
	input.CoverImage = coverImage
	if input.MedanIndicator == nil {
		return models.Destination{}, fmt.Errorf("%w: Indikator medan (akses kendaraan, sinyal seluler, kebutuhan pemandu) wajib dipilih.", ErrInvalidCMSPayload)
	}
	if strings.TrimSpace(input.MedanIndicator.VehicleAccess) == "" {
		return models.Destination{}, fmt.Errorf("%w: Akses kendaraan ('medan_indicator.vehicle_access') wajib dipilih.", ErrInvalidCMSPayload)
	}
	if strings.TrimSpace(input.MedanIndicator.CellularSignal) == "" {
		return models.Destination{}, fmt.Errorf("%w: Sinyal seluler ('medan_indicator.cellular_signal') wajib dipilih.", ErrInvalidCMSPayload)
	}
	if strings.TrimSpace(input.MedanIndicator.GuideNeed) == "" {
		return models.Destination{}, fmt.Errorf("%w: Kebutuhan pemandu ('medan_indicator.guide_need') wajib dipilih.", ErrInvalidCMSPayload)
	}
	trek, err := s.resolveTrekkingLevel(input.CategoryID, input.Category, input.MedanIndicator.TrekkingLevel, true)
	if err != nil {
		return models.Destination{}, err
	}
	input.MedanIndicator.TrekkingLevel = trek
	if input.VerificationStatus == "" {
		input.VerificationStatus = "verified"
	}
	created := s.repo.CreateCMS(input)
	if notifyNearby && strings.EqualFold(created.VerificationStatus, "verified") {
		s.dispatchNewDestinationPush(created, notifyRadiusKm)
	}
	return created, nil
}

func (s *service) UpdateCMS(id string, payload models.Destination) (*models.Destination, error) {
	if coverImage := strings.TrimSpace(payload.CoverImage); coverImage != "" {
		if err := common.ValidatePhotoURL(coverImage, common.DefaultMaxPhotoDataURILen, false); err != nil {
			return nil, fmt.Errorf("%w: Foto cover tidak valid: %v", ErrInvalidCMSPayload, err)
		}
		extURL, err := common.ExternalizePhotoDataURI("destinations", coverImage)
		if err != nil {
			return nil, fmt.Errorf("%w: Gagal menyimpan foto cover: %v", ErrInvalidCMSPayload, err)
		}
		payload.CoverImage = extURL
	}
	if payload.Latitude != 0 || payload.Longitude != 0 {
		if math.IsNaN(payload.Latitude) || math.IsInf(payload.Latitude, 0) ||
			math.IsNaN(payload.Longitude) || math.IsInf(payload.Longitude, 0) ||
			payload.Latitude < -90 || payload.Latitude > 90 ||
			payload.Longitude < -180 || payload.Longitude > 180 {
			return nil, fmt.Errorf("%w: Koordinat GPS tidak valid", ErrInvalidCMSPayload)
		}
	}

	effCatID, effCatName := strings.TrimSpace(payload.CategoryID), strings.TrimSpace(payload.Category)
	var existingDest *models.Destination
	if existing, err := s.repo.FindByID(id, false, 0, 0); err == nil && existing != nil {
		existingDest = existing
		if effCatID == "" && effCatName == "" {
			effCatID = existing.CategoryID
			effCatName = existing.Category
		}
	}
	if payload.MedanIndicator != nil {
		trek, err := s.resolveTrekkingLevel(effCatID, effCatName, payload.MedanIndicator.TrekkingLevel, true)
		if err != nil {
			return nil, err
		}
		payload.MedanIndicator.TrekkingLevel = trek
	} else if (payload.Category != "" || payload.CategoryID != "") && existingDest != nil && existingDest.MedanIndicator != nil {
		if cat, found := s.resolveCategoryMeta(effCatID, effCatName); found && !cat.RequiresTrekking && existingDest.MedanIndicator.TrekkingLevel != "" {
			cpMedan := *existingDest.MedanIndicator
			cpMedan.TrekkingLevel = ""
			payload.MedanIndicator = &cpMedan
		}
	}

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

func normalizeDestinationName(name string) string {
	var b strings.Builder
	for _, r := range strings.ToLower(strings.TrimSpace(name)) {
		if unicode.IsLetter(r) || unicode.IsDigit(r) {
			b.WriteRune(r)
		} else {
			b.WriteRune(' ')
		}
	}
	return strings.Join(strings.Fields(b.String()), " ")
}

func (s *service) dispatchSubmissionStatusPush(dest models.Destination) {
	if s.notifier == nil || strings.TrimSpace(dest.SubmittedByUserID) == "" {
		return
	}
	ev := push.SubmissionStatusEvent{
		UserID:          strings.TrimSpace(dest.SubmittedByUserID),
		DestinationID:   dest.ID,
		DestinationName: dest.Name,
		Status:          dest.VerificationStatus,
		AdminNotes:      dest.AdminNotes,
	}
	s.dispatchWg.Add(1)
	go func() {
		defer s.dispatchWg.Done()
		ctx, cancel := context.WithTimeout(context.Background(), asyncNotifyPushTimeout)
		defer cancel()
		_ = s.notifier.NotifySubmissionStatus(ctx, ev)
	}()
}

func (s *service) CreateHiddenGem(input CreateHiddenGemInput) (models.Destination, error) {
	name := strings.TrimSpace(input.Name)
	if len(name) < 3 {
		return models.Destination{}, errors.New("Nama destinasi hidden gem minimal 3 karakter.")
	}

	desc := strings.TrimSpace(input.Description)
	if len(desc) < 10 {
		return models.Destination{}, errors.New("Deskripsi destinasi minimal 10 karakter.")
	}

	if math.IsNaN(input.Latitude) || math.IsInf(input.Latitude, 0) ||
		math.IsNaN(input.Longitude) || math.IsInf(input.Longitude, 0) ||
		(input.Latitude == 0 && input.Longitude == 0) ||
		input.Latitude < -11 || input.Latitude > 6 ||
		input.Longitude < 95 || input.Longitude > 141 {
		return models.Destination{}, errors.New("Koordinat GPS tidak valid atau berada di luar wilayah Indonesia.")
	}

	coverImage := strings.TrimSpace(input.CoverImage)
	if err := common.ValidatePhotoURL(coverImage, common.DefaultMaxPhotoDataURILen, false); err != nil {
		return models.Destination{}, fmt.Errorf("Foto cover tidak valid: %w", err)
	}
	extCover, err := common.ExternalizePhotoDataURI("destinations", coverImage)
	if err != nil {
		return models.Destination{}, fmt.Errorf("Gagal menyimpan file foto cover: %w", err)
	}
	coverImage = extCover

	panorama360URL := strings.TrimSpace(input.Panorama360URL)
	if panorama360URL != "" {
		maxP360DataURILen := (common.MaxPanorama360Bytes * 4 / 3) + 256
		if err := common.ValidatePhotoURL(panorama360URL, maxP360DataURILen, false); err != nil {
			return models.Destination{}, fmt.Errorf("Foto panorama 360° tidak valid: %w", err)
		}
		extP360, err := common.ExternalizePanorama360DataURI("scenes-360", panorama360URL)
		if err != nil {
			return models.Destination{}, fmt.Errorf("Gagal menyimpan file foto panorama 360°: %w", err)
		}
		panorama360URL = extP360
	}

	if math.IsNaN(input.EstimatedCost) || math.IsInf(input.EstimatedCost, 0) || input.EstimatedCost < 0 {
		return models.Destination{}, errors.New("Estimasi biaya tidak boleh bernilai negatif.")
	}

	normalizedName := normalizeDestinationName(name)
	existingList := s.repo.FindAllWithSpatial(SpatialFilterParams{IncludePending: true})
	for _, existing := range existingList {
		st := strings.ToLower(strings.TrimSpace(existing.VerificationStatus))
		if st == "rejected" {
			continue
		}
		sameName := normalizedName != "" && normalizeDestinationName(existing.Name) == normalizedName
		distMeters := common.CalculateHaversineDistance(input.Latitude, input.Longitude, existing.Latitude, existing.Longitude)
		if sameName || distMeters <= 200.0 {
			return models.Destination{}, fmt.Errorf("%w: Destinasi '%s' sudah terdaftar atau terlalu berdekatan (<= 200 m)", ErrDuplicateHiddenGem, existing.Name)
		}
	}

	crowd := "Sepi"
	if strings.TrimSpace(input.CrowdLevel) != "" {
		crowd = strings.TrimSpace(input.CrowdLevel)
	}

	cityRegency := strings.TrimSpace(input.CityRegency)
	if cityRegency == "" {
		return models.Destination{}, fmt.Errorf("%w: Wilayah Kabupaten / Kota wajib dipilih.", ErrInvalidCMSPayload)
	}

	category := strings.TrimSpace(input.Category)
	categoryID := strings.TrimSpace(input.CategoryID)
	if category == "" && categoryID == "" {
		return models.Destination{}, fmt.Errorf("%w: Kategori destinasi wajib dipilih.", ErrInvalidCMSPayload)
	}

	vehicleAccess := strings.TrimSpace(input.VehicleAccess)
	if vehicleAccess == "" {
		return models.Destination{}, fmt.Errorf("%w: Akses kendaraan wajib dipilih.", ErrInvalidCMSPayload)
	}
	cellularSignal := strings.TrimSpace(input.CellularSignal)
	if cellularSignal == "" {
		return models.Destination{}, fmt.Errorf("%w: Kondisi sinyal seluler wajib dipilih.", ErrInvalidCMSPayload)
	}
	guideNeed := strings.TrimSpace(input.GuideNeed)
	if guideNeed == "" {
		return models.Destination{}, fmt.Errorf("%w: Kebutuhan pemandu lokal wajib dipilih.", ErrInvalidCMSPayload)
	}

	dest := models.Destination{
		Name:               name,
		CategoryID:         categoryID,
		Category:           category,
		CityRegency:        cityRegency,
		Description:        desc,
		Latitude:           input.Latitude,
		Longitude:          input.Longitude,
		ElevationM:         input.ElevationM,
		CoverImage:         coverImage,
		CrowdLevel:         crowd,
		IsHiddenGem:        true,
		VerificationStatus: "pending", // Wajib kurasi verifikasi admin sebelum tayang publik
		EstimatedCost:      input.EstimatedCost,
		SubmittedByUserID:  strings.TrimSpace(input.UserID),
		ContributorName:    strings.TrimSpace(input.Contributor),
		TakenBy:            strings.TrimSpace(input.Contributor),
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

	// Validasi Level Jalur kontekstual berdasarkan flag requires_trekking pada kategori terpilih
	resolvedTrekking, err := s.resolveTrekkingLevel(categoryID, category, input.TrekkingLevel, true)
	if err != nil {
		return models.Destination{}, err
	}

	// 5 Indikator Medan Lapangan (tanpa silent default; sudah tervalidasi di atas)
	facilities := strings.TrimSpace(input.Facilities)
	if facilities == "" {
		facilities = "Belum Ada"
	}
	medan := &models.MedanIndicator{
		VehicleAccess:  vehicleAccess,
		TrekkingLevel:  resolvedTrekking,
		CellularSignal: cellularSignal,
		Facilities:     facilities,
		GuideNeed:      guideNeed,
	}
	dest.MedanIndicator = medan

	var pendingScene360 *models.Scene360
	if panorama360URL != "" {
		sceneType := "ground"
		if strings.EqualFold(strings.TrimSpace(input.Panorama360Type), "aerial") {
			sceneType = "aerial"
		}
		sceneTitle := strings.TrimSpace(input.Panorama360Title)
		if sceneTitle == "" {
			sceneTitle = fmt.Sprintf("Panorama 360° %s", name)
		}
		uploadFormat := "url"
		if strings.Contains(strings.ToLower(panorama360URL), "/storage/v1/object/") {
			uploadFormat = "supabase"
		}
		scene := models.Scene360{
			Title:          sceneTitle,
			Type:           sceneType,
			PanoramaURL:    panorama360URL,
			TakenBy:        strings.TrimSpace(input.Contributor),
			UploadFormat:   uploadFormat,
			InitialPitch:   0,
			InitialYaw:     0,
			IsDefaultScene: true,
		}
		pendingScene360 = &scene
		dest.Scenes360 = []models.Scene360{scene}
	}

	created := s.repo.CreateCMS(dest)
	if pendingScene360 != nil && s.scene360Creator != nil {
		sceneCopy := *pendingScene360
		sceneCopy.ID = fmt.Sprintf("scene-%s-01", strings.ToLower(strings.TrimSpace(created.ID)))
		sceneCopy.DestinationID = created.ID
		s.scene360Creator.AddScene360CMS(sceneCopy)
	}
	// Sinkronkan juga ke tabel new_tour agar langsung tampil di Meja Kurasi UgcSubmissionsSubTab.tsx
	newTourCatID := created.CategoryID
	if newTourCatID == "" {
		newTourCatID = "cat-hidden-gem"
	}
	newTourCat := created.Category
	if newTourCat == "" {
		newTourCat = "Hidden Gem"
	}
	_ = s.repo.UpsertNewTour(models.NewTour{
		ID:             fmt.Sprintf("nt-%s", created.ID),
		UserID:         input.UserID,
		Name:           created.Name,
		CategoryID:     newTourCatID,
		Category:       newTourCat,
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

func (s *service) GetAdminSubmissions(status string) AdminSubmissionsResponse {
	normStatus, ok := normalizeSubmissionStatusFilter(status)
	if !ok {
		normStatus = "all"
	}

	all := s.repo.FindSubmissions("all")
	var counts SubmissionStatusCounts
	counts.All = len(all)

	filtered := make([]models.Destination, 0, len(all))
	for _, item := range all {
		st := strings.ToLower(strings.TrimSpace(item.VerificationStatus))
		if st == "" || st == "pending" {
			st = "pending"
			counts.Pending++
		} else if st == "verified" || st == "approved" {
			st = "verified"
			counts.Verified++
		} else if st == "rejected" {
			counts.Rejected++
		}

		if normStatus == "all" || st == normStatus {
			filtered = append(filtered, item)
		}
	}

	return AdminSubmissionsResponse{
		Status:       "success",
		Total:        len(filtered),
		Counts:       counts,
		Destinations: filtered,
	}
}

func (s *service) GetMySubmissions(userID string) []models.Destination {
	return s.repo.FindBySubmittedUser(userID)
}

func (s *service) VerifySubmission(id string, status string) (*models.Destination, error) {
	return s.VerifySubmissionWithOptions(id, status, 0, "")
}

func (s *service) VerifySubmissionWithOptions(id string, status string, notifyRadiusKm float64, adminNotes string) (*models.Destination, error) {
	st := strings.ToLower(strings.TrimSpace(status))
	if st == "approved" {
		st = "verified"
	}
	if st != "verified" && st != "rejected" && st != "pending" {
		return nil, errors.New("Status verifikasi harus 'verified', 'approved', atau 'rejected'.")
	}
	updated, err := s.repo.VerifyDestinationWithNotes(id, st, strings.TrimSpace(adminNotes))
	if err != nil {
		return nil, err
	}
	if st == "verified" && updated != nil {
		// Sinkronkan status mirror new_tour ("nt-<id>") agar persetujuan ulang lewat jalur new_tour
		// selalu mengarah ke destinasi yang sama dan tidak menciptakan destinasi/XP ganda.
		mirrorID := fmt.Sprintf("nt-%s", updated.ID)
		for _, nt := range s.repo.ListNewTours("all") {
			if strings.EqualFold(nt.ID, mirrorID) {
				nt.Status = "approved"
				nt.MergedIntoDestinationID = updated.ID
				if strings.TrimSpace(updated.ContributorName) != "" {
					nt.SubmitterName = strings.TrimSpace(updated.ContributorName)
				} else if nt.SubmitterName == "Wisatawan Komunitas WISGO" {
					nt.SubmitterName = ""
				}
				_ = s.repo.UpsertNewTour(nt)
				break
			}
		}
		s.awardPointCreatorXP(*updated)
		s.dispatchNewDestinationPush(*updated, notifyRadiusKm)
	}
	if (st == "verified" || st == "rejected") && updated != nil {
		s.dispatchSubmissionStatusPush(*updated)
	}
	return updated, nil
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
	dest, tour, err := s.repo.ApproveNewTourToDestination(id)
	if err == nil && dest != nil {
		s.awardPointCreatorXP(*dest)
		s.dispatchNewDestinationPush(*dest, 0)
		s.dispatchSubmissionStatusPush(*dest)
	}
	return dest, tour, err
}

func (s *service) RejectNewTour(id string, reason string) (*models.NewTour, error) {
	return s.repo.RejectNewTour(id, reason)
}

func (s *service) MergeNewTours(req MergeNewToursInput) (*models.Destination, []models.NewTour, error) {
	dest, tours, err := s.repo.MergeNewToursToDestination(req)
	if err == nil && dest != nil {
		// Bonus XP POINT_CREATOR hanya diberikan satu kali kepada pengusul utama (dest.SubmittedByUserID)
		s.awardPointCreatorXP(*dest)
		s.dispatchNewDestinationPush(*dest, 0)
		notifiedUsers := make(map[string]bool)
		if uid := strings.TrimSpace(dest.SubmittedByUserID); uid != "" {
			notifiedUsers[strings.ToLower(uid)] = true
			s.dispatchSubmissionStatusPush(*dest)
		}
		for _, t := range tours {
			uid := strings.TrimSpace(t.UserID)
			if uid == "" || notifiedUsers[strings.ToLower(uid)] {
				continue
			}
			notifiedUsers[strings.ToLower(uid)] = true
			contributorDest := *dest
			contributorDest.SubmittedByUserID = uid
			s.dispatchSubmissionStatusPush(contributorDest)
		}
	}
	return dest, tours, err
}

