package push

import (
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
)

// Repository antarmuka penyimpanan token perangkat & broadcast notifikasi berbasis radius
type Repository interface {
	UpsertDevice(d DeviceToken) (DeviceToken, error)
	FindActiveAndroidWithinRadius(lat, lng, radiusKm float64) ([]DeviceTarget, error)
	DisableTokens(tokens []string) error
	SaveRadiusBroadcast(rec RadiusNotificationRecord) error
	ListRadiusBroadcasts(lat, lng float64, hasGPS bool, globalRadiusKm float64) ([]RadiusNotificationRecord, error)
	GetDiscoveryRadiusSetting() (float64, bool, error)
	SaveDiscoveryRadiusSetting(radiusKm float64) error
	RecordUserNotification(userID, notifType, title, message, referenceID string) error
}

func isFiniteCoordinate(lat, lng float64) bool {
	if math.IsNaN(lat) || math.IsInf(lat, 0) || math.IsNaN(lng) || math.IsInf(lng, 0) {
		return false
	}
	return lat >= -90 && lat <= 90 && lng >= -180 && lng <= 180
}

// hasValidCoordinates menolak Null Island (0, 0) serta nilai di luar rentang koordinat bumi
func hasValidCoordinates(lat, lng float64) bool {
	if !isFiniteCoordinate(lat, lng) {
		return false
	}
	if lat == 0 && lng == 0 {
		return false
	}
	return true
}

func cloneFloatPtr(v *float64) *float64 {
	if v == nil {
		return nil
	}
	cp := *v
	return &cp
}

func normalizePlatform(p string) string {
	p = strings.ToLower(strings.TrimSpace(p))
	if p == "" {
		return "android"
	}
	return p
}

type inMemoryRepository struct {
	mu                 sync.RWMutex
	seq                uint64
	devices            map[string]DeviceToken
	broadcasts         []RadiusNotificationRecord
	userNotifications  []UserNotificationRecord
	hasDiscoveryRadius bool
	discoveryRadiusKm  float64
}

// NewRepository membuat repositori push in-memory menggunakan kalkulasi Haversine
func NewRepository() Repository {
	return &inMemoryRepository{
		devices:           make(map[string]DeviceToken),
		broadcasts:        make([]RadiusNotificationRecord, 0),
		userNotifications: make([]UserNotificationRecord, 0),
	}
}

func (r *inMemoryRepository) UpsertDevice(d DeviceToken) (DeviceToken, error) {
	deviceID := strings.TrimSpace(d.DeviceID)
	fcmToken := strings.TrimSpace(d.FCMToken)
	if deviceID == "" || fcmToken == "" {
		return DeviceToken{}, errors.New("device_id dan fcm_token wajib diisi")
	}

	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now().UTC()
	existing, exists := r.devices[deviceID]

	id := strings.TrimSpace(d.ID)
	if exists {
		id = existing.ID
	} else if id == "" {
		r.seq++
		id = fmt.Sprintf("dev-%d-%d", now.UnixNano(), r.seq)
	}

	userID := strings.TrimSpace(d.UserID)
	if userID == "" && exists {
		userID = existing.UserID
	}

	var lastLat, lastLng *float64
	if d.LastLat != nil && d.LastLng != nil && hasValidCoordinates(*d.LastLat, *d.LastLng) {
		lastLat = cloneFloatPtr(d.LastLat)
		lastLng = cloneFloatPtr(d.LastLng)
	} else if exists {
		lastLat = cloneFloatPtr(existing.LastLat)
		lastLng = cloneFloatPtr(existing.LastLng)
	}

	for otherID, other := range r.devices {
		if otherID != deviceID && other.FCMToken == fcmToken && other.NotificationsEnabled {
			other.NotificationsEnabled = false
			other.UpdatedAt = now
			r.devices[otherID] = other
		}
	}

	saved := DeviceToken{
		ID:                   id,
		DeviceID:             deviceID,
		UserID:               userID,
		FCMToken:             fcmToken,
		Platform:             normalizePlatform(d.Platform),
		LastLat:              lastLat,
		LastLng:              lastLng,
		NotificationsEnabled: d.NotificationsEnabled,
		LastSeenAt:           now,
		UpdatedAt:            now,
	}
	r.devices[deviceID] = saved

	saved.LastLat = cloneFloatPtr(saved.LastLat)
	saved.LastLng = cloneFloatPtr(saved.LastLng)
	return saved, nil
}

func (r *inMemoryRepository) FindActiveAndroidWithinRadius(lat, lng, radiusKm float64) ([]DeviceTarget, error) {
	if radiusKm <= 0 || !isFiniteCoordinate(lat, lng) {
		return []DeviceTarget{}, nil
	}

	r.mu.RLock()
	defer r.mu.RUnlock()

	targets := make([]DeviceTarget, 0)
	for _, dev := range r.devices {
		if strings.ToLower(dev.Platform) != "android" || !dev.NotificationsEnabled || strings.TrimSpace(dev.FCMToken) == "" {
			continue
		}
		if dev.LastLat == nil || dev.LastLng == nil || !hasValidCoordinates(*dev.LastLat, *dev.LastLng) {
			continue
		}

		distKm := common.CalculateHaversineDistance(lat, lng, *dev.LastLat, *dev.LastLng) / 1000.0
		if distKm <= radiusKm {
			targets = append(targets, DeviceTarget{
				DeviceID:   dev.DeviceID,
				UserID:     dev.UserID,
				FCMToken:   dev.FCMToken,
				Platform:   dev.Platform,
				DistanceKm: math.Round(distKm*100) / 100,
			})
		}
	}

	sort.Slice(targets, func(i, j int) bool {
		if targets[i].DistanceKm != targets[j].DistanceKm {
			return targets[i].DistanceKm < targets[j].DistanceKm
		}
		return targets[i].DeviceID < targets[j].DeviceID
	})

	return targets, nil
}

func (r *inMemoryRepository) DisableTokens(tokens []string) error {
	tokenSet := make(map[string]struct{}, len(tokens))
	for _, tok := range tokens {
		tok = strings.TrimSpace(tok)
		if tok != "" {
			tokenSet[tok] = struct{}{}
		}
	}
	if len(tokenSet) == 0 {
		return nil
	}

	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now().UTC()
	for id, dev := range r.devices {
		if _, match := tokenSet[dev.FCMToken]; match {
			dev.NotificationsEnabled = false
			dev.UpdatedAt = now
			r.devices[id] = dev
		}
	}
	return nil
}

func (r *inMemoryRepository) SaveRadiusBroadcast(rec RadiusNotificationRecord) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now().UTC()
	if strings.TrimSpace(rec.ID) == "" {
		r.seq++
		rec.ID = fmt.Sprintf("ntf-rad-%d-%d", now.UnixNano(), r.seq)
	}
	if strings.TrimSpace(rec.NotificationType) == "" {
		rec.NotificationType = "NEW_DESTINATION"
	}
	if strings.TrimSpace(rec.TargetScope) == "" {
		rec.TargetScope = "radius_broadcast"
	}
	if rec.CreatedAt.IsZero() {
		rec.CreatedAt = now
	}

	r.broadcasts = append(r.broadcasts, rec)
	return nil
}

func (r *inMemoryRepository) ListRadiusBroadcasts(lat, lng float64, hasGPS bool, globalRadiusKm float64) ([]RadiusNotificationRecord, error) {
	if !hasGPS || !hasValidCoordinates(lat, lng) {
		return []RadiusNotificationRecord{}, nil
	}

	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make([]RadiusNotificationRecord, 0, len(r.broadcasts))

	for _, b := range r.broadcasts {
		item := b
		if !hasValidCoordinates(b.TargetLat, b.TargetLng) {
			continue
		}
		effectiveRadius := globalRadiusKm
		if effectiveRadius <= 0 {
			effectiveRadius = b.RadiusKm
		}
		if effectiveRadius <= 0 {
			effectiveRadius = defaultDiscoveryRadiusKm
		}
		distKm := common.CalculateHaversineDistance(lat, lng, b.TargetLat, b.TargetLng) / 1000.0
		if distKm > effectiveRadius {
			continue
		}
		item.DistanceKm = math.Round(distKm*100) / 100
		result = append(result, item)
	}

	sort.Slice(result, func(i, j int) bool {
		return result[i].CreatedAt.After(result[j].CreatedAt)
	})

	if len(result) > 20 {
		result = result[:20]
	}
	return result, nil
}

func (r *inMemoryRepository) GetDiscoveryRadiusSetting() (float64, bool, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	if !r.hasDiscoveryRadius || r.discoveryRadiusKm <= 0 {
		return 0, false, nil
	}
	return r.discoveryRadiusKm, true, nil
}

func (r *inMemoryRepository) SaveDiscoveryRadiusSetting(radiusKm float64) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.discoveryRadiusKm = radiusKm
	r.hasDiscoveryRadius = true
	return nil
}

func (r *inMemoryRepository) RecordUserNotification(userID, notifType, title, message, referenceID string) error {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil
	}

	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now().UTC()
	r.seq++
	id := fmt.Sprintf("ntf-usr-%d-%d", now.UnixNano(), r.seq)
	nt := strings.TrimSpace(notifType)
	if nt == "" {
		nt = "HIDDEN_GEM_STATUS"
	}

	r.userNotifications = append(r.userNotifications, UserNotificationRecord{
		ID:               id,
		UserID:           uid,
		NotificationType: nt,
		Title:            strings.TrimSpace(title),
		Message:          strings.TrimSpace(message),
		ReferenceID:      strings.TrimSpace(referenceID),
		TargetScope:      "user",
		IsRead:           false,
		CreatedAt:        now,
	})
	return nil
}
