package pungli

import "github.com/LuthfiaHasan/WISGO/backend/internal/models"

// SmartQRResolutionResponse respon resolusi Plang Smart QR ke destinasi + Fair-Price + 360 + Peta Mikro
type SmartQRResolutionResponse struct {
	Status            string                `json:"status"`
	QRPlacardCode     string                `json:"qr_placard_code"`
	InstantWebPreview string                `json:"instant_web_preview"`
	FairPriceVerified bool                  `json:"fair_price_verified"`
	Destination       *models.Destination   `json:"destination"`
	Scenes360         []models.Scene360     `json:"scenes_360"`
	MicroMap          models.ScenicMicroMap `json:"micro_map"`
}

// CrimeCategoryOption katalog kategori kejahatan wisata untuk dropdown FE
type CrimeCategoryOption struct {
	Code             string `json:"code"`
	Label            string `json:"label"`
	Description      string `json:"description"`
	DefaultSeverity  string `json:"default_severity"`
	DefaultAuthority string `json:"default_authority"`
}

// CrimeSeverityOption katalog level urgensi laporan kejahatan
type CrimeSeverityOption struct {
	Code  string `json:"code"`
	Label string `json:"label"`
}

// CreateCrimeReportRequest payload pelaporan kejahatan wisata (sekaligus kompatibel payload pungli lama)
type CreateCrimeReportRequest struct {
	DestinationID     string  `json:"destination_id"`
	UserID            string  `json:"user_id,omitempty"`
	ReporterName      string  `json:"reporter_name"`
	IsAnonymous       *bool   `json:"is_anonymous,omitempty"`
	ReporterContact   string  `json:"reporter_contact,omitempty"`
	CrimeCategory     string  `json:"crime_category,omitempty"`    // pencurian_copet | penipuan_pemerasan | pelecehan_intimidasi | kekerasan_pengancaman | perusakan_vandalisme | kejahatan_lainnya
	IncidentCategory  string  `json:"incident_category,omitempty"` // Alias kompatibel FE lama
	IncidentType      string  `json:"incident_type,omitempty"`
	Severity          string  `json:"severity,omitempty"` // rendah | sedang | tinggi | darurat
	IncidentTime      string  `json:"incident_time,omitempty"`
	LocationDetail    string  `json:"location_detail,omitempty"`
	LossAmountIDR     float64 `json:"loss_amount_idr,omitempty"`
	ChargedAmountIDR  float64 `json:"charged_amount_idr,omitempty"`
	OfficialPriceIDR  float64 `json:"official_perda_price_idr,omitempty"`
	OverchargeIDR     float64 `json:"overcharge_amount_idr,omitempty"`
	PhotoEvidence     string  `json:"photo_evidence"`
	PhotoBase64       string  `json:"photo_base64,omitempty"`
	VideoEvidence     string  `json:"video_evidence,omitempty"`
	VideoBase64       string  `json:"video_base64,omitempty"`
	Latitude          float64 `json:"latitude"`
	Longitude         float64 `json:"longitude"`
	Description       string  `json:"description"`
	AssignedAuthority string  `json:"assigned_authority,omitempty"`
}

// CreatePungliReportRequest alias kompatibel untuk payload lama
type CreatePungliReportRequest = CreateCrimeReportRequest

// CreateCrimeReportResponse respon sukses pelaporan kejahatan wisata
type CreateCrimeReportResponse struct {
	Status       string             `json:"status"`
	Ticket       string             `json:"ticket"`
	Message      string             `json:"message"`
	Notification string             `json:"notification,omitempty"`
	Report       models.CrimeReport `json:"report"`
}

// CreatePungliReportResponse alias kompatibel untuk respon lama
type CreatePungliReportResponse = CreateCrimeReportResponse

// CrimeReportFilterParams filter pencarian laporan kejahatan untuk Admin Command Center
type CrimeReportFilterParams struct {
	Status        string
	CrimeCategory string
	Severity      string
	Authority     string
	DestinationID string
}

// UpdateCrimeStatusRequest payload pembaruan status & eskalasi laporan kejahatan oleh Admin / Petugas
type UpdateCrimeStatusRequest struct {
	Status            string `json:"status"`             // Masuk | Diverifikasi | Diteruskan ke Polisi | Ditindaklanjuti | Selesai | Ditolak
	AssignedAuthority string `json:"assigned_authority"` // Polisi Pariwisata / Polres | Satpol PP | Pokdarwis / Pengelola
	Severity          string `json:"severity,omitempty"` // Opsional ubah tingkat urgensi saat verifikasi
	OfficerNotes      string `json:"officer_notes,omitempty"`
	SatgasNotes       string `json:"satgas_notes,omitempty"`
	AdminActionNotes  string `json:"admin_action_notes,omitempty"`
}

// UpdatePungliStatusRequest alias kompatibel untuk request status lama
type UpdatePungliStatusRequest = UpdateCrimeStatusRequest

// UpdateCrimeStatusResponse respon pembaruan status laporan kejahatan
type UpdateCrimeStatusResponse struct {
	Status          string              `json:"status"`
	UpdatedAt       string              `json:"updated_at"`
	Notification    string              `json:"notification,omitempty"`
	Report          *models.CrimeReport `json:"report"`
	OverchargeRatio float64             `json:"overcharge_ratio"`
}

// UpdatePungliStatusResponse alias kompatibel untuk respon status lama
type UpdatePungliStatusResponse = UpdateCrimeStatusResponse
