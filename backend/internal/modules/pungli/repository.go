package pungli

import (
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// Repository antarmuka penyimpanan dan manipulasi Lapor Kejahatan Wisata (kompatibel dengan alias lama)
type Repository interface {
	CreatePungliReport(input models.CrimeReport) models.CrimeReport
	ListPungliReports(statusFilter string) []models.CrimeReport
	ListCrimeReports(filter CrimeReportFilterParams) []models.CrimeReport
	FindReportByIDOrTicket(idOrTicket string) (*models.CrimeReport, error)
	UpdatePungliReportStatus(idOrTicket, newStatus, satgasNotes string) (*models.CrimeReport, error)
	UpdateCrimeReportStatus(idOrTicket, newStatus, assignedAuthority, severity, officerNotes string) (*models.CrimeReport, error)
}

type inMemoryRepository struct {
	mu      sync.RWMutex
	reports []models.CrimeReport
}

// NewRepository membuat instance baru repository Lapor Kejahatan dengan seeder awal
func NewRepository() Repository {
	return &inMemoryRepository{
		reports: SeedPungliReports(),
	}
}

func (r *inMemoryRepository) CreatePungliReport(input models.CrimeReport) models.CrimeReport {
	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now()
	seq := len(r.reports) + 1
	if strings.TrimSpace(input.ID) == "" {
		input.ID = fmt.Sprintf("crime-%03d-%d", seq, now.UnixNano()%10000)
	}
	if strings.TrimSpace(input.TicketCode) == "" {
		input.TicketCode = fmt.Sprintf("KJH-%s-%04d", now.Format("200601"), seq)
	}
	if strings.TrimSpace(input.Status) == "" {
		input.Status = "Masuk"
	}
	if input.IncidentTime.IsZero() {
		input.IncidentTime = now
	}
	input.CreatedAt = now
	input.UpdatedAt = now

	r.reports = append([]models.CrimeReport{input}, r.reports...)
	return input
}

func (r *inMemoryRepository) ListPungliReports(statusFilter string) []models.CrimeReport {
	return r.ListCrimeReports(CrimeReportFilterParams{Status: statusFilter})
}

func (r *inMemoryRepository) ListCrimeReports(filter CrimeReportFilterParams) []models.CrimeReport {
	r.mu.RLock()
	defer r.mu.RUnlock()

	st := strings.ToLower(strings.TrimSpace(filter.Status))
	cat := strings.ToLower(strings.TrimSpace(filter.CrimeCategory))
	sev := strings.ToLower(strings.TrimSpace(filter.Severity))
	auth := strings.ToLower(strings.TrimSpace(filter.Authority))
	dest := strings.ToLower(strings.TrimSpace(filter.DestinationID))

	result := make([]models.CrimeReport, 0, len(r.reports))
	for _, rep := range r.reports {
		if st != "" && !strings.EqualFold(rep.Status, st) {
			continue
		}
		if cat != "" && !strings.EqualFold(rep.CrimeCategory, cat) && !strings.EqualFold(rep.IncidentCategory, cat) {
			continue
		}
		if sev != "" && !strings.EqualFold(rep.Severity, sev) {
			continue
		}
		if auth != "" && !strings.Contains(strings.ToLower(rep.AssignedAuthority), auth) {
			continue
		}
		if dest != "" && !strings.EqualFold(rep.DestinationID, dest) {
			continue
		}
		result = append(result, rep)
	}
	return result
}

func resolveLegacyReportAlias(key string) string {
	switch strings.ToLower(strings.TrimSpace(key)) {
	case "rep-001", "report-001", "report-1":
		return "pungli-001"
	case "rep-002", "report-002", "report-2":
		return "crime-002"
	default:
		return strings.ToLower(strings.TrimSpace(key))
	}
}

func (r *inMemoryRepository) FindReportByIDOrTicket(idOrTicket string) (*models.CrimeReport, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	key := resolveLegacyReportAlias(idOrTicket)
	for _, rep := range r.reports {
		if strings.ToLower(rep.ID) == key || strings.ToLower(rep.TicketCode) == key {
			cp := rep
			return &cp, nil
		}
	}
	return nil, errors.New("REPORT_NOT_FOUND")
}

func (r *inMemoryRepository) UpdatePungliReportStatus(idOrTicket, newStatus, satgasNotes string) (*models.CrimeReport, error) {
	return r.UpdateCrimeReportStatus(idOrTicket, newStatus, "", "", satgasNotes)
}

func (r *inMemoryRepository) UpdateCrimeReportStatus(idOrTicket, newStatus, assignedAuthority, severity, officerNotes string) (*models.CrimeReport, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := resolveLegacyReportAlias(idOrTicket)
	for i, rep := range r.reports {
		if strings.ToLower(rep.ID) == key || strings.ToLower(rep.TicketCode) == key {
			rep.Status = newStatus
			if strings.TrimSpace(assignedAuthority) != "" {
				rep.AssignedAuthority = strings.TrimSpace(assignedAuthority)
			}
			if strings.TrimSpace(severity) != "" {
				rep.Severity = strings.TrimSpace(severity)
			}
			if strings.TrimSpace(officerNotes) != "" {
				rep.OfficerNotes = strings.TrimSpace(officerNotes)
				rep.SatgasNotes = strings.TrimSpace(officerNotes)
			}
			rep.UpdatedAt = time.Now()
			r.reports[i] = rep
			cp := rep
			return &cp, nil
		}
	}
	return nil, errors.New("REPORT_NOT_FOUND")
}
