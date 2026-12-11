package community

import (
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// CreateCommunityPlaceRequest payload kontribusi tempat baru komunitas
type CreateCommunityPlaceRequest struct {
	UserID      string  `json:"user_id"`
	Name        string  `json:"name" binding:"required"`
	Category    string  `json:"category"`
	CityRegency string  `json:"city_regency"`
	Description string  `json:"description"`
	Latitude    float64 `json:"latitude"`
	Longitude   float64 `json:"longitude"`
	TipsMenjaga string  `json:"tips_menjaga" binding:"required"` // Wajib untuk kelestarian alam hidden gem
	IsSensitive bool    `json:"is_sensitive"`                   // Proteksi koordinat radius perkiraan
}

// CreateCommunityPlaceResponse respon pengajuan tempat baru komunitas
type CreateCommunityPlaceResponse struct {
	Place          models.CommunityPlace `json:"place"`
	MaskingApplied bool                  `json:"masking_applied"`
	Note           string                `json:"note,omitempty"`
}

// CreateSharedTripRequest payload postingan cari barengan sewa armada / trip
type CreateSharedTripRequest struct {
	UserID              string                   `json:"user_id"`
	Title               string                   `json:"title" binding:"required"`
	DestinationID       string                   `json:"destination_id"`
	Category            string                   `json:"category"`
	DestinationRoute    string                   `json:"destination_route"`
	DepartureDate       string                   `json:"departure_date"`
	AvailableSeats      int                      `json:"available_seats"`
	CostPerPerson       float64                  `json:"cost_per_person"`
	ContactWA           string                   `json:"contact_wa"`
	MeetingPointName    string                   `json:"meeting_point_name"`
	MeetingPointAddress string                   `json:"meeting_point_address"`
	MeetingPointLat     float64                  `json:"meeting_point_lat"`
	MeetingPointLng     float64                  `json:"meeting_point_lng"`
	GoogleMapsURL       string                   `json:"google_maps_url"`
	Duration            string                   `json:"duration"`
	DifficultyLevel     string                   `json:"difficulty_level"`
	CoverURL            string                   `json:"cover_url"`
	Includes            []string                 `json:"includes"`
	Excludes            []string                 `json:"excludes"`
	OfflineRules        []models.OfflineTripRule `json:"offline_rules"`
	HostName            string                   `json:"host_name"`
	HostSocialMedia     string                   `json:"host_social_media"`
	HostExperience      string                   `json:"host_experience"`
	HostLicenseNumber   string                   `json:"host_license_number"`
	KTPPhotoURL         string                   `json:"ktp_photo_url"`
	LicensePhotoURL     string                   `json:"license_photo_url"`
}

// VerifyOpenTripRequest payload moderasi Admin (POST /api/v1/admin/community/shared-trips/:id/verify)
type VerifyOpenTripRequest struct {
	Action          string `json:"action"`           // "approve" | "reject"
	RejectionReason string `json:"rejection_reason"` // Wajib saat action == "reject"
	AdminID         string `json:"admin_id"`
}

// AdminOpenTripModerationItem item daftar moderasi Open Trip + dokumen KYC Host + ringkasan escrow/peserta khusus Admin RBAC
type AdminOpenTripModerationItem struct {
	Trip            models.SharedTrip            `json:"trip"`
	KYC             *models.OpenTripOrganizerKYC `json:"kyc,omitempty"`
	EscrowAmountIDR float64                      `json:"escrow_amount_idr"`
	EscrowStatus    string                       `json:"escrow_status"`
	Participants    []models.OpenTripParticipant `json:"participants"`
}

// AdminOpenTripPaymentItem item rekap transaksi pembayaran Open Trip untuk dashboard Web Admin
type AdminOpenTripPaymentItem struct {
	models.OpenTripPayment
	TripTitle        string `json:"trip_title"`
	DestinationRoute string `json:"destination_route"`
}

// UploadKYCDocumentResponse respon upload file KTP/Lisensi Host (Supabase Storage / Private Disk)
type UploadKYCDocumentResponse struct {
	URL        string `json:"url"`
	DocType    string `json:"doc_type"` // "ktp" | "license"
	Storage    string `json:"storage"`  // "supabase" | "local_private"
	UploadedAt string `json:"uploaded_at"`
}

// DeleteSharedTripRequest payload penghapusan Open Trip oleh Host
type DeleteSharedTripRequest struct {
	UserID string `json:"user_id"`
}

// UpdateSharedTripRequest payload pembaruan Open Trip oleh Host (PUT /api/v1/community/shared-trips/:id)
type UpdateSharedTripRequest struct {
	UserID              string    `json:"user_id"`
	Title               string    `json:"title"`
	DestinationID       string    `json:"destination_id"`
	Category            string    `json:"category"`
	DestinationRoute    string    `json:"destination_route"`
	DepartureDate       string    `json:"departure_date"`
	AvailableSeats      *int      `json:"available_seats"`
	CostPerPerson       *float64  `json:"cost_per_person"`
	ContactWA           string    `json:"contact_wa"`
	MeetingPointName    *string   `json:"meeting_point_name"`
	MeetingPointAddress *string   `json:"meeting_point_address"`
	MeetingPointLat     *float64  `json:"meeting_point_lat"`
	MeetingPointLng     *float64  `json:"meeting_point_lng"`
	GoogleMapsURL       *string   `json:"google_maps_url"`
	Duration            *string   `json:"duration"`
	DifficultyLevel     *string   `json:"difficulty_level"`
	CoverURL            *string   `json:"cover_url"`
	Includes            *[]string `json:"includes"`
	Excludes            *[]string `json:"excludes"`
}

// SharedTripDetailResponse payload respon GET /api/v1/community/shared-trips/:id
type SharedTripDetailResponse struct {
	Trip              models.SharedTrip            `json:"trip"`
	Participants      []models.OpenTripParticipant `json:"participants"`
	TotalParticipants int                          `json:"total_participants"`
}

// RundownItemInput item payload saat Host mengganti/menyimpan rundown resmi Open Trip
type RundownItemInput struct {
	ID       string `json:"id"`
	Time     string `json:"time"`
	Activity string `json:"activity"`
	Location string `json:"location"`
	Notes    string `json:"notes"`
	Status   string `json:"status"`
}

// UpdateRundownRequest payload pembaruan rundown resmi Open Trip (Khusus Host)
type UpdateRundownRequest struct {
	UserID  string             `json:"user_id"`
	Rundown []RundownItemInput `json:"rundown"`
}

// CreateRundownProposalRequest payload pengajuan usulan rundown oleh peserta terdaftar
type CreateRundownProposalRequest struct {
	UserID       string `json:"user_id"`
	ProposerName string `json:"proposer_name"`
	Time         string `json:"time"`
	Activity     string `json:"activity"`
	Location     string `json:"location"`
	Notes        string `json:"notes"`
}

// ReviewRundownProposalRequest payload review (approve/reject) usulan rundown oleh Host
type ReviewRundownProposalRequest struct {
	UserID string `json:"user_id"`
	Action string `json:"action"` // "approve" | "reject"
}

// SharedTripRundownResponse payload respon GET /api/v1/community/shared-trips/:id/rundown
type SharedTripRundownResponse struct {
	TripID       string                           `json:"trip_id"`
	HostUserID   string                           `json:"host_user_id"`
	Rundown      []models.OpenTripRundown         `json:"rundown"`
	Proposals    []models.OpenTripRundownProposal `json:"proposals"`
	Participants []models.OpenTripParticipant     `json:"participants"`
}

// ReadinessItemInput item payload saat Host menyimpan daftar Kesiapan Trip
type ReadinessItemInput struct {
	ID          string `json:"id"`
	Title       string `json:"title"`
	Description string `json:"description"`
	CategoryID  string `json:"category_id,omitempty"`
	Category    string `json:"category"`
	IsDone      bool   `json:"is_done"`
}

// UpdateReadinessRequest payload pembaruan Kesiapan Trip (Khusus Host)
type UpdateReadinessRequest struct {
	UserID string               `json:"user_id"`
	Items  []ReadinessItemInput `json:"items"`
}

// ReadinessSummary ringkasan progres Kesiapan Trip
type ReadinessSummary struct {
	DoneCount  int `json:"done_count"`
	TotalCount int `json:"total_count"`
	Percent    int `json:"percent"`
}

// SharedTripReadinessResponse payload respon GET/PUT /api/v1/community/shared-trips/:id/readiness
type SharedTripReadinessResponse struct {
	TripID     string                         `json:"trip_id"`
	HostUserID string                         `json:"host_user_id"`
	Readiness  []models.OpenTripReadinessItem `json:"readiness"`
	Summary    ReadinessSummary               `json:"summary"`
}

// PackingItemInput item payload saat Host menyimpan daftar Barang Bawaan Open Trip
type PackingItemInput struct {
	ID         string `json:"id"`
	SortOrder  int    `json:"sort_order,omitempty"`
	ItemName   string `json:"item_name"`
	CategoryID string `json:"category_id,omitempty"`
	Category   string `json:"category"`
	Notes      string `json:"notes"`
	IsRequired *bool  `json:"is_required"`
}

// UpdatePackingListRequest payload pembaruan daftar Barang Bawaan (Khusus Host)
type UpdatePackingListRequest struct {
	UserID string             `json:"user_id"`
	Items  []PackingItemInput `json:"items"`
}

// TogglePackingCheckRequest payload centang barang bawaan oleh Peserta Terdaftar
type TogglePackingCheckRequest struct {
	UserID   string `json:"user_id"`
	ItemID   string `json:"item_id"`
	IsPacked bool   `json:"is_packed"`
}

// ConfirmPackingRequest payload konfirmasi kelengkapan barang bawaan oleh Peserta Terdaftar
type ConfirmPackingRequest struct {
	UserID         string `json:"user_id"`
	FullName       string `json:"full_name"`
	DisclaimerText string `json:"disclaimer_text"`
}

// ParticipantPackingSummary ringkasan kepatuhan barang bawaan per peserta (khusus tampilan Host)
type ParticipantPackingSummary struct {
	UserID          string     `json:"user_id"`
	FullName        string     `json:"full_name"`
	CheckedRequired int        `json:"checked_required"`
	TotalRequired   int        `json:"total_required"`
	CheckedOptional int        `json:"checked_optional"`
	TotalOptional   int        `json:"total_optional"`
	Status          string     `json:"status"` // CONFIRMED | NEEDS_RECONFIRM | BELUM_LENGKAP
	ConfirmedAt     *time.Time `json:"confirmed_at,omitempty"`
}

// SharedTripPackingResponse payload respon GET /api/v1/community/shared-trips/:id/packing
type SharedTripPackingResponse struct {
	TripID               string                              `json:"trip_id"`
	HostUserID           string                              `json:"host_user_id"`
	Items                []models.OpenTripPackingItem        `json:"items"`
	MyChecks             []models.OpenTripPackingCheck       `json:"my_checks"`
	MyConfirmation       *models.OpenTripPackingConfirmation `json:"my_confirmation"`
	ParticipantSummaries []ParticipantPackingSummary         `json:"participant_summaries,omitempty"`
}

// CreateCommunityCategoryRequest payload Admin membuat kategori baru BE-2 (trip_readiness | trip_packing)
type CreateCommunityCategoryRequest struct {
	ModuleType  string `json:"module_type"`
	Name        string `json:"name"`
	Slug        string `json:"slug"`
	Description string `json:"description"`
	ColorHex    string `json:"color_hex"`
	SortOrder   int    `json:"sort_order"`
}

// UpdateCommunityCategoryRequest payload Admin memperbarui atau mengaktifkan kembali kategori BE-2
type UpdateCommunityCategoryRequest struct {
	Name        string `json:"name"`
	Slug        string `json:"slug"`
	Description string `json:"description"`
	ColorHex    string `json:"color_hex"`
	SortOrder   *int   `json:"sort_order"`
	IsActive    *bool  `json:"is_active"`
}

// CreateOpenTripPaymentRequest payload checkout pembayaran Open Trip (POST /api/v1/community/shared-trips/:id/payments)
type CreateOpenTripPaymentRequest struct {
	UserID           string `json:"user_id"`
	FullName         string `json:"full_name"`
	PhoneNumber      string `json:"phone_number"`
	EmergencyContact string `json:"emergency_contact"`
	SpecialNotes     string `json:"special_notes"`
	Seats            *int   `json:"seats"`
	PaymentMethod    string `json:"payment_method"`
}

// ConfirmOpenTripPaymentRequest payload konfirmasi pembayaran simulasi -> ESCROW_LOCKED
type ConfirmOpenTripPaymentRequest struct {
	UserID string `json:"user_id"`
}

// RedeemOpenTripEscrowRequest payload validasi E-Ticket QR & pencairan Escrow oleh Host -> RELEASED
type RedeemOpenTripEscrowRequest struct {
	UserID       string `json:"user_id"`
	QRTicketCode string `json:"qr_ticket_code"`
}

// RefundOpenTripPaymentRequest payload pembatalan & refund pembayaran Open Trip -> REFUNDED
type RefundOpenTripPaymentRequest struct {
	UserID string `json:"user_id"`
	Reason string `json:"reason"`
}

// SubmitHostArrivalRequest payload laporan lokasi GPS kedatangan Host (POST /api/v1/community/shared-trips/:id/host-arrival)
type SubmitHostArrivalRequest struct {
	UserID    string   `json:"user_id"`
	Latitude  *float64 `json:"latitude"`
	Longitude *float64 `json:"longitude"`
	Notes     string   `json:"notes"`
	PhotoURL  string   `json:"photo_url"`
}

// SubmitHostArrivalResponse respon setelah Host melaporkan kedatangan di lokasi
type SubmitHostArrivalResponse struct {
	ArrivalReport   *models.OpenTripArrivalReport `json:"arrival_report"`
	TargetLatitude  float64                       `json:"target_latitude"`
	TargetLongitude float64                       `json:"target_longitude"`
}

// ConfirmHostArrivalRequest payload konfirmasi kehadiran Host oleh peserta ESCROW_LOCKED (POST /api/v1/community/shared-trips/:id/confirm-host-arrival)
type ConfirmHostArrivalRequest struct {
	UserID   string `json:"user_id"`
	FullName string `json:"full_name"`
}

// ConfirmHostArrivalResponse respon pencairan 100% dana Escrow setelah konfirmasi peserta
type ConfirmHostArrivalResponse struct {
	ArrivalReport  *models.OpenTripArrivalReport `json:"arrival_report"`
	ReleasedCount  int                           `json:"released_count"`
	ReleasedAmount float64                       `json:"released_amount"`
	Payments       []models.OpenTripPayment      `json:"payments"`
}

// HostArrivalStatusResponse respon status laporan kedatangan Host & ringkasan escrow (GET /api/v1/community/shared-trips/:id/host-arrival)
type HostArrivalStatusResponse struct {
	TripID             string                        `json:"trip_id"`
	ArrivalReport      *models.OpenTripArrivalReport `json:"arrival_report"`
	TargetLatitude     float64                       `json:"target_latitude"`
	TargetLongitude    float64                       `json:"target_longitude"`
	TargetName         string                        `json:"target_name"`
	EscrowLockedCount  int                           `json:"escrow_locked_count"`
	EscrowLockedAmount float64                       `json:"escrow_locked_amount"`
	ReleasedCount      int                           `json:"released_count"`
	ReleasedAmount     float64                       `json:"released_amount"`
}

// CreateOrganizerReviewRequest payload ulasan resmi peserta terhadap Host setelah Escrow RELEASED
type CreateOrganizerReviewRequest struct {
	UserID       string   `json:"user_id"`
	ReviewerName string   `json:"reviewer_name"`
	Rating       int      `json:"rating"`
	Comment      string   `json:"comment"`
	Tags         []string `json:"tags"`
}

// OrganizerReviewsResponse payload daftar ulasan & agregasi rating Host (GET /api/v1/community/organizers/:user_id/reviews)
type OrganizerReviewsResponse struct {
	OrganizerUserID string                           `json:"organizer_user_id"`
	AverageRating   float64                          `json:"average_rating"`
	TotalReviews    int                              `json:"total_reviews"`
	CompletedTrips  int                              `json:"completed_trips"`
	Reviews         []models.OpenTripOrganizerReview `json:"reviews"`
}

