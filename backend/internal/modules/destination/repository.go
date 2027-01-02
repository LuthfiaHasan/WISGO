package destination

import (
	"fmt"
	"math"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

const defaultRecentApprovedDays = 14

// Repository antarmuka penyimpanan data destinasi dan kalkulasi spasial
type Repository interface {
	FindAllWithSpatial(params SpatialFilterParams) []models.Destination
	FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error)
	FindByIDsLite(ids []string) []models.Destination
	GetCategories() []models.Category
	ListAllCategories() []models.Category
	CreateCategory(cat models.Category) (models.Category, error)
	UpdateCategory(id string, cat models.Category) (*models.Category, error)
	DeleteCategory(id string) error
	CreateCMS(input models.Destination) models.Destination
	UpdateCMS(id string, payload models.Destination) (*models.Destination, error)
	DeleteCMS(id string) (string, error)
	SyncTariffsCMS(id string, tariffs []models.OfficialTariff) (*models.Destination, error)
	FindPending() []models.Destination
	FindSubmissions(status string) []models.Destination
	FindBySubmittedUser(userID string) []models.Destination
	VerifyDestination(id string, status string) (*models.Destination, error)
	VerifyDestinationWithNotes(id string, status string, adminNotes string) (*models.Destination, error)
	MarkNotificationSent(id string) bool
	SaveOfflineBundle(destID, version string, payloadJSON []byte)

	// Meja Kurasi Usulan Destinasi Wisatawan (Tabel new_tour)
	ListNewTours(statusFilter string) []models.NewTour
	UpsertNewTour(tour models.NewTour) models.NewTour
	ApproveNewTourToDestination(id string) (*models.Destination, *models.NewTour, error)
	RejectNewTour(id string, reason string) (*models.NewTour, error)
	MergeNewToursToDestination(req MergeNewToursInput) (*models.Destination, []models.NewTour, error)
}

func cloneTimePtr(t *time.Time) *time.Time {
	if t == nil {
		return nil
	}
	cp := *t
	return &cp
}

func isWithinRecentDays(verifiedAt *time.Time, days int) bool {
	if verifiedAt == nil {
		return false
	}
	if days <= 0 {
		days = defaultRecentApprovedDays
	}
	return time.Since(*verifiedAt) <= time.Duration(days)*24*time.Hour
}

func isDestinationNew(verifiedAt *time.Time) bool {
	return isWithinRecentDays(verifiedAt, defaultRecentApprovedDays)
}

func enrichDestinationMeta(d *models.Destination) {
	d.VerifiedAt = cloneTimePtr(d.VerifiedAt)
	d.NotificationSentAt = cloneTimePtr(d.NotificationSentAt)
	d.IsNew = isDestinationNew(d.VerifiedAt)
}

func sortDestinations(results []models.Destination, params SpatialFilterParams) {
	if params.NewlyApproved {
		sort.Slice(results, func(i, j int) bool {
			vi, vj := results[i].VerifiedAt, results[j].VerifiedAt
			if vi != nil && vj != nil && !vi.Equal(*vj) {
				return vi.After(*vj)
			}
			if vi != nil && vj == nil {
				return true
			}
			if vi == nil && vj != nil {
				return false
			}
			if params.HasUserGPS && results[i].DistanceKm != results[j].DistanceKm {
				return results[i].DistanceKm < results[j].DistanceKm
			}
			return results[i].ID < results[j].ID
		})
		return
	}
	if params.HasUserGPS {
		sort.Slice(results, func(i, j int) bool {
			return results[i].DistanceKm < results[j].DistanceKm
		})
	}
}

// CalculateSpatialDistanceKm menghitung jarak spasial GPS dalam km (faktor jalan berliku Minangkabau 1.32x)
func CalculateSpatialDistanceKm(lat1, lon1, lat2, lon2 float64) float64 {
	const earthRadiusKm = 6371.0
	dLat := (lat2 - lat1) * math.Pi / 180.0
	dLon := (lon2 - lon1) * math.Pi / 180.0
	a := math.Sin(dLat/2)*math.Sin(dLat/2) +
		math.Cos(lat1*math.Pi/180.0)*math.Cos(lat2*math.Pi/180.0)*
			math.Sin(dLon/2)*math.Sin(dLon/2)
	c := 2 * math.Atan2(math.Sqrt(a), math.Sqrt(1-a))
	return math.Round(earthRadiusKm*c*1.32*10) / 10
}

// EstimateSumbarTravelMinutes estimasi waktu tempuh jalan lintas Sumatera Barat (rata-rata 38 km/jam)
func EstimateSumbarTravelMinutes(distanceKm float64) int {
	return int(math.Max(10, math.Round((distanceKm/38.0)*60)))
}

type inMemoryRepository struct {
	mu           sync.RWMutex
	destinations []models.Destination
	categories   []models.Category
	newTours     []models.NewTour
}

// NewRepository membuat instance repository baru dengan initial seeder 20 Destinasi Sumbar + new_tour
func NewRepository() Repository {
	return &inMemoryRepository{
		destinations: Seed20DestinationsSumbar(),
		categories:   models.GetDefaultCategories(),
		newTours:     models.GetDefaultNewTours(),
	}
}

func (r *inMemoryRepository) FindAllWithSpatial(params SpatialFilterParams) []models.Destination {
	r.mu.RLock()
	defer r.mu.RUnlock()

	qCat := strings.ToLower(strings.TrimSpace(params.Category))
	qCatID := strings.ToLower(strings.TrimSpace(params.CategoryID))
	qCity := strings.ToLower(strings.TrimSpace(params.CityRegency))
	qCrowd := strings.ToLower(strings.TrimSpace(params.CrowdLevel))
	qSig := strings.ToLower(strings.ReplaceAll(strings.TrimSpace(params.Signal), "_", " "))
	qSearch := strings.ToLower(strings.TrimSpace(params.SearchQuery))

	results := make([]models.Destination, 0)
	for _, d := range r.destinations {
		// Filter status verifikasi: Default publik hanya menampilkan yang terverifikasi (bukan pending / rejected / closed / closed_disaster)
		if !params.IncludePending {
			if d.VerificationStatus != "" && d.VerificationStatus != "verified" {
				continue
			}
		} else if params.VerificationStatus != "" && d.VerificationStatus != params.VerificationStatus {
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
		if qCat != "" && !strings.Contains(strings.ToLower(d.Category), qCat) && strings.ToLower(d.CategoryID) != qCat {
			continue
		}
		if qCity != "" && !strings.Contains(strings.ToLower(d.CityRegency), qCity) {
			continue
		}
		if qCrowd != "" && strings.ToLower(d.CrowdLevel) != qCrowd {
			continue
		}
		if qSig != "" && d.MedanIndicator != nil && !strings.Contains(strings.ToLower(d.MedanIndicator.CellularSignal), qSig) {
			continue
		}
		if qSearch != "" {
			matched := strings.Contains(strings.ToLower(d.Name), qSearch) ||
				strings.Contains(strings.ToLower(d.CityRegency), qSearch) ||
				strings.Contains(strings.ToLower(d.Description), qSearch) ||
				strings.Contains(strings.ToLower(d.Slug), qSearch)
			if !matched {
				continue
			}
		}

		item := d
		enrichDestinationMeta(&item)
		if params.HasUserGPS {
			item.DistanceKm = CalculateSpatialDistanceKm(params.UserLat, params.UserLng, d.Latitude, d.Longitude)
			item.TravelTimeMin = EstimateSumbarTravelMinutes(item.DistanceKm)
		}
		EnrichDestinationFullDetail(&item, "")
		results = append(results, item)
	}

	sortDestinations(results, params)

	return results
}

func (r *inMemoryRepository) FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	key := strings.ToLower(strings.TrimSpace(idOrSlugOrQR))
	for _, d := range r.destinations {
		if strings.ToLower(d.ID) == key ||
			strings.ToLower(d.Slug) == key ||
			strings.ToLower(d.QRPlacardCode) == key {
			item := d
			enrichDestinationMeta(&item)
			if hasUserGPS {
				item.DistanceKm = CalculateSpatialDistanceKm(userLat, userLng, d.Latitude, d.Longitude)
				item.TravelTimeMin = EstimateSumbarTravelMinutes(item.DistanceKm)
			}
			if item.Weather == nil {
				item.Weather = GetRealtimeWeather(d.Latitude, d.Longitude, item.CityRegency)
				if item.Weather != nil {
					item.WeatherStatus = item.Weather.WeatherStatus
				}
			}
			EnrichDestinationFullDetail(&item, "")
			return &item, nil
		}
	}
	return nil, fmt.Errorf("Destinasi '%s' tidak ditemukan", idOrSlugOrQR)
}

func (r *inMemoryRepository) countDestinationsByCategoryLocked() map[string]int {
	counts := make(map[string]int)
	for _, d := range r.destinations {
		if d.VerificationStatus != "pending" && d.VerificationStatus != "rejected" {
			counts[strings.ToLower(strings.TrimSpace(d.CategoryID))]++
			counts[strings.ToLower(strings.TrimSpace(d.Category))]++
		}
	}
	return counts
}

func (r *inMemoryRepository) ListAllCategories() []models.Category {
	r.mu.RLock()
	defer r.mu.RUnlock()

	counts := r.countDestinationsByCategoryLocked()
	out := make([]models.Category, len(r.categories))
	for i, c := range r.categories {
		if cnt, ok := counts[strings.ToLower(c.ID)]; ok {
			c.DestinationCount = cnt
		} else if cnt, ok := counts[strings.ToLower(c.Name)]; ok {
			c.DestinationCount = cnt
		} else {
			c.DestinationCount = 0
		}
		out[i] = c
	}
	return out
}

func (r *inMemoryRepository) GetCategories() []models.Category {
	all := r.ListAllCategories()
	active := make([]models.Category, 0, len(all))
	for _, c := range all {
		if c.IsActive {
			active = append(active, c)
		}
	}
	return active
}

func (r *inMemoryRepository) CreateCategory(cat models.Category) (models.Category, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	for _, existing := range r.categories {
		if strings.EqualFold(existing.Slug, cat.Slug) || strings.EqualFold(existing.Name, cat.Name) {
			return models.Category{}, fmt.Errorf("Kategori '%s' sudah terdaftar", cat.Name)
		}
	}
	r.categories = append(r.categories, cat)
	return cat, nil
}

func (r *inMemoryRepository) UpdateCategory(id string, cat models.Category) (*models.Category, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	idx := -1
	for i, existing := range r.categories {
		if strings.EqualFold(existing.ID, id) || strings.EqualFold(existing.Slug, id) {
			idx = i
			break
		}
	}
	if idx == -1 {
		return nil, fmt.Errorf("Kategori '%s' tidak ditemukan", id)
	}
	for i, existing := range r.categories {
		if i == idx {
			continue
		}
		if strings.EqualFold(existing.Name, cat.Name) || strings.EqualFold(existing.Slug, cat.Slug) {
			return nil, fmt.Errorf("Kategori '%s' sudah terdaftar", cat.Name)
		}
	}
	cat.ID = r.categories[idx].ID
	cat.CreatedAt = r.categories[idx].CreatedAt
	r.categories[idx] = cat
	cp := cat
	return &cp, nil
}

func (r *inMemoryRepository) DeleteCategory(id string) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	for i, existing := range r.categories {
		if strings.EqualFold(existing.ID, id) || strings.EqualFold(existing.Slug, id) {
			r.categories[i].IsActive = false
			return nil
		}
	}
	return fmt.Errorf("Kategori '%s' tidak ditemukan", id)
}

func buildUniqueSlug(rawSlug, name, id string, slugTaken func(slug string) bool) string {
	slug := strings.TrimSpace(rawSlug)
	if slug == "" {
		slug = strings.ToLower(strings.ReplaceAll(strings.TrimSpace(name), " ", "-"))
	}
	if len(slug) > 120 {
		slug = slug[:120]
	}
	if slugTaken != nil && slugTaken(slug) {
		suffix := "-" + strings.ToLower(strings.TrimSpace(id))
		maxBase := 120 - len(suffix)
		if maxBase < 1 {
			maxBase = 1
		}
		base := slug
		if len(base) > maxBase {
			base = base[:maxBase]
		}
		slug = base + suffix
	}
	return slug
}

func normalizeDestinationCheckIn(d *models.Destination) {
	if d == nil {
		return
	}
	if d.CheckInEnabled == nil {
		disabled := false
		d.CheckInEnabled = &disabled
	}
	if d.CheckInRadiusM < 50 {
		d.CheckInRadiusM = 200
	} else if d.CheckInRadiusM > 2000 {
		d.CheckInRadiusM = 2000
	}
	if d.CheckInPoints <= 0 {
		d.CheckInPoints = 50
	}
}

func (r *inMemoryRepository) CreateCMS(input models.Destination) models.Destination {
	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now()
	if input.ID == "" {
		input.ID = fmt.Sprintf("dest-%03d", len(r.destinations)+1)
	}
	normalizeDestinationCheckIn(&input)
	input.Slug = buildUniqueSlug(input.Slug, input.Name, input.ID, func(candidate string) bool {
		for _, existing := range r.destinations {
			if !strings.EqualFold(existing.ID, input.ID) && strings.EqualFold(existing.Slug, candidate) {
				return true
			}
		}
		return false
	})
	if input.CategoryID == "" {
		input.CategoryID = mapCategoryNameToID(input.Category, input.Name, input.IsHiddenGem)
	}
	input.Category = mapCategoryIDToName(input.CategoryID)
	input.AdminNotes = strings.TrimSpace(input.AdminNotes)
	input.SubmittedByUserID = strings.TrimSpace(input.SubmittedByUserID)
	input.ContributorName = strings.TrimSpace(input.ContributorName)
	input.TakenBy = strings.TrimSpace(input.TakenBy)
	input.CreatedAt = now
	input.UpdatedAt = now
	if strings.EqualFold(input.VerificationStatus, "verified") && input.VerifiedAt == nil {
		verifiedAt := now
		input.VerifiedAt = &verifiedAt
	}
	input.VerifiedAt = cloneTimePtr(input.VerifiedAt)
	input.NotificationSentAt = cloneTimePtr(input.NotificationSentAt)
	input.IsNew = isDestinationNew(input.VerifiedAt)
	if len(input.Scenes360) > 0 {
		normalizedScenes := make([]models.Scene360, len(input.Scenes360))
		for idx, sc := range input.Scenes360 {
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
			sc.TakenBy = strings.TrimSpace(sc.TakenBy)
			if idx == 0 {
				sc.IsDefaultScene = true
			}
			normalizedScenes[idx] = sc
		}
		input.Scenes360 = normalizedScenes
	}

	for i, existing := range r.destinations {
		if strings.EqualFold(existing.ID, input.ID) {
			r.destinations[i] = input
			out := input
			enrichDestinationMeta(&out)
			return out
		}
	}
	r.destinations = append(r.destinations, input)
	out := input
	enrichDestinationMeta(&out)
	return out
}

func normalizeSubmissionStatusFilter(status string) (string, bool) {
	switch strings.ToLower(strings.TrimSpace(status)) {
	case "", "all":
		return "all", true
	case "approved", "verified":
		return "verified", true
	case "pending":
		return "pending", true
	case "rejected":
		return "rejected", true
	default:
		return "", false
	}
}

func isTouristSubmission(d models.Destination) bool {
	if strings.TrimSpace(d.SubmittedByUserID) != "" || strings.TrimSpace(d.ContributorName) != "" {
		return true
	}
	st := strings.ToLower(strings.TrimSpace(d.VerificationStatus))
	return st == "pending" || st == "rejected"
}

func effectiveSubmissionTime(d models.Destination) time.Time {
	t := d.CreatedAt
	if d.UpdatedAt.After(t) {
		t = d.UpdatedAt
	}
	if d.VerifiedAt != nil && d.VerifiedAt.After(t) {
		t = *d.VerifiedAt
	}
	return t
}

func sortSubmissionsDesc(results []models.Destination) {
	sort.Slice(results, func(i, j int) bool {
		ti, tj := effectiveSubmissionTime(results[i]), effectiveSubmissionTime(results[j])
		if !ti.Equal(tj) {
			return ti.After(tj)
		}
		if !results[i].CreatedAt.Equal(results[j].CreatedAt) {
			return results[i].CreatedAt.After(results[j].CreatedAt)
		}
		return results[i].ID > results[j].ID
	})
}

func applyCMSUpdateFields(d *models.Destination, payload models.Destination) {
	if payload.Name != "" {
		d.Name = payload.Name
	}
	if slug := strings.TrimSpace(payload.Slug); slug != "" {
		d.Slug = slug
	}
	if payload.CategoryID != "" {
		d.CategoryID = payload.CategoryID
		d.Category = mapCategoryIDToName(payload.CategoryID)
	} else if payload.Category != "" {
		d.Category = payload.Category
		d.CategoryID = mapCategoryNameToID(payload.Category, d.Name, d.IsHiddenGem)
	}
	if payload.CityRegency != "" {
		d.CityRegency = payload.CityRegency
	}
	if payload.Description != "" {
		d.Description = payload.Description
	}
	if payload.CrowdLevel != "" {
		d.CrowdLevel = payload.CrowdLevel
	}
	if cover := strings.TrimSpace(payload.CoverImage); cover != "" {
		d.CoverImage = cover
	}
	if takenBy := strings.TrimSpace(payload.TakenBy); takenBy != "" {
		d.TakenBy = takenBy
	}
	if (payload.Latitude != 0 || payload.Longitude != 0) &&
		!math.IsNaN(payload.Latitude) && !math.IsInf(payload.Latitude, 0) &&
		!math.IsNaN(payload.Longitude) && !math.IsInf(payload.Longitude, 0) &&
		payload.Latitude >= -90 && payload.Latitude <= 90 &&
		payload.Longitude >= -180 && payload.Longitude <= 180 {
		d.Latitude = payload.Latitude
		d.Longitude = payload.Longitude
	}
	if payload.DistanceKm > 0 && !math.IsNaN(payload.DistanceKm) && !math.IsInf(payload.DistanceKm, 0) {
		d.DistanceKm = payload.DistanceKm
	}
	if payload.TravelTimeMin > 0 {
		d.TravelTimeMin = payload.TravelTimeMin
	}
	if payload.EstimatedCost > 0 && !math.IsNaN(payload.EstimatedCost) && !math.IsInf(payload.EstimatedCost, 0) {
		d.EstimatedCost = payload.EstimatedCost
	}
	if payload.ElevationM > 0 {
		d.ElevationM = payload.ElevationM
	}
	if oh := strings.TrimSpace(payload.OpeningHours); oh != "" {
		d.OpeningHours = oh
	}
	if payload.CheckInEnabled != nil {
		val := *payload.CheckInEnabled
		d.CheckInEnabled = &val
	}
	if payload.CheckInRadiusM >= 50 && payload.CheckInRadiusM <= 2000 {
		d.CheckInRadiusM = payload.CheckInRadiusM
	}
	if payload.CheckInPoints > 0 {
		d.CheckInPoints = payload.CheckInPoints
	}
	normalizeDestinationCheckIn(d)
	d.UpdatedAt = time.Now()
}

func mergeUpdatedMedan(existing, incoming *models.MedanIndicator, destID string) *models.MedanIndicator {
	if incoming == nil {
		return existing
	}
	merged := *incoming
	merged.DestinationID = destID
	if merged.ID == "" {
		if existing != nil && existing.ID != "" {
			merged.ID = existing.ID
		} else {
			merged.ID = fmt.Sprintf("medan-%s", destID)
		}
	}
	if strings.TrimSpace(merged.CellularSignal) == "" && existing != nil {
		merged.CellularSignal = existing.CellularSignal
	}
	return &merged
}

func normalizeUpdatedTips(tips []models.LocalTip, destID string) []models.LocalTip {
	out := make([]models.LocalTip, 0, len(tips))
	for idx, tip := range tips {
		t := tip
		t.DestinationID = destID
		if strings.TrimSpace(t.ID) == "" {
			t.ID = fmt.Sprintf("tip-%s-%d", destID, idx+1)
		}
		if strings.TrimSpace(t.Content) == "" {
			t.Content = t.Aturan
		}
		if strings.TrimSpace(t.Aturan) == "" {
			t.Aturan = t.Content
		}
		out = append(out, t)
	}
	return out
}

func (r *inMemoryRepository) UpdateCMS(id string, payload models.Destination) (*models.Destination, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := strings.ToLower(strings.TrimSpace(id))
	for i := range r.destinations {
		d := &r.destinations[i]
		if strings.ToLower(d.ID) == key || strings.ToLower(d.Slug) == key {
			applyCMSUpdateFields(d, payload)
			if payload.MedanIndicator != nil {
				d.MedanIndicator = mergeUpdatedMedan(d.MedanIndicator, payload.MedanIndicator, d.ID)
			}
			if len(payload.Tips) > 0 {
				d.Tips = normalizeUpdatedTips(payload.Tips, d.ID)
			}
			if len(payload.Tariffs) > 0 {
				d.Tariffs = payload.Tariffs
			}
			res := *d
			enrichDestinationMeta(&res)
			return &res, nil
		}
	}
	return nil, fmt.Errorf("Destinasi '%s' tidak ditemukan", id)
}

func (r *inMemoryRepository) DeleteCMS(id string) (string, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := strings.ToLower(strings.TrimSpace(id))
	for i, d := range r.destinations {
		if strings.ToLower(d.ID) == key || strings.ToLower(d.Slug) == key {
			deletedID := d.ID
			r.destinations = append(r.destinations[:i], r.destinations[i+1:]...)
			return deletedID, nil
		}
	}
	return "", fmt.Errorf("Destinasi '%s' tidak ditemukan", id)
}

func (r *inMemoryRepository) SyncTariffsCMS(id string, tariffs []models.OfficialTariff) (*models.Destination, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := strings.ToLower(strings.TrimSpace(id))
	for i, d := range r.destinations {
		if strings.ToLower(d.ID) == key || strings.ToLower(d.Slug) == key {
			r.destinations[i].Tariffs = tariffs
			r.destinations[i].UpdatedAt = time.Now()
			res := r.destinations[i]
			enrichDestinationMeta(&res)
			return &res, nil
		}
	}
	return nil, fmt.Errorf("Destinasi '%s' tidak ditemukan", id)
}

func (r *inMemoryRepository) FindByIDsLite(ids []string) []models.Destination {
	r.mu.RLock()
	defer r.mu.RUnlock()

	if len(ids) == 0 {
		return nil
	}
	lookup := make(map[string]models.Destination, len(r.destinations)*3)
	for _, d := range r.destinations {
		lookup[strings.ToLower(d.ID)] = d
		if d.Slug != "" {
			lookup[strings.ToLower(d.Slug)] = d
		}
		if d.QRPlacardCode != "" {
			lookup[strings.ToLower(d.QRPlacardCode)] = d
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
	return results
}

func (r *inMemoryRepository) FindPending() []models.Destination {
	r.mu.RLock()
	defer r.mu.RUnlock()

	var results []models.Destination
	for _, d := range r.destinations {
		if d.VerificationStatus == "pending" {
			results = append(results, d)
		}
	}
	return results
}

func (r *inMemoryRepository) FindSubmissions(status string) []models.Destination {
	r.mu.RLock()
	defer r.mu.RUnlock()

	normStatus, ok := normalizeSubmissionStatusFilter(status)
	if !ok {
		normStatus = "all"
	}

	results := make([]models.Destination, 0)
	for _, d := range r.destinations {
		if !isTouristSubmission(d) {
			continue
		}
		st := strings.ToLower(strings.TrimSpace(d.VerificationStatus))
		if st == "" {
			st = "pending"
		}
		if normStatus != "all" && st != normStatus {
			continue
		}
		item := d
		enrichDestinationMeta(&item)
		results = append(results, item)
	}
	sortSubmissionsDesc(results)
	return results
}

func (r *inMemoryRepository) FindBySubmittedUser(userID string) []models.Destination {
	r.mu.RLock()
	defer r.mu.RUnlock()

	key := strings.TrimSpace(userID)
	results := make([]models.Destination, 0)
	if key == "" {
		return results
	}
	for _, d := range r.destinations {
		if strings.EqualFold(strings.TrimSpace(d.SubmittedByUserID), key) {
			item := d
			enrichDestinationMeta(&item)
			results = append(results, item)
		}
	}
	sort.Slice(results, func(i, j int) bool {
		if !results[i].CreatedAt.Equal(results[j].CreatedAt) {
			return results[i].CreatedAt.After(results[j].CreatedAt)
		}
		return results[i].ID > results[j].ID
	})
	return results
}

func (r *inMemoryRepository) VerifyDestination(id string, status string) (*models.Destination, error) {
	return r.VerifyDestinationWithNotes(id, status, "")
}

func (r *inMemoryRepository) VerifyDestinationWithNotes(id string, status string, adminNotes string) (*models.Destination, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := strings.ToLower(strings.TrimSpace(id))
	trimmedNotes := strings.TrimSpace(adminNotes)
	for i, d := range r.destinations {
		if strings.ToLower(d.ID) == key || strings.ToLower(d.Slug) == key {
			now := time.Now()
			r.destinations[i].VerificationStatus = status
			r.destinations[i].AdminNotes = trimmedNotes
			if strings.EqualFold(status, "verified") && r.destinations[i].VerifiedAt == nil {
				verifiedAt := now
				r.destinations[i].VerifiedAt = &verifiedAt
			}
			r.destinations[i].UpdatedAt = now
			res := r.destinations[i]
			enrichDestinationMeta(&res)
			return &res, nil
		}
	}
	return nil, fmt.Errorf("Destinasi '%s' tidak ditemukan untuk diverifikasi", id)
}

func (r *inMemoryRepository) MarkNotificationSent(id string) bool {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := strings.ToLower(strings.TrimSpace(id))
	for i, d := range r.destinations {
		if strings.ToLower(d.ID) == key || strings.ToLower(d.Slug) == key {
			if r.destinations[i].NotificationSentAt != nil {
				return false
			}
			now := time.Now()
			r.destinations[i].NotificationSentAt = &now
			return true
		}
	}
	return false
}

func (r *inMemoryRepository) SaveOfflineBundle(destID, version string, payloadJSON []byte) {}

func (r *inMemoryRepository) ListNewTours(statusFilter string) []models.NewTour {
	r.mu.RLock()
	defer r.mu.RUnlock()

	st := strings.ToLower(strings.TrimSpace(statusFilter))
	if st == "" || st == "all" {
		out := make([]models.NewTour, len(r.newTours))
		copy(out, r.newTours)
		return out
	}

	var results []models.NewTour
	for _, n := range r.newTours {
		if strings.ToLower(n.Status) == st {
			results = append(results, n)
		}
	}
	return results
}

func (r *inMemoryRepository) UpsertNewTour(tour models.NewTour) models.NewTour {
	r.mu.Lock()
	defer r.mu.Unlock()

	if strings.TrimSpace(tour.ID) == "" {
		tour.ID = fmt.Sprintf("nt-%d", time.Now().UnixNano()%1000000)
	}
	if strings.TrimSpace(tour.UserID) == "" {
		tour.UserID = "usr-tourist-01"
	}
	if strings.TrimSpace(tour.CategoryID) == "" {
		tour.CategoryID = mapCategoryNameToID(tour.Category, tour.Name, tour.IsSensitive)
	}
	tour.Category = mapCategoryIDToName(tour.CategoryID)
	if strings.TrimSpace(tour.Status) == "" {
		tour.Status = "pending"
	}
	if strings.TrimSpace(tour.SubmitterName) == "" {
		tour.SubmitterName = "Wisatawan Komunitas WISGO"
	}
	if strings.TrimSpace(tour.SubmitterPhone) == "" {
		tour.SubmitterPhone = "6281234567890"
	}
	if strings.TrimSpace(tour.PhotoURL) == "" {
		tour.PhotoURL = "https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=900&q=80"
	}
	if strings.TrimSpace(tour.CreatedAt) == "" {
		tour.CreatedAt = time.Now().Format(time.RFC3339)
	}

	for i, existing := range r.newTours {
		if strings.EqualFold(existing.ID, tour.ID) {
			r.newTours[i] = tour
			return tour
		}
	}
	r.newTours = append([]models.NewTour{tour}, r.newTours...)
	return tour
}

func buildDestinationFromNewTour(tour models.NewTour) models.Destination {
	newID := fmt.Sprintf("dest-%d", time.Now().UnixNano()%1000000)
	catID := tour.CategoryID
	if catID == "" {
		catID = mapCategoryNameToID(tour.Category, tour.Name, tour.IsSensitive)
	}
	catName := mapCategoryIDToName(catID)

	vehicleAccess := "Hanya Motor"
	trekkingLevel := "Mudah (Datar)"
	guideNeed := "Mandiri"
	for _, f := range tour.Facilities {
		fl := strings.ToLower(f)
		if strings.Contains(fl, "parkir") {
			vehicleAccess = "Mobil OK"
		}
		if strings.Contains(fl, "trekking") {
			trekkingLevel = "Sedang"
		}
		if strings.Contains(fl, "pemandu") {
			guideNeed = "Disarankan"
		}
	}
	facLevel := "Belum Ada"
	if len(tour.Facilities) >= 4 {
		facLevel = "Toilet, Musala & Parkir Lengkap"
	} else if len(tour.Facilities) >= 1 {
		facLevel = "Terbatas"
	}

	cover := tour.PhotoURL
	if cover == "" {
		cover = "https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1200&q=80"
	}

	distKm := CalculateSpatialDistanceKm(-0.9471, 100.4172, tour.Latitude, tour.Longitude)
	travelMin := EstimateSumbarTravelMinutes(distKm)
	now := time.Now()
	verifiedAt := now

	return models.Destination{
		ID:                 newID,
		Slug:               strings.ToLower(strings.ReplaceAll(strings.TrimSpace(tour.Name), " ", "-")),
		Name:               tour.Name,
		CategoryID:         catID,
		Category:           catName,
		CityRegency:        tour.CityRegency,
		Description:        tour.Description,
		Latitude:           tour.Latitude,
		Longitude:          tour.Longitude,
		ElevationM:         250,
		CoverImage:         cover,
		CrowdLevel:         "Sepi",
		DistanceKm:         distKm,
		TravelTimeMin:      travelMin,
		EstimatedCost:      10000,
		IsHiddenGem:        catID == "cat-hidden-gem" || tour.IsSensitive,
		VerificationStatus: "verified",
		VerifiedAt:         &verifiedAt,
		IsNew:              true,
		SubmittedByUserID:  strings.TrimSpace(tour.UserID),
		ContributorName:    strings.TrimSpace(tour.SubmitterName),
		TakenBy:            strings.TrimSpace(tour.SubmitterName),
		QRPlacardCode:      fmt.Sprintf("WISGO-PLG-%d", time.Now().Unix()%10000),
		OpeningHours:       "08.00 - 17.00 WIB",
		MedanIndicator: &models.MedanIndicator{
			ID:             fmt.Sprintf("med-%s", newID),
			DestinationID:  newID,
			VehicleAccess:  vehicleAccess,
			TrekkingLevel:  trekkingLevel,
			CellularSignal: "4G Kuat",
			Facilities:     facLevel,
			GuideNeed:      guideNeed,
		},
		Tips: []models.LocalTip{
			{
				ID:            fmt.Sprintf("art-%d", time.Now().UnixNano()%100000),
				DestinationID: newID,
				CategoryID:    "cat-rule-lingkungan",
				Title:         "Tips Menjaga Tempat Ini",
				Content:       tour.TipsMenjaga,
				Aturan:        tour.TipsMenjaga,
				IsImportant:   true,
			},
		},
		CreatedAt: now,
		UpdatedAt: now,
	}
}

func (r *inMemoryRepository) ApproveNewTourToDestination(id string) (*models.Destination, *models.NewTour, error) {
	r.mu.Lock()
	var target *models.NewTour
	targetIdx := -1
	for i, n := range r.newTours {
		if strings.EqualFold(n.ID, id) {
			cp := n
			target = &cp
			targetIdx = i
			break
		}
	}
	if target == nil {
		r.mu.Unlock()
		return nil, nil, fmt.Errorf("Usulan new_tour '%s' tidak ditemukan", id)
	}

	// Idempotent guard: kembalikan destinasi yang sudah dibuat (atau mirror dual-write nt-<destID>)
	lookupDestID := strings.TrimSpace(target.MergedIntoDestinationID)
	if lookupDestID == "" && strings.HasPrefix(strings.ToLower(strings.TrimSpace(target.ID)), "nt-") {
		lookupDestID = strings.TrimSpace(target.ID)[3:]
	}
	if lookupDestID != "" {
		for idx := range r.destinations {
			if strings.EqualFold(r.destinations[idx].ID, lookupDestID) {
				if !strings.EqualFold(r.destinations[idx].VerificationStatus, "verified") {
					now := time.Now()
					r.destinations[idx].VerificationStatus = "verified"
					if r.destinations[idx].VerifiedAt == nil {
						r.destinations[idx].VerifiedAt = &now
					}
					r.destinations[idx].UpdatedAt = now
				}
				cp := r.destinations[idx]
				enrichDestinationMeta(&cp)
				target.Status = "approved"
				target.MergedIntoDestinationID = cp.ID
				target.MergedRole = "Pengusul Utama"
				r.newTours[targetIdx] = *target
				r.mu.Unlock()
				return &cp, target, nil
			}
		}
	}

	dest := buildDestinationFromNewTour(*target)
	target.Status = "approved"
	target.MergedIntoDestinationID = dest.ID
	target.MergedRole = "Pengusul Utama"
	r.newTours[targetIdx] = *target
	r.destinations = append([]models.Destination{dest}, r.destinations...)
	r.mu.Unlock()

	return &dest, target, nil
}

func (r *inMemoryRepository) RejectNewTour(id string, reason string) (*models.NewTour, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if strings.TrimSpace(reason) == "" {
		reason = "Belum memenuhi kriteria kurasi Dispar Sumbar."
	}
	for i, n := range r.newTours {
		if strings.EqualFold(n.ID, id) {
			r.newTours[i].Status = "rejected"
			r.newTours[i].AdminNotes = reason
			updated := r.newTours[i]
			return &updated, nil
		}
	}
	return nil, fmt.Errorf("Usulan new_tour '%s' tidak ditemukan", id)
}

func (r *inMemoryRepository) MergeNewToursToDestination(req MergeNewToursInput) (*models.Destination, []models.NewTour, error) {
	r.mu.Lock()
	var matched []models.NewTour
	idSet := make(map[string]bool)
	for _, sid := range req.SubmissionIDs {
		idSet[strings.ToLower(strings.TrimSpace(sid))] = true
	}
	for _, sub := range req.Submissions {
		idSet[strings.ToLower(strings.TrimSpace(sub.ID))] = true
	}

	for _, n := range r.newTours {
		if idSet[strings.ToLower(n.ID)] {
			matched = append(matched, n)
		}
	}
	if len(matched) == 0 && len(req.Submissions) > 0 {
		matched = req.Submissions
	}
	if len(matched) == 0 {
		r.mu.Unlock()
		return nil, nil, fmt.Errorf("Tidak ada usulan new_tour yang ditemukan untuk digabungkan")
	}

	primarySub := matched[0]
	photoSub := matched[0]
	for _, s := range matched {
		if strings.EqualFold(s.ID, req.PrimaryDataSubmissionID) {
			primarySub = s
		}
		if strings.EqualFold(s.ID, req.CoverPhotoSubmissionID) {
			photoSub = s
		}
	}

	mergedTour := primarySub
	if strings.TrimSpace(req.CustomName) != "" {
		mergedTour.Name = strings.TrimSpace(req.CustomName)
	}
	if strings.TrimSpace(req.CustomDescription) != "" {
		mergedTour.Description = strings.TrimSpace(req.CustomDescription)
	}
	if strings.TrimSpace(req.CustomTips) != "" {
		mergedTour.TipsMenjaga = strings.TrimSpace(req.CustomTips)
	}
	if photoSub.PhotoURL != "" {
		mergedTour.PhotoURL = photoSub.PhotoURL
	}

	var dest models.Destination
	reusedExisting := false
	lookupDestID := strings.TrimSpace(primarySub.MergedIntoDestinationID)
	if lookupDestID == "" && strings.HasPrefix(strings.ToLower(strings.TrimSpace(primarySub.ID)), "nt-") {
		lookupDestID = strings.TrimSpace(primarySub.ID)[3:]
	}
	if lookupDestID != "" {
		for idx := range r.destinations {
			if strings.EqualFold(r.destinations[idx].ID, lookupDestID) {
				if !strings.EqualFold(r.destinations[idx].VerificationStatus, "verified") {
					now := time.Now()
					r.destinations[idx].VerificationStatus = "verified"
					if r.destinations[idx].VerifiedAt == nil {
						r.destinations[idx].VerifiedAt = &now
					}
					r.destinations[idx].UpdatedAt = now
				}
				dest = r.destinations[idx]
				reusedExisting = true
				break
			}
		}
	}
	if !reusedExisting {
		dest = buildDestinationFromNewTour(mergedTour)
		if photoCredit := strings.TrimSpace(photoSub.SubmitterName); photoCredit != "" {
			dest.TakenBy = photoCredit
		}
	}
	var updatedTours []models.NewTour

	for i, n := range r.newTours {
		if idSet[strings.ToLower(n.ID)] {
			isPrimary := strings.EqualFold(n.ID, primarySub.ID)
			isPhoto := strings.EqualFold(n.ID, photoSub.ID)
			role := "Pengusul Bersama"
			if isPrimary && isPhoto {
				role = "Pengusul Utama"
			} else if isPrimary {
				role = "Kontributor Data & Tips"
			} else if isPhoto {
				role = "Kontributor Foto"
			}
			r.newTours[i].Status = "approved"
			r.newTours[i].MergedIntoDestinationID = dest.ID
			r.newTours[i].MergedRole = role
			r.newTours[i].AdminNotes = fmt.Sprintf("Digabungkan menjadi destinasi '%s' sebagai %s.", dest.Name, role)
			updatedTours = append(updatedTours, r.newTours[i])
		}
	}
	if len(updatedTours) == 0 {
		for _, sub := range matched {
			cp := sub
			cp.Status = "approved"
			cp.MergedIntoDestinationID = dest.ID
			updatedTours = append(updatedTours, cp)
		}
	}
	if !reusedExisting {
		r.destinations = append([]models.Destination{dest}, r.destinations...)
	}
	r.mu.Unlock()

	return &dest, updatedTours, nil
}


