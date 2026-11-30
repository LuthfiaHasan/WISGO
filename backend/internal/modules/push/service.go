package push

import (
	"context"
	"errors"
	"fmt"
	"strings"
)

// ErrInvalidDevicePayload menandakan payload registrasi perangkat tidak valid (HTTP 400)
var ErrInvalidDevicePayload = errors.New("payload registrasi perangkat tidak valid")

// PushSender antarmuka pengirim notifikasi push (diimplementasikan oleh FCM HTTP v1 sender di Task 2)
type PushSender interface {
	Send(ctx context.Context, msg PushMessage) error
	IsConfigured() bool
}

// Service antarmuka logika bisnis modul push notifications
type Service interface {
	RegisterDevice(req RegisterDeviceRequest, userID string) (DeviceToken, error)
}

type service struct {
	repo            Repository
	sender          PushSender
	defaultRadiusKm float64
}

func clampRadiusKm(radiusKm float64) float64 {
	if radiusKm <= 0 {
		return 200.0
	}
	if radiusKm < 10.0 {
		return 10.0
	}
	if radiusKm > 500.0 {
		return 500.0
	}
	return radiusKm
}

// NewService membuat instance Service modul push dengan default radius ter-clamp (10..500 km)
func NewService(repo Repository, sender PushSender, defaultRadiusKm float64) Service {
	return &service{
		repo:            repo,
		sender:          sender,
		defaultRadiusKm: clampRadiusKm(defaultRadiusKm),
	}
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
