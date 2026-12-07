package destination

import (
	"crypto/rand"
	"encoding/hex"
	"fmt"
	"net/http"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// CreateClosureReportRequest payload laporan wisatawan saat menemukan lokasi wisata sudah hilang / tertutup bencana
// (mendukung penuh alias field dari model Dart ClosureReport maupun kontrak API baku)
type CreateClosureReportRequest struct {
	DestinationID    string  `json:"destination_id,omitempty"`
	DestinationName  string  `json:"destination_name,omitempty"`
	DestinationTitle string  `json:"destination_title,omitempty"` // Alias model FE ClosureReport
	CityRegency      string  `json:"city_regency,omitempty"`
	Region           string  `json:"region,omitempty"` // Alias model FE ClosureReport
	UserID           string  `json:"user_id,omitempty"`
	ReporterName     string  `json:"reporter_name"`
	ReporterPhone    string  `json:"reporter_phone,omitempty"`
	ReporterContact  string  `json:"reporter_contact,omitempty"` // Alias model FE ClosureReport
	ClosureReason    string  `json:"closure_reason"`             // GALODO | BANJIR | LONGSOR | TUTUP_PERMANEN | RUSAK_BERAT | LAINNYA
	Category         string  `json:"category,omitempty"`         // Alias model FE ClosureReport
	Description      string  `json:"description"`
	PhotoEvidenceURL string  `json:"photo_evidence_url,omitempty"`
	EvidencePhoto    string  `json:"evidence_photo,omitempty"` // Alias model FE ClosureReport
	VideoEvidenceURL string  `json:"video_evidence_url,omitempty"`
	EvidenceVideo    string  `json:"evidence_video,omitempty"` // Alias model FE ClosureReport
	IncidentDate     string  `json:"incident_date,omitempty"`
	Latitude         float64 `json:"latitude,omitempty"`
	Longitude        float64 `json:"longitude,omitempty"`
	IsPermanent      *bool   `json:"is_permanent,omitempty"`
}

// ReviewClosureReportRequest payload review oleh Admin Dispar / Pokdarwis
type ReviewClosureReportRequest struct {
	AdminID    string `json:"admin_id,omitempty"`
	AdminNotes string `json:"admin_notes,omitempty"`
	Reason     string `json:"reason,omitempty"`
}

var (
	closureReportsMu   sync.Mutex
	closureReportsList = models.GetDefaultDestinationClosureReports()
)

func normalizeClosureReason(raw string) string {
	upper := strings.ToUpper(strings.TrimSpace(raw))
	switch {
	case strings.Contains(upper, "GALODO") || strings.Contains(upper, "LAHAR"):
		return "GALODO"
	case strings.Contains(upper, "BANJIR"):
		return "BANJIR"
	case strings.Contains(upper, "LONGSOR"):
		return "LONGSOR"
	case strings.Contains(upper, "PERMANEN") || strings.Contains(upper, "HILANG") || strings.Contains(upper, "TUTUP"):
		return "TUTUP_PERMANEN"
	case strings.Contains(upper, "RUSAK"):
		return "RUSAK_BERAT"
	case upper != "":
		return upper
	default:
		return "GALODO"
	}
}

// SaveClosureEvidenceFile menyimpan bukti foto (<=10MB) atau video (<=25MB) ke ./uploads/closure-evidence/
func SaveClosureEvidenceFile(rawBytes []byte, originalName, contentType string, isVideo bool) (string, error) {
	maxSize := 10 << 20
	if isVideo {
		maxSize = 25 << 20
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
			ext = ".mp4"
		}
	} else {
		switch {
		case strings.Contains(mimeType, "png") || strings.HasSuffix(lowerName, ".png"):
			ext = ".png"
		case strings.Contains(mimeType, "webp") || strings.HasSuffix(lowerName, ".webp"):
			ext = ".webp"
		default:
			ext = ".jpg"
		}
	}

	randBuf := make([]byte, 6)
	_, _ = rand.Read(randBuf)
	prefix := "closure-photo"
	if isVideo {
		prefix = "closure-video"
	}
	fileName := fmt.Sprintf("%s-%d-%s%s", prefix, time.Now().Unix(), hex.EncodeToString(randBuf), ext)
	uploadDir := filepath.Join("uploads", "closure-evidence")
	if err := os.MkdirAll(uploadDir, 0o755); err != nil {
		return "", fmt.Errorf("gagal menyiapkan folder bukti penutupan: %w", err)
	}
	if err := os.WriteFile(filepath.Join(uploadDir, fileName), rawBytes, 0o644); err != nil {
		return "", fmt.Errorf("gagal menyimpan file bukti: %w", err)
	}
	return "/uploads/closure-evidence/" + fileName, nil
}

// SubmitClosureReport mencatat laporan lokasi wisata yang sudah tidak ada / tertutup bencana (Galodo, Banjir, dll.)
func (s *service) SubmitClosureReport(destIDParam string, req CreateClosureReportRequest) (*models.DestinationClosureReport, error) {
	// Selaraskan alias field dari Frontend model ClosureReport
	if strings.TrimSpace(req.DestinationName) == "" && strings.TrimSpace(req.DestinationTitle) != "" {
		req.DestinationName = strings.TrimSpace(req.DestinationTitle)
	}
	if strings.TrimSpace(req.CityRegency) == "" && strings.TrimSpace(req.Region) != "" {
		req.CityRegency = strings.TrimSpace(req.Region)
	}
	if strings.TrimSpace(req.ReporterPhone) == "" && strings.TrimSpace(req.ReporterContact) != "" {
		req.ReporterPhone = strings.TrimSpace(req.ReporterContact)
	}
	if strings.TrimSpace(req.ClosureReason) == "" && strings.TrimSpace(req.Category) != "" {
		req.ClosureReason = strings.TrimSpace(req.Category)
	}
	if strings.TrimSpace(req.PhotoEvidenceURL) == "" && strings.TrimSpace(req.EvidencePhoto) != "" {
		req.PhotoEvidenceURL = strings.TrimSpace(req.EvidencePhoto)
	}
	if strings.TrimSpace(req.VideoEvidenceURL) == "" && strings.TrimSpace(req.EvidenceVideo) != "" {
		req.VideoEvidenceURL = strings.TrimSpace(req.EvidenceVideo)
	}

	targetDestID := strings.TrimSpace(destIDParam)
	if targetDestID == "" {
		targetDestID = strings.TrimSpace(req.DestinationID)
	}
	if targetDestID == "" {
		return nil, fmt.Errorf("destination_id wajib diisi untuk melaporkan lokasi wisata")
	}
	if strings.TrimSpace(req.Description) == "" {
		return nil, fmt.Errorf("field 'description' (kronologi/kondisi lokasi yang tutup atau terdampak bencana) wajib diisi")
	}

	dest, err := s.repo.FindByID(targetDestID, false, 0, 0)
	if (err != nil || dest == nil) && strings.TrimSpace(req.DestinationName) != "" {
		// Cocokkan fleksibel berdasarkan nama destinasi (untuk ID/slug Mobile seperti nyarai-terpencil)
		reqNameLow := strings.ToLower(strings.TrimSpace(req.DestinationName))
		for _, candidate := range s.repo.FindAllWithSpatial(SpatialFilterParams{}) {
			cLow := strings.ToLower(candidate.Name)
			if strings.Contains(cLow, reqNameLow) || strings.Contains(reqNameLow, cLow) {
				cp := candidate
				dest = &cp
				err = nil
				break
			}
		}
	}

	destID := targetDestID
	destName := strings.TrimSpace(req.DestinationName)
	cityRegency := strings.TrimSpace(req.CityRegency)
	lat := req.Latitude
	lng := req.Longitude

	if err == nil && dest != nil {
		destID = dest.ID
		destName = dest.Name
		cityRegency = dest.CityRegency
		if lat == 0 && lng == 0 {
			lat = dest.Latitude
			lng = dest.Longitude
		}
	} else if destName == "" {
		return nil, fmt.Errorf("destinasi '%s' tidak ditemukan di WISGO", targetDestID)
	}
	if cityRegency == "" {
		cityRegency = "Sumatera Barat"
	}

	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		uid = "usr-001"
	}
	reporter := strings.TrimSpace(req.ReporterName)
	if reporter == "" {
		reporter = "Wisatawan Pelapor WISGO"
	}
	reason := normalizeClosureReason(req.ClosureReason)

	isPermanent := true
	if req.IsPermanent != nil {
		isPermanent = *req.IsPermanent
	}

	now := time.Now()
	incidentDate := strings.TrimSpace(req.IncidentDate)
	if incidentDate == "" {
		incidentDate = now.Format("2006-01-02")
	}

	report := models.DestinationClosureReport{
		ID:               fmt.Sprintf("cr-%d", now.UnixNano()%100000000),
		DestinationID:    destID,
		DestinationName:  destName,
		CityRegency:      cityRegency,
		UserID:           uid,
		ReporterName:     reporter,
		ReporterPhone:    strings.TrimSpace(req.ReporterPhone),
		ClosureReason:    reason,
		Description:      strings.TrimSpace(req.Description),
		PhotoEvidenceURL: strings.TrimSpace(req.PhotoEvidenceURL),
		VideoEvidenceURL: strings.TrimSpace(req.VideoEvidenceURL),
		IncidentDate:     incidentDate,
		Latitude:         lat,
		Longitude:        lng,
		IsPermanent:      isPermanent,
		Status:           "PENDING_REVIEW",
		AdminNotes:       "Menunggu verifikasi & peninjauan Admin Dispar / Pokdarwis.",
		CreatedAt:        now,
	}

	closureReportsMu.Lock()
	closureReportsList = append([]models.DestinationClosureReport{report}, closureReportsList...)
	closureReportsMu.Unlock()

	if db := database.GetDB(); db != nil && database.IsConnected() {
		_, _ = db.Exec(`
			INSERT INTO destination_closure_reports (
				id, destination_id, destination_name, city_regency, user_id, reporter_name, reporter_phone,
				closure_reason, description, photo_evidence_url, video_evidence_url, incident_date,
				latitude, longitude, is_permanent, status, admin_notes, created_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12, $13, $14, $15, $16, $17, $18)
			ON CONFLICT (id) DO NOTHING;
		`, report.ID, report.DestinationID, report.DestinationName, report.CityRegency, report.UserID,
			report.ReporterName, report.ReporterPhone, report.ClosureReason, report.Description,
			report.PhotoEvidenceURL, report.VideoEvidenceURL, report.IncidentDate,
			report.Latitude, report.Longitude, report.IsPermanent,
			report.Status, report.AdminNotes, report.CreatedAt)

		notifID := fmt.Sprintf("notif-cr-%d", now.UnixNano()%100000000)
		_, _ = db.Exec(`
			INSERT INTO notifikasi (id, user_id, notification_type, title, message, reference_id, is_read, created_at)
			VALUES ($1, $2, 'CLOSURE_REPORT_SUBMITTED', $3, $4, $5, FALSE, $6)
			ON CONFLICT (id) DO NOTHING;
		`, notifID, report.UserID,
			fmt.Sprintf("Laporan Lokasi Tutup Diterima: %s", report.DestinationName),
			fmt.Sprintf("Terima kasih %s. Laporan penutupan '%s' (Kategori: %s) sedang ditinjau oleh Tim Dispar Sumbar.", report.ReporterName, report.DestinationName, report.ClosureReason),
			report.ID, now)
	}

	return &report, nil
}

// ListClosureReports mengembalikan daftar laporan penutupan lokasi wisata dengan filter status & alasan
func (s *service) ListClosureReports(statusFilter, reasonFilter string) []models.DestinationClosureReport {
	qStatus := strings.ToUpper(strings.TrimSpace(statusFilter))
	qReason := strings.ToUpper(strings.TrimSpace(reasonFilter))

	if db := database.GetDB(); db != nil && database.IsConnected() {
		rows, err := db.Query(`
			SELECT id, destination_id, destination_name, city_regency, user_id, reporter_name,
			       COALESCE(reporter_phone, ''), closure_reason, description, COALESCE(photo_evidence_url, ''),
			       COALESCE(video_evidence_url, ''), COALESCE(incident_date, ''),
			       latitude, longitude, is_permanent, status, COALESCE(admin_notes, ''), COALESCE(reviewed_by, ''),
			       created_at, reviewed_at
			FROM destination_closure_reports
			ORDER BY created_at DESC;
		`)
		if err == nil {
			defer rows.Close()
			var dbList []models.DestinationClosureReport
			for rows.Next() {
				var r models.DestinationClosureReport
				var revAt *time.Time
				if err := rows.Scan(
					&r.ID, &r.DestinationID, &r.DestinationName, &r.CityRegency, &r.UserID, &r.ReporterName,
					&r.ReporterPhone, &r.ClosureReason, &r.Description, &r.PhotoEvidenceURL,
					&r.VideoEvidenceURL, &r.IncidentDate,
					&r.Latitude, &r.Longitude, &r.IsPermanent, &r.Status, &r.AdminNotes, &r.ReviewedBy,
					&r.CreatedAt, &revAt,
				); err == nil {
					r.ReviewedAt = revAt
					if qStatus != "" && !strings.EqualFold(r.Status, qStatus) {
						continue
					}
					if qReason != "" && !strings.EqualFold(r.ClosureReason, qReason) {
						continue
					}
					dbList = append(dbList, r)
				}
			}
			if len(dbList) > 0 {
				return dbList
			}
		}
	}

	closureReportsMu.Lock()
	defer closureReportsMu.Unlock()
	var results []models.DestinationClosureReport
	for _, r := range closureReportsList {
		if qStatus != "" && !strings.EqualFold(r.Status, qStatus) {
			continue
		}
		if qReason != "" && !strings.EqualFold(r.ClosureReason, qReason) {
			continue
		}
		results = append(results, r)
	}
	return results
}

func findClosureReportInDB(targetID string) *models.DestinationClosureReport {
	db := database.GetDB()
	if db == nil || !database.IsConnected() {
		return nil
	}
	var r models.DestinationClosureReport
	var revAt *time.Time
	err := db.QueryRow(`
		SELECT id, destination_id, destination_name, city_regency, user_id, reporter_name,
		       COALESCE(reporter_phone, ''), closure_reason, description, COALESCE(photo_evidence_url, ''),
		       COALESCE(video_evidence_url, ''), COALESCE(incident_date, ''),
		       latitude, longitude, is_permanent, status, COALESCE(admin_notes, ''), COALESCE(reviewed_by, ''),
		       created_at, reviewed_at
		FROM destination_closure_reports
		WHERE LOWER(id) = LOWER($1) OR LOWER(destination_id) = LOWER($1)
		ORDER BY created_at DESC
		LIMIT 1;
	`, targetID).Scan(
		&r.ID, &r.DestinationID, &r.DestinationName, &r.CityRegency, &r.UserID, &r.ReporterName,
		&r.ReporterPhone, &r.ClosureReason, &r.Description, &r.PhotoEvidenceURL,
		&r.VideoEvidenceURL, &r.IncidentDate,
		&r.Latitude, &r.Longitude, &r.IsPermanent, &r.Status, &r.AdminNotes, &r.ReviewedBy,
		&r.CreatedAt, &revAt,
	)
	if err != nil {
		return nil
	}
	r.ReviewedAt = revAt
	return &r
}

// ApproveClosureReport menyetujui laporan penutupan lokasi -> otomatis menutup/menyembunyikan lokasi dari WISGO publik (Soft-Close)
func (s *service) ApproveClosureReport(reportID string, req ReviewClosureReportRequest) (*models.DestinationClosureReport, *models.Destination, error) {
	targetID := strings.TrimSpace(reportID)
	adminID := strings.TrimSpace(req.AdminID)
	if adminID == "" {
		adminID = "usr-003"
	}
	notes := strings.TrimSpace(req.AdminNotes)
	if notes == "" {
		notes = strings.TrimSpace(req.Reason)
	}

	now := time.Now()
	var matchedReport *models.DestinationClosureReport

	closureReportsMu.Lock()
	for i, r := range closureReportsList {
		if strings.EqualFold(r.ID, targetID) || strings.EqualFold(r.DestinationID, targetID) {
			closureReportsList[i].Status = "APPROVED_CLOSED"
			closureReportsList[i].ReviewedBy = adminID
			closureReportsList[i].ReviewedAt = &now
			if notes != "" {
				closureReportsList[i].AdminNotes = notes
			} else {
				closureReportsList[i].AdminNotes = fmt.Sprintf("Disetujui oleh Admin: Lokasi '%s' resmi ditutup dari WISGO karena %s.", r.DestinationName, r.ClosureReason)
			}
			cp := closureReportsList[i]
			matchedReport = &cp
			break
		}
	}
	closureReportsMu.Unlock()

	if matchedReport == nil {
		if fromDB := findClosureReportInDB(targetID); fromDB != nil {
			fromDB.Status = "APPROVED_CLOSED"
			fromDB.ReviewedBy = adminID
			fromDB.ReviewedAt = &now
			if notes != "" {
				fromDB.AdminNotes = notes
			} else {
				fromDB.AdminNotes = fmt.Sprintf("Disetujui oleh Admin: Lokasi '%s' resmi ditutup dari WISGO karena %s.", fromDB.DestinationName, fromDB.ClosureReason)
			}
			matchedReport = fromDB
		}
	}

	if matchedReport == nil {
		return nil, nil, fmt.Errorf("laporan penutupan lokasi '%s' tidak ditemukan", targetID)
	}

	// Soft-Close destinasi di Repository agar otomatis hilang dari GET /api/v1/destinations publik
	closedDest, _ := s.repo.VerifyDestination(matchedReport.DestinationID, "closed_disaster")

	if db := database.GetDB(); db != nil && database.IsConnected() {
		_, _ = db.Exec(`
			UPDATE destination_closure_reports
			SET status = 'APPROVED_CLOSED', admin_notes = $2, reviewed_by = $3, reviewed_at = $4
			WHERE id = $1;
		`, matchedReport.ID, matchedReport.AdminNotes, adminID, now)

		_, _ = db.Exec(`
			UPDATE destinations
			SET verification_status = 'closed_disaster', closure_reason = $2, closed_at = $3, updated_at = $3
			WHERE id = $1;
		`, matchedReport.DestinationID, matchedReport.ClosureReason, now)

		notifID := fmt.Sprintf("notif-close-%d", now.UnixNano()%100000000)
		_, _ = db.Exec(`
			INSERT INTO notifikasi (id, user_id, notification_type, title, message, reference_id, is_read, created_at)
			VALUES ($1, $2, 'CLOSURE_APPROVED', $3, $4, $5, FALSE, $6)
			ON CONFLICT (id) DO NOTHING;
		`, notifID, matchedReport.UserID,
			fmt.Sprintf("Lokasi Resmi Ditutup dari WISGO: %s (%s)", matchedReport.DestinationName, matchedReport.ClosureReason),
			fmt.Sprintf("Laporan Anda telah disetujui. Lokasi '%s' telah ditutup sementara/permanen dari direktori wisata WISGO demi keamanan wisatawan.", matchedReport.DestinationName),
			matchedReport.ID, now)
	}

	return matchedReport, closedDest, nil
}

// RejectClosureReport menolak laporan penutupan lokasi jika setelah dicek lokasi masih aman & beroperasi
func (s *service) RejectClosureReport(reportID string, req ReviewClosureReportRequest) (*models.DestinationClosureReport, error) {
	targetID := strings.TrimSpace(reportID)
	adminID := strings.TrimSpace(req.AdminID)
	if adminID == "" {
		adminID = "usr-003"
	}
	notes := strings.TrimSpace(req.AdminNotes)
	if notes == "" {
		notes = strings.TrimSpace(req.Reason)
	}
	if notes == "" {
		notes = "Berdasarkan pengecekan lapangan Pokdarwis, lokasi wisata masih aman dan beroperasi normal."
	}

	now := time.Now()
	var matchedReport *models.DestinationClosureReport

	closureReportsMu.Lock()
	for i, r := range closureReportsList {
		if strings.EqualFold(r.ID, targetID) {
			closureReportsList[i].Status = "REJECTED"
			closureReportsList[i].ReviewedBy = adminID
			closureReportsList[i].ReviewedAt = &now
			closureReportsList[i].AdminNotes = notes
			cp := closureReportsList[i]
			matchedReport = &cp
			break
		}
	}
	closureReportsMu.Unlock()

	if matchedReport == nil {
		if fromDB := findClosureReportInDB(targetID); fromDB != nil {
			fromDB.Status = "REJECTED"
			fromDB.ReviewedBy = adminID
			fromDB.ReviewedAt = &now
			fromDB.AdminNotes = notes
			matchedReport = fromDB
		}
	}

	if matchedReport == nil {
		return nil, fmt.Errorf("laporan penutupan lokasi '%s' tidak ditemukan", targetID)
	}

	if db := database.GetDB(); db != nil && database.IsConnected() {
		_, _ = db.Exec(`
			UPDATE destination_closure_reports
			SET status = 'REJECTED', admin_notes = $2, reviewed_by = $3, reviewed_at = $4
			WHERE id = $1;
		`, matchedReport.ID, notes, adminID, now)

		notifID := fmt.Sprintf("notif-cr-rej-%d", now.UnixNano()%100000000)
		_, _ = db.Exec(`
			INSERT INTO notifikasi (id, user_id, notification_type, title, message, reference_id, is_read, created_at)
			VALUES ($1, $2, 'CLOSURE_REJECTED', $3, $4, $5, FALSE, $6)
			ON CONFLICT (id) DO NOTHING;
		`, notifID, matchedReport.UserID,
			fmt.Sprintf("Hasil Verifikasi Laporan Lokasi: %s", matchedReport.DestinationName),
			notes, matchedReport.ID, now)
	}

	return matchedReport, nil
}

// ReopenClosedDestination membuka kembali lokasi wisata yang sebelumnya ditutup jika telah selesai direvitalisasi/pulih
func (s *service) ReopenClosedDestination(reportOrDestID string, req ReviewClosureReportRequest) (*models.Destination, *models.DestinationClosureReport, error) {
	targetID := strings.TrimSpace(reportOrDestID)
	adminID := strings.TrimSpace(req.AdminID)
	if adminID == "" {
		adminID = "usr-003"
	}
	notes := strings.TrimSpace(req.AdminNotes)
	if notes == "" {
		notes = "Lokasi wisata telah selesai direvitalisasi dan dinyatakan aman untuk dibuka kembali di WISGO."
	}

	now := time.Now()
	destID := targetID
	var matchedReport *models.DestinationClosureReport

	closureReportsMu.Lock()
	for i, r := range closureReportsList {
		if strings.EqualFold(r.ID, targetID) || strings.EqualFold(r.DestinationID, targetID) {
			closureReportsList[i].Status = "REOPENED"
			closureReportsList[i].ReviewedBy = adminID
			closureReportsList[i].ReviewedAt = &now
			closureReportsList[i].AdminNotes = notes
			destID = r.DestinationID
			cp := closureReportsList[i]
			matchedReport = &cp
			break
		}
	}
	closureReportsMu.Unlock()

	if matchedReport == nil {
		if fromDB := findClosureReportInDB(targetID); fromDB != nil {
			fromDB.Status = "REOPENED"
			fromDB.ReviewedBy = adminID
			fromDB.ReviewedAt = &now
			fromDB.AdminNotes = notes
			destID = fromDB.DestinationID
			matchedReport = fromDB
		}
	}

	reopenedDest, err := s.repo.VerifyDestination(destID, "verified")
	if err != nil && matchedReport == nil {
		return nil, nil, err
	}

	if db := database.GetDB(); db != nil && database.IsConnected() {
		if matchedReport != nil {
			_, _ = db.Exec(`
				UPDATE destination_closure_reports
				SET status = 'REOPENED', admin_notes = $2, reviewed_by = $3, reviewed_at = $4
				WHERE id = $1;
			`, matchedReport.ID, notes, adminID, now)
		}
		_, _ = db.Exec(`
			UPDATE destinations
			SET verification_status = 'verified', closure_reason = '', closed_at = NULL, updated_at = $2
			WHERE id = $1;
		`, destID, now)
	}

	return reopenedDest, matchedReport, nil
}
