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
	GetCategories() []models.Category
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
}

// NewRepository membuat instance repository baru dengan initial seeder 20 Destinasi Sumbar
func NewRepository() Repository {
	return &inMemoryRepository{
		destinations: Seed20DestinationsSumbar(),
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
		// Filter status verifikasi: Default publik hanya menampilkan yang terverifikasi (bukan pending / rejected)
		if !params.IncludePending {
			if d.VerificationStatus == "pending" || d.VerificationStatus == "rejected" {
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
			return &item, nil
		}
	}
	return nil, fmt.Errorf("Destinasi '%s' tidak ditemukan", idOrSlugOrQR)
}

func (r *inMemoryRepository) GetCategories() []models.Category {
	r.mu.RLock()
	defer r.mu.RUnlock()

	categories := models.GetDefaultCategories()
	counts := make(map[string]int)
	for _, d := range r.destinations {
		if d.VerificationStatus != "pending" && d.VerificationStatus != "rejected" {
			counts[d.CategoryID]++
		}
	}

	for i := range categories {
		if cnt, ok := counts[categories[i].ID]; ok {
			categories[i].DestinationCount = cnt
		}
	}
	return categories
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

func (r *inMemoryRepository) CreateCMS(input models.Destination) models.Destination {
	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now()
	if input.ID == "" {
		input.ID = fmt.Sprintf("dest-%03d", len(r.destinations)+1)
	}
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
	input.CreatedAt = now
	input.UpdatedAt = now
	if strings.EqualFold(input.VerificationStatus, "verified") && input.VerifiedAt == nil {
		verifiedAt := now
		input.VerifiedAt = &verifiedAt
	}
	input.VerifiedAt = cloneTimePtr(input.VerifiedAt)
	input.NotificationSentAt = cloneTimePtr(input.NotificationSentAt)
	input.IsNew = isDestinationNew(input.VerifiedAt)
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

