package push

import (
	"context"
	"errors"
	"fmt"
	"log"
	"math"
	"strings"
	"sync"
	"time"
)

const (
	maxBroadcastConcurrency  = 10
	broadcastTimeout         = 15 * time.Second
	maxCoverImageURLLen      = 512
	defaultDiscoveryRadiusKm = 100.0
)

// ErrInvalidDiscoveryRadius menandakan nilai radius penemuan global tidak valid
var ErrInvalidDiscoveryRadius = errors.New("radius penemuan wajib berupa angka lebih dari 0 km (10–500 km)")

// ErrInvalidDevicePayload menandakan payload registrasi perangkat tidak valid (HTTP 400)
var ErrInvalidDevicePayload = errors.New("payload registrasi perangkat tidak valid")

// PushSender antarmuka pengirim notifikasi push (diimplementasikan oleh FCM HTTP v1 sender)
type PushSender interface {
	Send(ctx context.Context, msg PushMessage) error
	IsConfigured() bool
}

// Service antarmuka logika bisnis modul push notifications
type Service interface {
	RegisterDevice(req RegisterDeviceRequest, userID string) (DeviceToken, error)
	NotifyNewDestination(ctx context.Context, ev NewDestinationEvent) BroadcastResult
	NotifySubmissionStatus(ctx context.Context, ev SubmissionStatusEvent) error
	NotifyCertificateIssued(ctx context.Context, ev CertificateIssuedEvent) error
	ListRadiusBroadcasts(lat, lng float64, hasGPS bool) []RadiusNotificationRecord
	ListRadiusBroadcastsWithRadius(lat, lng float64, hasGPS bool, overrideRadiusKm float64) []RadiusNotificationRecord
	GetDiscoveryRadiusKm() float64
	SetDiscoveryRadiusKm(radiusKm float64) (float64, error)
}

type service struct {
	mu              sync.RWMutex
	repo            Repository
	sender          PushSender
	defaultRadiusKm float64
}

func clampRadiusWithDefault(radiusKm, fallback float64) float64 {
	if math.IsNaN(radiusKm) || math.IsInf(radiusKm, 0) || radiusKm <= 0 {
		return fallback
	}
	if radiusKm < 10.0 {
		return 10.0
	}
	if radiusKm > 500.0 {
		return 500.0
	}
	return radiusKm
}

func clampRadiusKm(radiusKm float64) float64 {
	return clampRadiusWithDefault(radiusKm, defaultDiscoveryRadiusKm)
}

func sanitizeCoverImage(raw string) string {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" || len(trimmed) > maxCoverImageURLLen {
		return ""
	}
	if strings.HasPrefix(strings.ToLower(trimmed), "data:") {
		return ""
	}
	return trimmed
}

// NewService membuat instance Service modul push dengan default radius ter-clamp (10..500 km)
func NewService(repo Repository, sender PushSender, defaultRadiusKm float64) Service {
	resolved := clampRadiusKm(defaultRadiusKm)
	if repo != nil {
		if saved, ok, err := repo.GetDiscoveryRadiusSetting(); err == nil && ok {
			resolved = clampRadiusKm(saved)
		}
	}
	return &service{
		repo:            repo,
		sender:          sender,
		defaultRadiusKm: resolved,
	}
}

func (s *service) GetDiscoveryRadiusKm() float64 {
	s.mu.RLock()
	defer s.mu.RUnlock()
	return s.defaultRadiusKm
}

func (s *service) SetDiscoveryRadiusKm(radiusKm float64) (float64, error) {
	if math.IsNaN(radiusKm) || math.IsInf(radiusKm, 0) || radiusKm <= 0 {
		return 0, ErrInvalidDiscoveryRadius
	}
	clamped := clampRadiusKm(radiusKm)
	if s.repo != nil {
		if err := s.repo.SaveDiscoveryRadiusSetting(clamped); err != nil {
			return 0, err
		}
	}
	s.mu.Lock()
	s.defaultRadiusKm = clamped
	s.mu.Unlock()
	return clamped, nil
}

func (s *service) RegisterDevice(req RegisterDeviceRequest, userID string) (DeviceToken, error) {
	deviceID := strings.TrimSpace(req.DeviceID)
	if deviceID == "" {
		return DeviceToken{}, fmt.Errorf("%w: device_id wajib diisi", ErrInvalidDevicePayload)
	}

	fcmToken := strings.TrimSpace(req.FCMToken)
	if fcmToken == "" {
		return DeviceToken{}, fmt.Errorf("%w: fcm_token wajib diisi", ErrInvalidDevicePayload)
	}

	notificationsEnabled := true
	if req.NotificationsEnabled != nil {
		notificationsEnabled = *req.NotificationsEnabled
	}

	var lastLat, lastLng *float64
	if req.Latitude != nil && req.Longitude != nil && hasValidCoordinates(*req.Latitude, *req.Longitude) {
		lat := *req.Latitude
		lng := *req.Longitude
		lastLat = &lat
		lastLng = &lng
	}

	return s.repo.UpsertDevice(DeviceToken{
		DeviceID:             deviceID,
		UserID:               strings.TrimSpace(userID),
		FCMToken:             fcmToken,
		Platform:             normalizePlatform(req.Platform),
		LastLat:              lastLat,
		LastLng:              lastLng,
		NotificationsEnabled: notificationsEnabled,
	})
}

func (s *service) NotifyNewDestination(ctx context.Context, ev NewDestinationEvent) BroadcastResult {
	radiusKm := clampRadiusWithDefault(ev.RadiusKm, s.GetDiscoveryRadiusKm())

	destID := strings.TrimSpace(ev.DestinationID)
	name := strings.TrimSpace(ev.Name)
	if name == "" {
		name = "Destinasi Wisata Baru"
	}
	city := strings.TrimSpace(ev.CityRegency)

	title := fmt.Sprintf("Destinasi Baru: %s", name)
	body := "Jelajahi destinasi wisata baru di dekat lokasimu sekarang!"
	if city != "" {
		body = fmt.Sprintf("Jelajahi destinasi wisata baru di %s sekarang!", city)
	}

	if err := s.repo.SaveRadiusBroadcast(RadiusNotificationRecord{
		NotificationType: "NEW_DESTINATION",
		Title:            title,
		Message:          body,
		ReferenceID:      destID,
		TargetScope:      "radius_broadcast",
		TargetLat:        ev.Latitude,
		TargetLng:        ev.Longitude,
		RadiusKm:         radiusKm,
	}); err != nil {
		log.Printf("[Push WARN] Gagal menyimpan riwayat radius broadcast destinasi %s: %v", destID, err)
	}

	if s.sender == nil || !s.sender.IsConfigured() {
		log.Printf("[Push INFO] Pengirim FCM belum dikonfigurasi; skip push broadcast destinasi %s (radius %.0f km)", destID, radiusKm)
		return BroadcastResult{
			Skipped:  true,
			RadiusKm: radiusKm,
		}
	}

	targets, err := s.repo.FindActiveAndroidWithinRadius(ev.Latitude, ev.Longitude, radiusKm)
	if err != nil {
		log.Printf("[Push WARN] Gagal mencari perangkat Android dalam radius %.0f km: %v", radiusKm, err)
		return BroadcastResult{
			RadiusKm: radiusKm,
		}
	}

	result := BroadcastResult{
		TargetCount: len(targets),
		RadiusKm:    radiusKm,
	}
	if len(targets) == 0 {
		return result
	}

	safeCover := sanitizeCoverImage(ev.CoverImage)

	if ctx == nil {
		ctx = context.Background()
	}
	sendCtx, cancel := context.WithTimeout(ctx, broadcastTimeout)
	defer cancel()

	var (
		mu          sync.Mutex
		wg          sync.WaitGroup
		staleSet    = make(map[string]struct{})
		staleTokens = make([]string, 0)
	)
	sem := make(chan struct{}, maxBroadcastConcurrency)

	for _, target := range targets {
		target := target
		wg.Add(1)
		sem <- struct{}{}
		go func() {
			defer wg.Done()
			defer func() { <-sem }()

			data := map[string]string{
				"type":           "new_destination",
				"destination_id": destID,
				"city_regency":   city,
				"distance_km":    fmt.Sprintf("%.2f", target.DistanceKm),
			}
			if safeCover != "" {
				data["cover_image"] = safeCover
			}

			sendErr := s.sender.Send(sendCtx, PushMessage{
				Token: target.FCMToken,
				Title: title,
				Body:  body,
				Data:  data,
			})

			mu.Lock()
			defer mu.Unlock()
			if sendErr == nil {
				result.SentCount++
				return
			}
			result.FailedCount++
			if errors.Is(sendErr, ErrUnregisteredToken) {
				if _, seen := staleSet[target.FCMToken]; !seen {
					staleSet[target.FCMToken] = struct{}{}
					staleTokens = append(staleTokens, target.FCMToken)
				}
				return
			}
			log.Printf("[Push WARN] Gagal mengirim push ke device %s: %v", target.DeviceID, sendErr)
		}()
	}
	wg.Wait()

	if len(staleTokens) > 0 {
		if err := s.repo.DisableTokens(staleTokens); err != nil {
			log.Printf("[Push WARN] Gagal menonaktifkan %d token FCM kedaluwarsa: %v", len(staleTokens), err)
		} else {
			result.DisabledCount = len(staleTokens)
		}
	}

	return result
}

func (s *service) ListRadiusBroadcasts(lat, lng float64, hasGPS bool) []RadiusNotificationRecord {
	return s.ListRadiusBroadcastsWithRadius(lat, lng, hasGPS, 0)
}

func (s *service) ListRadiusBroadcastsWithRadius(lat, lng float64, hasGPS bool, overrideRadiusKm float64) []RadiusNotificationRecord {
	effectiveRadius := s.GetDiscoveryRadiusKm()
	if overrideRadiusKm > 0 && !math.IsNaN(overrideRadiusKm) && !math.IsInf(overrideRadiusKm, 0) {
		effectiveRadius = clampRadiusKm(overrideRadiusKm)
	}
	records, err := s.repo.ListRadiusBroadcasts(lat, lng, hasGPS, effectiveRadius)
	if err != nil {
		log.Printf("[Push WARN] Gagal mengambil daftar radius broadcast: %v", err)
		return []RadiusNotificationRecord{}
	}
	if records == nil {
		return []RadiusNotificationRecord{}
	}
	return records
}

func (s *service) NotifySubmissionStatus(ctx context.Context, ev SubmissionStatusEvent) error {
	userID := strings.TrimSpace(ev.UserID)
	if userID == "" {
		return nil
	}

	destName := strings.TrimSpace(ev.DestinationName)
	if destName == "" {
		destName = "Destinasi Usulanmu"
	}

	status := strings.ToLower(strings.TrimSpace(ev.Status))
	notes := strings.TrimSpace(ev.AdminNotes)

	var title, message string
	switch status {
	case "verified":
		title = fmt.Sprintf("Usulan Destinasi Disetujui: %s", destName)
		message = fmt.Sprintf("Selamat! Usulan destinasi %s telah diverifikasi dan kini tampil di direktori WISGO.", destName)
	case "rejected":
		title = fmt.Sprintf("Usulan Destinasi Ditolak: %s", destName)
		if notes != "" {
			message = fmt.Sprintf("Usulan destinasi %s belum dapat disetujui. Catatan admin: %s", destName, notes)
		} else {
			message = fmt.Sprintf("Usulan destinasi %s belum dapat disetujui oleh tim kurasi WISGO.", destName)
		}
	default:
		return nil
	}

	return s.repo.RecordUserNotification(userID, "HIDDEN_GEM_STATUS", title, message, strings.TrimSpace(ev.DestinationID))
}

func (s *service) NotifyCertificateIssued(ctx context.Context, ev CertificateIssuedEvent) error {
	userID := strings.TrimSpace(ev.UserID)
	if userID == "" {
		return nil
	}
	levelName := strings.TrimSpace(ev.LevelName)
	if levelName == "" {
		levelName = "Wanderer"
	}
	title := fmt.Sprintf("Sertifikat Gubernur Terbit • Tier 5 (%s)", levelName)
	message := fmt.Sprintf(
		"Selamat! Anda mencapai Tier 5 (%s) dengan %d XP. Sertifikat Gubernur resmi (%s) telah diterbitkan otomatis di Paspor Digital Anda.",
		levelName,
		ev.TotalXP,
		strings.TrimSpace(ev.CertificateID),
	)
	return s.repo.RecordUserNotification(userID, "CERTIFICATE_ISSUED", title, message, strings.TrimSpace(ev.CertificateID))
}
