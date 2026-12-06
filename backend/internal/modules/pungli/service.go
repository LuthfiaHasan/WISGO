package pungli

import (
	"crypto/rand"
	"encoding/base64"
	"encoding/hex"
	"errors"
	"fmt"
	"math"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/scenes360"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/spatial"
)

// Service antarmuka logika bisnis Smart QR & Lapor Kejahatan Wisata (kompatibel alias lama)
type Service interface {
	ResolveSmartQR(qrCode string) (*SmartQRResolutionResponse, error)
	GetCrimeCategories() ([]CrimeCategoryOption, []CrimeSeverityOption, []string)
	SaveCrimeMediaEvidence(rawBytes []byte, originalName, contentType string, isVideo bool) (string, error)
	SubmitPungliReport(req CreateCrimeReportRequest, uploadFormat string) (*CreateCrimeReportResponse, error)
	SubmitCrimeReport(req CreateCrimeReportRequest, uploadFormat string) (*CreateCrimeReportResponse, error)
	GetPungliReports(statusFilter string) []models.CrimeReport
	GetCrimeReports(filter CrimeReportFilterParams) []models.CrimeReport
	TrackCrimeReportByTicket(ticketCode string) (*models.CrimeReport, error)
	UpdateReportStatus(idOrTicket string, req UpdateCrimeStatusRequest) (*UpdateCrimeStatusResponse, error)
}

type service struct {
	repo        Repository
	destRepo    destination.Repository
	scenesRepo  scenes360.Repository
	spatialRepo spatial.Repository
}

// NewService membuat instance Service baru untuk modul Smart QR & Lapor Kejahatan
func NewService(repo Repository, destRepo destination.Repository, scenesRepo scenes360.Repository, spatialRepo spatial.Repository) Service {
	return &service{
		repo:        repo,
		destRepo:    destRepo,
		scenesRepo:  scenesRepo,
		spatialRepo: spatialRepo,
	}
}

func (s *service) GetCrimeCategories() ([]CrimeCategoryOption, []CrimeSeverityOption, []string) {
	categories := []CrimeCategoryOption{
		{
			Code:             "pencurian_copet",
			Label:            "Pencurian / Copet / Jambret",
			Description:      "Kehilangan barang berharga, pencopetan, penjambretan, atau pembobolan kendaraan di kawasan wisata.",
			DefaultSeverity:  "tinggi",
			DefaultAuthority: "Polisi Pariwisata / Polres",
		},
		{
			Code:             "penipuan_pemerasan",
			Label:            "Penipuan / Pemerasan / Pungutan Paksa",
			Description:      "Tindakan penipuan tiket/jasa, pemalakan, atau pemaksaan pembayaran di luar ketentuan resmi.",
			DefaultSeverity:  "sedang",
			DefaultAuthority: "Satpol PP",
		},
		{
			Code:             "pelecehan_intimidasi",
			Label:            "Pelecehan / Intimidasi",
			Description:      "Pelecehan verbal maupun fisik, penguntitan, atau intimidasi terhadap wisatawan.",
			DefaultSeverity:  "tinggi",
			DefaultAuthority: "Polisi Pariwisata / Polres",
		},
		{
			Code:             "kekerasan_pengancaman",
			Label:            "Kekerasan Fisik / Pengancaman",
			Description:      "Tindak kekerasan, penganiayaan, perkelahian, atau pengancaman dengan/tanpa senjata.",
			DefaultSeverity:  "darurat",
			DefaultAuthority: "Polisi Pariwisata / Polres",
		},
		{
			Code:             "perusakan_vandalisme",
			Label:            "Perusakan / Vandalisme",
			Description:      "Perusakan fasilitas umum, cagar budaya, kendaraan wisatawan, atau aksi vandalisme di objek wisata.",
			DefaultSeverity:  "sedang",
			DefaultAuthority: "Pokdarwis / Pengelola",
		},
		{
			Code:             "kejahatan_lainnya",
			Label:            "Tindak Kejahatan Lainnya",
			Description:      "Tindak kriminal atau gangguan keamanan lain di sekitar destinasi wisata Sumatera Barat.",
			DefaultSeverity:  "sedang",
			DefaultAuthority: "Polisi Pariwisata / Polres",
		},
	}

	severities := []CrimeSeverityOption{
		{Code: "rendah", Label: "Rendah"},
		{Code: "sedang", Label: "Sedang"},
		{Code: "tinggi", Label: "Tinggi"},
		{Code: "darurat", Label: "Darurat"},
	}

	authorities := []string{
		"Polisi Pariwisata / Polres",
		"Satpol PP",
		"Pokdarwis / Pengelola",
	}

	return categories, severities, authorities
}

// NormalizeCrimeCategory memetakan kategori kejahatan baku sekaligus mengonversi kategori pungli/fasilitas FE secara aman
func NormalizeCrimeCategory(raw string) (code, defaultSeverity, defaultAuthority string) {
	lower := strings.ToLower(strings.TrimSpace(raw))
	switch lower {
	case "pencurian_copet", "pencurian", "copet", "jambret", "maling", "curanmor":
		return "pencurian_copet", "tinggi", "Polisi Pariwisata / Polres"
	case "penipuan_pemerasan", "penipuan", "pemerasan", "palak", "pemalakan",
		"parkir_liar", "tiket_di_atas_perda", "paksaan_pemandu", "pungli",
		"pungutan liar", "hal_negatif", "hal negatif":
		return "penipuan_pemerasan", "sedang", "Satpol PP"
	case "pelecehan_intimidasi", "pelecehan", "intimidasi", "gangguan":
		return "pelecehan_intimidasi", "tinggi", "Polisi Pariwisata / Polres"
	case "kekerasan_pengancaman", "kekerasan", "pengancaman", "penganiayaan", "begal":
		return "kekerasan_pengancaman", "darurat", "Polisi Pariwisata / Polres"
	case "perusakan_vandalisme", "perusakan", "vandalisme", "fasilitas_rusak",
		"fasilitas", "fasilitas rusak", "kerusakan fasilitas", "sabotase":
		return "perusakan_vandalisme", "sedang", "Pokdarwis / Pengelola"
	default:
		return "kejahatan_lainnya", "sedang", "Polisi Pariwisata / Polres"
	}
}

func normalizeSeverity(raw, fallback string) string {
	lower := strings.ToLower(strings.TrimSpace(raw))
	switch lower {
	case "rendah", "low":
		return "rendah"
	case "sedang", "medium":
		return "sedang"
	case "tinggi", "high":
		return "tinggi"
	case "darurat", "critical", "urgent", "emergency":
		return "darurat"
	default:
		if fallback != "" {
			return fallback
		}
		return "sedang"
	}
}

func normalizeCrimeStatus(raw string) (string, bool) {
	lower := strings.ToLower(strings.TrimSpace(raw))
	switch lower {
	case "masuk", "pending", "baru":
		return "Masuk", true
	case "diverifikasi", "verified":
		return "Diverifikasi", true
	case "diteruskan ke polisi", "diteruskan_ke_polisi", "escalated", "polisi":
		return "Diteruskan ke Polisi", true
	case "ditindaklanjuti", "in_progress", "diproses":
		return "Ditindaklanjuti", true
	case "selesai", "resolved", "closed":
		return "Selesai", true
	case "ditolak", "rejected", "invalid":
		return "Ditolak", true
	default:
		return "", false
	}
}

func parseIncidentTime(raw string) time.Time {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return time.Now()
	}
	layouts := []string{
		time.RFC3339,
		"2006-01-02T15:04:05",
		"2006-01-02 15:04:05",
		"2006-01-02 15:04",
		"2006-01-02",
	}
	for _, layout := range layouts {
		if t, err := time.Parse(layout, trimmed); err == nil {
			return t
		}
	}
	return time.Now()
}

func maskReporterContact(raw string) string {
	s := strings.TrimSpace(raw)
	if len(s) <= 4 {
		if s == "" {
			return ""
		}
		return "****"
	}
	return s[:4] + "****" + s[len(s)-2:]
}

// SaveCrimeMediaEvidence menyimpan file bukti foto/video ke ./uploads/crime-evidence/
func (s *service) SaveCrimeMediaEvidence(rawBytes []byte, originalName, contentType string, isVideo bool) (string, error) {
	maxSize := 10 << 20 // 10 MB foto
	if isVideo {
		maxSize = 25 << 20 // 25 MB video
	}
	if len(rawBytes) == 0 {
		return "", fmt.Errorf("file bukti kosong")
	}
	if len(rawBytes) > maxSize {
		return "", fmt.Errorf("ukuran file bukti melebihi batas maksimal (%d MB)", maxSize>>20)
	}

	mimeType := strings.ToLower(strings.TrimSpace(contentType))
	if mimeType == "" || mimeType == "application/octet-stream" {
		mimeType = strings.ToLower(http.DetectContentType(rawBytes))
	}
	lowerName := strings.ToLower(originalName)

	ext := ".jpg"
	if isVideo {
		switch {
		case strings.Contains(mimeType, "webm") || strings.HasSuffix(lowerName, ".webm"):
			ext = ".webm"
		case strings.Contains(mimeType, "quicktime") || strings.HasSuffix(lowerName, ".mov"):
			ext = ".mov"
		case strings.Contains(mimeType, "mp4") || strings.HasSuffix(lowerName, ".mp4"):
			ext = ".mp4"
		default:
			return "", fmt.Errorf("format video bukti tidak didukung (%s): gunakan MP4, MOV, atau WEBM", mimeType)
		}
	} else {
		switch {
		case strings.Contains(mimeType, "png") || strings.HasSuffix(lowerName, ".png"):
			ext = ".png"
		case strings.Contains(mimeType, "webp") || strings.HasSuffix(lowerName, ".webp"):
			ext = ".webp"
		case strings.Contains(mimeType, "jpeg") || strings.Contains(mimeType, "jpg") ||
			strings.HasSuffix(lowerName, ".jpg") || strings.HasSuffix(lowerName, ".jpeg"):
			ext = ".jpg"
		default:
			return "", fmt.Errorf("format foto bukti tidak didukung (%s): gunakan JPG, PNG, atau WEBP", mimeType)
		}
	}

	randBuf := make([]byte, 6)
	_, _ = rand.Read(randBuf)
	prefix := "crime-photo"
	if isVideo {
		prefix = "crime-video"
	}
	fileName := fmt.Sprintf("%s-%d-%s%s", prefix, time.Now().Unix(), hex.EncodeToString(randBuf), ext)
	uploadDir := filepath.Join("uploads", "crime-evidence")
	if err := os.MkdirAll(uploadDir, 0o755); err != nil {
		return "", fmt.Errorf("gagal menyiapkan folder bukti kejahatan: %w", err)
	}
	if err := os.WriteFile(filepath.Join(uploadDir, fileName), rawBytes, 0o644); err != nil {
		return "", fmt.Errorf("gagal menyimpan file bukti: %w", err)
	}
	return "/uploads/crime-evidence/" + fileName, nil
}

func (s *service) saveBase64Evidence(raw string, isVideo bool) (string, error) {
	trimmed := strings.TrimSpace(raw)
	if trimmed == "" {
		return "", fmt.Errorf("data base64 kosong")
	}
	mimeType := "image/jpeg"
	if isVideo {
		mimeType = "video/mp4"
	}
	payload := trimmed
	if strings.HasPrefix(trimmed, "data:") {
		parts := strings.SplitN(trimmed, ",", 2)
		if len(parts) == 2 {
			header := strings.ToLower(parts[0])
			payload = parts[1]
			if strings.Contains(header, "image/png") {
				mimeType = "image/png"
			} else if strings.Contains(header, "image/webp") {
				mimeType = "image/webp"
			} else if strings.Contains(header, "video/webm") {
				mimeType = "video/webm"
			} else if strings.Contains(header, "video/quicktime") {
				mimeType = "video/quicktime"
			}
		}
	}
	decoded, err := base64.StdEncoding.DecodeString(strings.TrimSpace(payload))
	if err != nil {
		decoded, err = base64.RawStdEncoding.DecodeString(strings.TrimSpace(payload))
		if err != nil {
			return "", err
		}
	}
	return s.SaveCrimeMediaEvidence(decoded, "", mimeType, isVideo)
}

func (s *service) ResolveSmartQR(qrCode string) (*SmartQRResolutionResponse, error) {
	dest, err := s.destRepo.FindByID(qrCode, false, 0, 0)
	if err != nil {
		return nil, errors.New("QR_PLACARD_NOT_FOUND")
	}

	scenes := s.scenesRepo.GetScenes360ByDestinationID(dest.ID, dest.Name, dest.CityRegency)
	microMap := s.spatialRepo.GetMicroMapByDestinationID(dest.ID, dest.Name, dest.Latitude, dest.Longitude)

	return &SmartQRResolutionResponse{
		Status:            "resolved",
		QRPlacardCode:     dest.QRPlacardCode,
		InstantWebPreview: fmt.Sprintf("https://rancak.in/qr/%s", dest.QRPlacardCode),
		FairPriceVerified: true,
		Destination:       dest,
		Scenes360:         scenes,
		MicroMap:          microMap,
	}, nil
}

func (s *service) SubmitPungliReport(req CreateCrimeReportRequest, uploadFormat string) (*CreateCrimeReportResponse, error) {
	return s.SubmitCrimeReport(req, uploadFormat)
}

func (s *service) resolveDestinationFromName(rawName string) *models.Destination {
	cleaned := strings.TrimSpace(rawName)
	if cleaned == "" {
		return nil
	}
	// Strip nama kabupaten dalam kurung, mis. "Lembah Harau (Kab. 50 Kota)" -> "Lembah Harau"
	if idx := strings.Index(cleaned, "("); idx > 0 {
		cleaned = strings.TrimSpace(cleaned[:idx])
	}
	low := strings.ToLower(cleaned)
	if low == "" {
		return nil
	}
	for _, candidate := range s.destRepo.FindAllWithSpatial(destination.SpatialFilterParams{}) {
		cLow := strings.ToLower(candidate.Name)
		if cLow == low || strings.Contains(cLow, low) || strings.Contains(low, cLow) {
			cp := candidate
			return &cp
		}
	}
	return nil
}

func (s *service) SubmitCrimeReport(req CreateCrimeReportRequest, uploadFormat string) (*CreateCrimeReportResponse, error) {
	// Selaraskan alias field dari Frontend LaporPungliSheet (Suara Wisatawan)
	rawLocationName := strings.TrimSpace(req.DestinationName)
	if rawLocationName == "" {
		rawLocationName = strings.TrimSpace(req.LocationName)
	}
	if rawLocationName == "" {
		rawLocationName = strings.TrimSpace(req.Location)
	}
	facilityType := strings.TrimSpace(req.FacilityType)
	if facilityType == "" {
		facilityType = strings.TrimSpace(req.JenisFasilitas)
	}
	if req.ChargedAmountIDR <= 0 {
		if req.Amount > 0 {
			req.ChargedAmountIDR = req.Amount
		} else if req.NominalPungli > 0 {
			req.ChargedAmountIDR = req.NominalPungli
		}
	}
	if strings.TrimSpace(req.PhotoEvidence) == "" && strings.TrimSpace(req.PhotoEvidenceURL) != "" {
		req.PhotoEvidence = strings.TrimSpace(req.PhotoEvidenceURL)
	}
	if strings.TrimSpace(req.VideoEvidence) == "" && strings.TrimSpace(req.VideoEvidenceURL) != "" {
		req.VideoEvidence = strings.TrimSpace(req.VideoEvidenceURL)
	}
	if facilityType != "" && strings.TrimSpace(req.LocationDetail) == "" {
		req.LocationDetail = facilityType
	}

	rawCat := strings.TrimSpace(req.CrimeCategory)
	if rawCat == "" {
		rawCat = strings.TrimSpace(req.IncidentCategory)
	}
	if rawCat == "" {
		rawCat = strings.TrimSpace(req.IncidentType)
	}
	if rawCat == "" {
		rawCat = strings.TrimSpace(req.ReportType)
	}
	if rawCat == "" {
		rawCat = strings.TrimSpace(req.Tab)
	}
	if rawCat == "" && facilityType != "" {
		rawCat = "fasilitas_rusak"
	}
	crimeCat, defSeverity, defAuthority := NormalizeCrimeCategory(rawCat)
	severity := normalizeSeverity(req.Severity, defSeverity)

	authority := strings.TrimSpace(req.AssignedAuthority)
	if authority == "" {
		authority = defAuthority
	}

	isAnon := true
	if req.IsAnonymous != nil {
		isAnon = *req.IsAnonymous
	} else if strings.TrimSpace(req.ReporterName) != "" && !strings.Contains(strings.ToLower(req.ReporterName), "anonim") {
		isAnon = false
	}

	reporterName := strings.TrimSpace(req.ReporterName)
	if isAnon || reporterName == "" {
		reporterName = "Wisatawan Anonim"
	}

	// Proses upload base64 inline untuk foto & video bukti jika ada
	if strings.TrimSpace(req.PhotoBase64) != "" {
		if savedURL, err := s.saveBase64Evidence(req.PhotoBase64, false); err == nil {
			req.PhotoEvidence = savedURL
			uploadFormat = "base64"
		}
	}
	if strings.TrimSpace(req.VideoBase64) != "" {
		if savedURL, err := s.saveBase64Evidence(req.VideoBase64, true); err == nil {
			req.VideoEvidence = savedURL
		}
	}

	if strings.TrimSpace(req.PhotoEvidence) == "" {
		req.PhotoEvidence = "https://cdn.rancak.in/evidence/foto-bukti-kejahatan.jpg"
	}
	if strings.TrimSpace(req.Description) == "" {
		if facilityType != "" {
			req.Description = fmt.Sprintf("Laporan kendala fasilitas wisata: %s.", facilityType)
		} else {
			req.Description = "Laporan tindak kejahatan / gangguan keamanan wisata di lokasi destinasi."
		}
	}

	// Resolusi destinasi: coba destination_id, lalu cocokkan nama dropdown lokasi FE (mis. "Lembah Harau (Kab. 50 Kota)")
	var dest *models.Destination
	if strings.TrimSpace(req.DestinationID) != "" {
		if found, err := s.destRepo.FindByID(req.DestinationID, false, 0, 0); err == nil && found != nil {
			dest = found
		}
	}
	if dest == nil && rawLocationName != "" {
		dest = s.resolveDestinationFromName(rawLocationName)
	}
	if dest == nil && strings.TrimSpace(req.DestinationID) == "" {
		req.DestinationID = "dest-003"
		if found, err := s.destRepo.FindByID(req.DestinationID, false, 0, 0); err == nil && found != nil {
			dest = found
		}
	}

	destName := rawLocationName
	if destName == "" {
		destName = req.DestinationID
	}
	officialPrice := 5000.0

	if dest != nil {
		destName = dest.Name
		req.DestinationID = dest.ID
		if req.Latitude == 0 && req.Longitude == 0 {
			req.Latitude = dest.Latitude
			req.Longitude = dest.Longitude
		}
		if len(dest.Tariffs) > 0 {
			officialPrice = dest.Tariffs[0].Price
			for _, t := range dest.Tariffs {
				if strings.Contains(strings.ToLower(rawCat), "parkir") && strings.Contains(strings.ToLower(t.ItemName), "mobil") {
					officialPrice = t.Price
					break
				}
			}
		}
	}

	// Hitung estimasi kerugian & tetap jaga kalkulasi selisih jika payload lama mengirim charged_amount_idr
	lossAmount := req.LossAmountIDR
	if lossAmount <= 0 && req.ChargedAmountIDR > 0 {
		lossAmount = req.ChargedAmountIDR
	}
	overcharge := 0.0
	if req.ChargedAmountIDR > officialPrice {
		overcharge = req.ChargedAmountIDR - officialPrice
	}

	created := s.repo.CreatePungliReport(models.CrimeReport{
		DestinationID:         req.DestinationID,
		DestinationName:       destName,
		UserID:                strings.TrimSpace(req.UserID),
		ReporterName:          reporterName,
		IsAnonymous:           isAnon,
		ReporterContact:       strings.TrimSpace(req.ReporterContact),
		CrimeCategory:         crimeCat,
		IncidentCategory:      crimeCat,
		Severity:              severity,
		IncidentTime:          parseIncidentTime(req.IncidentTime),
		LocationDetail:        strings.TrimSpace(req.LocationDetail),
		LossAmountIDR:         lossAmount,
		ChargedAmountIDR:      req.ChargedAmountIDR,
		OfficialPerdaPriceIDR: officialPrice,
		OverchargeAmountIDR:   overcharge,
		PhotoEvidence:         strings.TrimSpace(req.PhotoEvidence),
		VideoEvidence:         strings.TrimSpace(req.VideoEvidence),
		UploadFormat:          uploadFormat,
		Latitude:              req.Latitude,
		Longitude:             req.Longitude,
		Description:           strings.TrimSpace(req.Description),
		AssignedAuthority:     authority,
	})

	// Catat notifikasi otomatis ke tabel notifikasi jika PostgreSQL terhubung
	notifMsg := fmt.Sprintf("Laporan Kejahatan #%s (%s, urgensi: %s) di %s diterima dan diteruskan ke %s.",
		created.TicketCode, created.CrimeCategory, strings.ToUpper(created.Severity), created.DestinationName, created.AssignedAuthority)
	if severity == "darurat" {
		notifMsg = "[DARURAT] " + notifMsg
	}
	emitCrimeNotification(created.UserID, "Laporan Kejahatan Diterima", notifMsg)

	return &CreateCrimeReportResponse{
		Status:       "success",
		Ticket:       created.TicketCode,
		Message:      fmt.Sprintf("Laporan kejahatan berhasil diterima (%s) dan diteruskan ke %s.", created.TicketCode, created.AssignedAuthority),
		Notification: notifMsg,
		Report:       created,
	}, nil
}

func (s *service) GetPungliReports(statusFilter string) []models.CrimeReport {
	return s.repo.ListPungliReports(statusFilter)
}

func (s *service) GetCrimeReports(filter CrimeReportFilterParams) []models.CrimeReport {
	return s.repo.ListCrimeReports(filter)
}

func (s *service) TrackCrimeReportByTicket(ticketCode string) (*models.CrimeReport, error) {
	rep, err := s.repo.FindReportByIDOrTicket(ticketCode)
	if err != nil || rep == nil {
		return nil, errors.New("REPORT_NOT_FOUND")
	}
	// Lindungi privasi pelapor pada endpoint lacak tiket publik
	sanitized := *rep
	if sanitized.IsAnonymous {
		sanitized.ReporterName = "Wisatawan Anonim"
	}
	sanitized.ReporterContact = maskReporterContact(sanitized.ReporterContact)
	return &sanitized, nil
}

func (s *service) UpdateReportStatus(idOrTicket string, req UpdateCrimeStatusRequest) (*UpdateCrimeStatusResponse, error) {
	normalizedStatus, ok := normalizeCrimeStatus(req.Status)
	if !ok {
		return nil, errors.New("INVALID_STATUS_PAYLOAD")
	}

	notes := strings.TrimSpace(req.OfficerNotes)
	if notes == "" {
		notes = strings.TrimSpace(req.SatgasNotes)
	}
	if notes == "" {
		notes = strings.TrimSpace(req.AdminActionNotes)
	}

	sev := ""
	if strings.TrimSpace(req.Severity) != "" {
		sev = normalizeSeverity(req.Severity, "")
	}

	updated, err := s.repo.UpdateCrimeReportStatus(idOrTicket, normalizedStatus, strings.TrimSpace(req.AssignedAuthority), sev, notes)
	if err != nil {
		return nil, errors.New("REPORT_NOT_FOUND")
	}

	ratio := math.Round((updated.OverchargeAmountIDR / math.Max(1, updated.OfficialPerdaPriceIDR)) * 100)
	notifMsg := fmt.Sprintf("Status Laporan Kejahatan #%s diperbarui menjadi '%s' (%s).",
		updated.TicketCode, updated.Status, updated.AssignedAuthority)
	emitCrimeNotification(updated.UserID, "Pembaruan Status Laporan Kejahatan", notifMsg)

	return &UpdateCrimeStatusResponse{
		Status:          "updated",
		UpdatedAt:       time.Now().Format(time.RFC3339),
		Notification:    notifMsg,
		Report:          updated,
		OverchargeRatio: ratio,
	}, nil
}

func emitCrimeNotification(userID, title, message string) {
	db := database.GetDB()
	if db == nil || !database.IsConnected() {
		return
	}
	uid := strings.TrimSpace(userID)
	if uid == "" {
		uid = "usr-001"
	}
	notifID := fmt.Sprintf("notif-crime-%d", time.Now().UnixNano()%1000000000)
	_, _ = db.Exec(`
		INSERT INTO notifikasi (id, user_id, title, message, type, is_read, created_at)
		VALUES ($1, $2, $3, $4, 'crime_alert', FALSE, NOW())
		ON CONFLICT (id) DO NOTHING;
	`, notifID, uid, title, message)
}
