package gamification

import (
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// CheckInRequest payload check-in validasi Anti-Fake GPS (radius dinamis per destinasi)
type CheckInRequest struct {
	UserID         string  `json:"user_id"`
	DestinationID  string  `json:"destination_id"`
	QRPlacardCode  string  `json:"qr_placard_code,omitempty"`
	Latitude       float64 `json:"latitude"`
	Longitude      float64 `json:"longitude"`
	UserLatitude   float64 `json:"user_latitude,omitempty"`
	UserLongitude  float64 `json:"user_longitude,omitempty"`
	AccuracyMeters float64 `json:"accuracy_meters,omitempty"`
}

// CheckInResponse rincian hasil check-in dan perolehan lencana ikonik
type CheckInResponse struct {
	DestinationID    string    `json:"destination_id"`
	DestinationName  string    `json:"destination_name"`
	DistanceMeters   float64   `json:"distance_meters"`
	IsWithinRadius   bool      `json:"is_within_radius"`
	AlreadyCheckedIn bool      `json:"already_checked_in"`
	XPEarned         int       `json:"xp_earned"`
	PointsEarned     int       `json:"points_earned"`
	CheckedInAt      time.Time `json:"checked_in_at"`
	BadgeEarned      string    `json:"badge_earned"`
	TotalStamps      int       `json:"total_stamps"`
	MaxStamps        int       `json:"max_stamps"`
}

// AdminIconicSpotInput payload tiap destinasi ikonik pilihan Admin Dispar
type AdminIconicSpotInput struct {
	DestinationID string `json:"destination_id" binding:"required"`
	BadgeName     string `json:"badge_name"`
	SortOrder     int    `json:"sort_order"`
	XPReward      *int   `json:"xp_reward,omitempty"`
}

// UpdateIconicSpotsRequest payload PUT /api/v1/gamification/admin/iconic-spots
type UpdateIconicSpotsRequest struct {
	UpdatedBy string                 `json:"updated_by"`
	Spots     []AdminIconicSpotInput `json:"spots" binding:"required"`
}

// PassportSummaryResponse rekap stempel paspor digital wisatawan (10 titik ikonik Minang)
type PassportSummaryResponse struct {
	UserID                   string                  `json:"user_id"`
	TotalStamps              int                     `json:"total_stamps"`
	RequiredStamps           int                     `json:"required_stamps"`
	CompletionPercentage     float64                 `json:"completion_percentage"`
	IsEligibleForCertificate bool                    `json:"is_eligible_for_certificate"`
	TotalXP                  int                     `json:"total_xp"`
	TotalPoints              int                     `json:"total_points"`
	ApprovedChallengeXP      int                     `json:"approved_challenge_xp"`
	ManualBonusXP            int                     `json:"manual_bonus_xp"`
	CurrentLevel             int                     `json:"current_level"`
	LevelName                string                  `json:"level_name"`
	Tier5MinXP               int                     `json:"tier5_min_xp"`
	XPToTier5                int                     `json:"xp_to_tier5"`
	CertificateIssued        bool                    `json:"certificate_issued"`
	Certificate              *CertificateResponse    `json:"certificate,omitempty"`
	Levels                   []AdventurerLevelItem   `json:"levels"`
	Spots                    []models.IconicSpotItem `json:"spots"`
}

// CertificateRequest permintaan penerbitan sertifikat digital resmi gubernur
type CertificateRequest struct {
	UserID   string `json:"user_id"`
	FullName string `json:"full_name"`
}

// CertificateResponse sertifikat digital resmi bertanda tangan Gubernur Sumatera Barat
type CertificateResponse struct {
	CertificateID     string    `json:"certificate_id"`
	RecipientName     string    `json:"recipient_name"`
	IssuedAt          time.Time `json:"issued_at"`
	TotalSpotsVisited int       `json:"total_spots_visited"`
	SignatoryTitle    string    `json:"signatory_title"`
	SignatoryName     string    `json:"signatory_name"`
	VerificationURL   string    `json:"verification_url"`
	QRCodeURL         string    `json:"qr_code_url"`
	PDFDownloadURL    string    `json:"pdf_download_url"`
}

// LeaderboardEntry entri papan peringkat penjelajah Paspor Digital dari database
type LeaderboardEntry struct {
	Rank           int       `json:"rank"`
	UserID         string    `json:"user_id"`
	FullName       string    `json:"full_name"`
	TotalStamps    int       `json:"total_stamps"`
	RequiredStamps int       `json:"required_stamps"`
	GeodePoints    int       `json:"geode_points"`
	Tier           string    `json:"tier"`
	LastCheckInAt  time.Time `json:"last_checkin_at"`
}

const (
	ClaimStatusInProgress = "DALAM_PROGRES"
	ClaimStatusReady      = "SIAP_KLAIM"
	ClaimStatusDelivered  = "HADIAH_TERKIRIM"
)

// ChallengeItem entitas misi tantangan resmi Paspor Digital Sumbar
type ChallengeItem struct {
	ID                     string     `json:"id"`
	CreatedByAdminID       string     `json:"created_by_admin_id"`
	Title                  string     `json:"title"`
	CheckinTagline         string     `json:"checkin_tagline"`
	Category               string     `json:"category"`
	Description            string     `json:"description"`
	TargetDestinationCount int        `json:"target_destination_count"`
	TargetDestinationIDs   []string   `json:"target_destination_ids"`
	TargetDestinations     []string   `json:"target_destinations"`
	RewardTitle            string     `json:"reward_title"`
	RewardType             string     `json:"reward_type"`
	RewardPoints           int        `json:"reward_points"`
	DurationDays           int        `json:"duration_days"`
	ParticipantCount       int        `json:"participant_count"`
	CompletedCount         int        `json:"completed_count"`
	IsActive               bool       `json:"is_active"`
	CreatedAt              time.Time  `json:"created_at"`
	ExpiresAt              *time.Time `json:"expires_at,omitempty"`
}

// UserChallengeView tantangan aktif beserta progres dinamis dan status klaim wisatawan
type UserChallengeView struct {
	ChallengeItem
	ProgressCount         int        `json:"progress_count"`
	MatchedDestinationIDs []string   `json:"matched_destination_ids"`
	ClaimStatus           string     `json:"claim_status"`
	CertificateCode       string     `json:"certificate_code,omitempty"`
	CertificateURL        string     `json:"certificate_url,omitempty"`
	RewardNotes           string     `json:"reward_notes,omitempty"`
	ClaimedAt             *time.Time `json:"claimed_at,omitempty"`
	ApprovedAt            *time.Time `json:"approved_at,omitempty"`
}

// UpsertChallengeRequest payload POST/PUT /api/v1/gamification/admin/challenges
type UpsertChallengeRequest struct {
	Title                  string   `json:"title"`
	CheckinTagline         string   `json:"checkin_tagline"`
	Category               string   `json:"category"`
	Description            string   `json:"description"`
	TargetDestinationCount int      `json:"target_destination_count"`
	TargetDestinationIDs   []string `json:"target_destination_ids"`
	TargetDestinations     []string `json:"target_destinations"`
	RewardTitle            string   `json:"reward_title"`
	RewardType             string   `json:"reward_type"`
	RewardPoints           int      `json:"reward_points"`
	DurationDays           int      `json:"duration_days"`
	IsActive               *bool    `json:"is_active,omitempty"`
}

// ClaimChallengeRequest payload POST /api/v1/gamification/challenges/:id/claim
type ClaimChallengeRequest struct {
	UserID string `json:"user_id"`
}

// UserChallengeRewardItem data klaim & penerbitan hadiah tantangan wisatawan
type UserChallengeRewardItem struct {
	ID                     string     `json:"id"`
	ChallengeID            string     `json:"challenge_id"`
	ChallengeTitle         string     `json:"challenge_title"`
	UserID                 string     `json:"user_id"`
	TouristName            string     `json:"tourist_name"`
	TouristPhone           string     `json:"tourist_phone"`
	ProgressCount          int        `json:"progress_count"`
	TargetDestinationCount int        `json:"target_destination_count"`
	Status                 string     `json:"status"`
	JenisReward            string     `json:"jenis_reward"`
	Reward                 string     `json:"reward"`
	CertificateCode        string     `json:"certificate_code,omitempty"`
	CertificateURL         string     `json:"certificate_url,omitempty"`
	CompletedAt            *time.Time `json:"completed_at,omitempty"`
	ClaimedAt              *time.Time `json:"claimed_at,omitempty"`
	ApprovedAt             *time.Time `json:"approved_at,omitempty"`
	RewardNotes            string     `json:"reward_notes,omitempty"`
}

// ApproveClaimRequest payload PUT /api/v1/gamification/admin/challenge-claims/:id/approve
type ApproveClaimRequest struct {
	RewardNotes string `json:"reward_notes"`
}

// AdventurerLevelItem konfigurasi 5 tingkatan level petualang WISGO (Tab 2)
type AdventurerLevelItem struct {
	Level           int    `json:"level"`
	Name            string `json:"name"`
	Title           string `json:"title"`
	MinTrips        int    `json:"min_trips"`
	MinCheckpoints  int    `json:"min_checkpoints"`
	MinXP           int    `json:"min_xp"`
	MaxXP           int    `json:"max_xp"`
	BadgeIcon       string `json:"badge_icon"`
	BadgeColor      string `json:"badge_color"`
	PerkDescription string `json:"perk_description"`
}

// UpdateAdventurerLevelRequest payload PUT /api/v1/gamification/admin/levels/:level
type UpdateAdventurerLevelRequest struct {
	Name            string `json:"name"`
	Title           string `json:"title"`
	MinTrips        int    `json:"min_trips"`
	MinCheckpoints  int    `json:"min_checkpoints"`
	MinXP           int    `json:"min_xp"`
	MaxXP           int    `json:"max_xp"`
	BadgeIcon       string `json:"badge_icon"`
	BadgeColor      string `json:"badge_color"`
	PerkDescription string `json:"perk_description"`
}

// JejakHistoryItem entri riwayat aktivitas Jejak WISGO wisatawan (GPS, Challenge, Verifikasi Admin)
type JejakHistoryItem struct {
	ID              string `json:"id"`
	Date            string `json:"date"`
	DestinationID   string `json:"destination_id,omitempty"`
	DestinationName string `json:"destination_name"`
	CityRegency     string `json:"city_regency,omitempty"`
	Source          string `json:"source"`
	StampNumber     int    `json:"stamp_number"`
	XPEarned        int    `json:"xp_earned"`
	BadgeTitle      string `json:"badge_title,omitempty"`
	Notes           string `json:"notes,omitempty"`
	Status          string `json:"status"`
}

// AdminUserProfileItem profil agregat Jejak WISGO wisatawan untuk Tab 3 Admin
type AdminUserProfileItem struct {
	ID                string             `json:"id"`
	UserID            string             `json:"user_id"`
	FullName          string             `json:"full_name"`
	Email             string             `json:"email"`
	PhoneNumber       string             `json:"phone_number"`
	CurrentLevel      int                `json:"current_level"`
	LevelName         string             `json:"level_name"`
	VisitedCount      int                `json:"visited_count"`
	TotalTrips        int                `json:"total_trips"`
	TotalCheckpoints  int                `json:"total_checkpoints"`
	TotalXP           int                `json:"total_xp"`
	LastActiveAt      string             `json:"last_active_at"`
	ExperienceHistory []JejakHistoryItem `json:"experience_history"`
}

// VerifyUserXPRequest payload POST /api/v1/gamification/admin/profiles/:userId/verify-xp
type VerifyUserXPRequest struct {
	DestinationID   string `json:"destination_id"`
	DestinationName string `json:"destination_name"`
	XPDelta         int    `json:"xp_delta"`
	BadgeTitle      string `json:"badge_title"`
	Notes           string `json:"notes"`
}

// PostingShareTemplateItem konfigurasi stiker/kartu berbagi Jejak WISGO (Tab 4)
type PostingShareTemplateItem struct {
	ID                   string `json:"id"`
	TemplateName         string `json:"template_name"`
	WatermarkText        string `json:"watermark_text"`
	QRDownloadURL        string `json:"qr_download_url"`
	QRImageURL           string `json:"qr_image_url"`
	BackgroundBannerURL  string `json:"background_banner_url"`
	BadgePlaceholderText string `json:"badge_placeholder_text"`
	PreviewMode          string `json:"preview_mode"`
}

// UpdateShareTemplateRequest payload PUT /api/v1/gamification/admin/share-templates/:id
type UpdateShareTemplateRequest struct {
	TemplateName         string `json:"template_name"`
	WatermarkText        string `json:"watermark_text"`
	QRDownloadURL        string `json:"qr_download_url"`
	BackgroundBannerURL  string `json:"background_banner_url"`
	BadgePlaceholderText string `json:"badge_placeholder_text"`
}

// GamificationTripSummary ringkasan capaian Jejak WISGO wisatawan (sinkron dengan JejakWisgoSummary Mobile)
type GamificationTripSummary struct {
	VisitedCount      int    `json:"visited_count"`
	TotalDestinations int    `json:"total_destinations"`
	Level             int    `json:"level"`
	LevelTitle        string `json:"level_title"`
	TotalXP           int    `json:"total_xp"`
}

// GamificationTripItem satu entri riwayat kunjungan Jejak WISGO (sinkron dengan TravelExperience.fromJson Mobile)
type GamificationTripItem struct {
	ID              string `json:"id"`
	DestinationID   string `json:"destination_id"`
	DestinationName string `json:"destination_name"`
	CityRegency     string `json:"city_regency"`
	Category        string `json:"category"`
	VisitedAt       string `json:"visited_at"`
	CoverImage      string `json:"cover_image"`
	Source          string `json:"source"`
	OpenTripID      string `json:"open_trip_id,omitempty"`
	StoryNotes      string `json:"story_notes"`
	BadgeTitle      string `json:"badge_title"`
	XPEarned        int    `json:"xp_earned"`
}

// GamificationTripsResponse respons GET /api/v1/gamification/trips
type GamificationTripsResponse struct {
	UserID  string                  `json:"user_id"`
	Summary GamificationTripSummary `json:"summary"`
	Trips   []GamificationTripItem  `json:"trips"`
}
