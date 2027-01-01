package push

import "time"

// DeviceToken merepresentasikan entri registrasi token FCM perangkat (guest maupun user login)
type DeviceToken struct {
	ID                   string    `json:"id"`
	DeviceID             string    `json:"device_id"`
	UserID               string    `json:"user_id,omitempty"`
	FCMToken             string    `json:"fcm_token"`
	Platform             string    `json:"platform"`
	LastLat              *float64  `json:"last_lat,omitempty"`
	LastLng              *float64  `json:"last_lng,omitempty"`
	NotificationsEnabled bool      `json:"notifications_enabled"`
	LastSeenAt           time.Time `json:"last_seen_at"`
	UpdatedAt            time.Time `json:"updated_at"`
}

// DeviceTarget merepresentasikan perangkat Android aktif yang masuk dalam radius pengiriman push
type DeviceTarget struct {
	DeviceID   string  `json:"device_id"`
	UserID     string  `json:"user_id,omitempty"`
	FCMToken   string  `json:"fcm_token"`
	Platform   string  `json:"platform"`
	DistanceKm float64 `json:"distance_km"`
}

// RegisterDeviceRequest payload POST /api/v1/devices/register
type RegisterDeviceRequest struct {
	DeviceID             string   `json:"device_id"`
	FCMToken             string   `json:"fcm_token"`
	Platform             string   `json:"platform"`
	Latitude             *float64 `json:"latitude,omitempty"`
	Longitude            *float64 `json:"longitude,omitempty"`
	NotificationsEnabled *bool    `json:"notifications_enabled,omitempty"`
}

// RadiusNotificationRecord entri riwayat broadcast notifikasi berbasis radius di tabel notifikasi
type RadiusNotificationRecord struct {
	ID               string    `json:"id"`
	NotificationType string    `json:"notification_type"`
	Title            string    `json:"title"`
	Message          string    `json:"message"`
	ReferenceID      string    `json:"reference_id,omitempty"`
	TargetScope      string    `json:"target_scope"`
	TargetLat        float64   `json:"target_lat"`
	TargetLng        float64   `json:"target_lng"`
	RadiusKm         float64   `json:"radius_km"`
	DistanceKm       float64   `json:"distance_km,omitempty"`
	CreatedAt        time.Time `json:"created_at"`
}

// PushMessage payload pengiriman notifikasi ke FCM HTTP v1
type PushMessage struct {
	Token string            `json:"token"`
	Title string            `json:"title"`
	Body  string            `json:"body"`
	Data  map[string]string `json:"data,omitempty"`
}

// NewDestinationEvent metadata destinasi baru yang akan disiarkan ke perangkat dalam radius
type NewDestinationEvent struct {
	DestinationID string  `json:"destination_id"`
	Name          string  `json:"name"`
	CityRegency   string  `json:"city_regency"`
	CoverImage    string  `json:"cover_image,omitempty"`
	Latitude      float64 `json:"latitude"`
	Longitude     float64 `json:"longitude"`
	RadiusKm      float64 `json:"radius_km"`
}

// BroadcastResult ringkasan hasil broadcast notifikasi push berbasis radius
type BroadcastResult struct {
	TargetCount   int     `json:"target_count"`
	SentCount     int     `json:"sent_count"`
	FailedCount   int     `json:"failed_count"`
	DisabledCount int     `json:"disabled_count"`
	Skipped       bool    `json:"skipped"`
	RadiusKm      float64 `json:"radius_km"`
}

// SubmissionStatusEvent metadata perubahan status usulan destinasi kontributor
type SubmissionStatusEvent struct {
	UserID          string `json:"user_id"`
	DestinationID   string `json:"destination_id"`
	DestinationName string `json:"destination_name"`
	Status          string `json:"status"`
	AdminNotes      string `json:"admin_notes,omitempty"`
}

// CertificateIssuedEvent metadata penerbitan otomatis Sertifikat Gubernur Tier 5
type CertificateIssuedEvent struct {
	UserID        string `json:"user_id"`
	CertificateID string `json:"certificate_id"`
	RecipientName string `json:"recipient_name"`
	LevelName     string `json:"level_name"`
	TotalXP       int    `json:"total_xp"`
}

// UserNotificationRecord entri notifikasi personal pengguna pada tabel notifikasi
type UserNotificationRecord struct {
	ID               string    `json:"id"`
	UserID           string    `json:"user_id"`
	NotificationType string    `json:"notification_type"`
	Title            string    `json:"title"`
	Message          string    `json:"message"`
	ReferenceID      string    `json:"reference_id,omitempty"`
	TargetScope      string    `json:"target_scope"`
	IsRead           bool      `json:"is_read"`
	CreatedAt        time.Time `json:"created_at"`
}
