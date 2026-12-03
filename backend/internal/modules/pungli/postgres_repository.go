package pungli

import (
	"database/sql"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db       *sql.DB
	fallback Repository
}

// NewPostgresRepository membuat instance repository Lapor Kejahatan berbasis tabel pungli_reports (Supabase PostgreSQL)
func NewPostgresRepository(db *sql.DB) Repository {
	return &postgresRepository{
		db:       db,
		fallback: NewRepository(),
	}
}

func (r *postgresRepository) CreatePungliReport(input models.CrimeReport) models.CrimeReport {
	created := r.fallback.CreatePungliReport(input)

	_, _ = r.db.Exec(`
		INSERT INTO pungli_reports (
			id, ticket_code, destination_id, user_id, reporter_name, is_anonymous, reporter_contact,
			incident_category, crime_category, severity, incident_time, location_detail,
			charged_amount_idr, official_perda_price_idr, overcharge_amount_idr, loss_amount_idr,
			photo_evidence, video_evidence, upload_format, latitude, longitude,
			description, status, assigned_authority, satgas_notes, officer_notes, created_at, updated_at
		) VALUES (
			$1, $2, $3, $4, $5, $6, $7,
			$8, $9, $10, $11, $12,
			$13, $14, $15, $16,
			$17, $18, $19, $20, $21,
			$22, $23, $24, $25, $26, $27, $28
		) ON CONFLICT (id) DO NOTHING;
	`, created.ID, created.TicketCode, created.DestinationID, created.UserID, created.ReporterName, created.IsAnonymous, created.ReporterContact,
		created.IncidentCategory, created.CrimeCategory, created.Severity, created.IncidentTime, created.LocationDetail,
		created.ChargedAmountIDR, created.OfficialPerdaPriceIDR, created.OverchargeAmountIDR, created.LossAmountIDR,
		created.PhotoEvidence, created.VideoEvidence, created.UploadFormat, created.Latitude, created.Longitude,
		created.Description, created.Status, created.AssignedAuthority, created.SatgasNotes, created.OfficerNotes, created.CreatedAt, created.UpdatedAt)

	return created
}

func (r *postgresRepository) ListPungliReports(statusFilter string) []models.CrimeReport {
	return r.ListCrimeReports(CrimeReportFilterParams{Status: statusFilter})
}

func (r *postgresRepository) ListCrimeReports(filter CrimeReportFilterParams) []models.CrimeReport {
	rows, err := r.db.Query(`
		SELECT p.id, p.ticket_code, p.destination_id, COALESCE(d.name, p.destination_id),
		       COALESCE(p.user_id, ''), COALESCE(p.reporter_name, 'Wisatawan Anonim'),
		       COALESCE(p.is_anonymous, TRUE), COALESCE(p.reporter_contact, ''),
		       COALESCE(p.crime_category, p.incident_category, 'kejahatan_lainnya'),
		       COALESCE(p.incident_category, p.crime_category, 'kejahatan_lainnya'),
		       COALESCE(p.severity, 'sedang'), COALESCE(p.incident_time, p.created_at),
		       COALESCE(p.location_detail, ''), COALESCE(p.loss_amount_idr, 0),
		       COALESCE(p.charged_amount_idr, 0), COALESCE(p.official_perda_price_idr, 0),
		       COALESCE(p.overcharge_amount_idr, 0), COALESCE(p.photo_evidence, ''),
		       COALESCE(p.video_evidence, ''), COALESCE(p.upload_format, 'url'),
		       COALESCE(p.latitude, 0), COALESCE(p.longitude, 0),
		       COALESCE(p.description, ''), COALESCE(p.status, 'Masuk'),
		       COALESCE(p.assigned_authority, 'Polisi Pariwisata / Polres'),
		       COALESCE(p.officer_notes, p.satgas_notes, ''),
		       COALESCE(p.satgas_notes, p.officer_notes, ''),
		       p.created_at, p.updated_at
		FROM pungli_reports p
		LEFT JOIN destinations d ON d.id = p.destination_id
		ORDER BY
			CASE LOWER(COALESCE(p.severity, 'sedang'))
				WHEN 'darurat' THEN 1
				WHEN 'tinggi' THEN 2
				WHEN 'sedang' THEN 3
				ELSE 4
			END,
			p.created_at DESC;
	`)
	if err != nil {
		return r.fallback.ListCrimeReports(filter)
	}
	defer rows.Close()

	st := strings.ToLower(strings.TrimSpace(filter.Status))
	cat := strings.ToLower(strings.TrimSpace(filter.CrimeCategory))
	sev := strings.ToLower(strings.TrimSpace(filter.Severity))
	auth := strings.ToLower(strings.TrimSpace(filter.Authority))
	dest := strings.ToLower(strings.TrimSpace(filter.DestinationID))

	var list []models.CrimeReport
	for rows.Next() {
		var rep models.CrimeReport
		var incTime sql.NullTime
		if err := rows.Scan(
			&rep.ID, &rep.TicketCode, &rep.DestinationID, &rep.DestinationName,
			&rep.UserID, &rep.ReporterName, &rep.IsAnonymous, &rep.ReporterContact,
			&rep.CrimeCategory, &rep.IncidentCategory, &rep.Severity, &incTime,
			&rep.LocationDetail, &rep.LossAmountIDR,
			&rep.ChargedAmountIDR, &rep.OfficialPerdaPriceIDR, &rep.OverchargeAmountIDR,
			&rep.PhotoEvidence, &rep.VideoEvidence, &rep.UploadFormat,
			&rep.Latitude, &rep.Longitude, &rep.Description, &rep.Status,
			&rep.AssignedAuthority, &rep.OfficerNotes, &rep.SatgasNotes,
			&rep.CreatedAt, &rep.UpdatedAt,
		); err == nil {
			if incTime.Valid {
				rep.IncidentTime = incTime.Time
			} else {
				rep.IncidentTime = rep.CreatedAt
			}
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
			list = append(list, rep)
		}
	}

	if len(list) == 0 && st == "" && cat == "" && sev == "" && auth == "" && dest == "" {
		return r.fallback.ListCrimeReports(filter)
	}
	if list == nil {
		return []models.CrimeReport{}
	}
	return list
}

func (r *postgresRepository) FindReportByIDOrTicket(idOrTicket string) (*models.CrimeReport, error) {
	key := resolveLegacyReportAlias(idOrTicket)
	var rep models.CrimeReport
	var incTime sql.NullTime
	err := r.db.QueryRow(`
		SELECT p.id, p.ticket_code, p.destination_id, COALESCE(d.name, p.destination_id),
		       COALESCE(p.user_id, ''), COALESCE(p.reporter_name, 'Wisatawan Anonim'),
		       COALESCE(p.is_anonymous, TRUE), COALESCE(p.reporter_contact, ''),
		       COALESCE(p.crime_category, p.incident_category, 'kejahatan_lainnya'),
		       COALESCE(p.incident_category, p.crime_category, 'kejahatan_lainnya'),
		       COALESCE(p.severity, 'sedang'), COALESCE(p.incident_time, p.created_at),
		       COALESCE(p.location_detail, ''), COALESCE(p.loss_amount_idr, 0),
		       COALESCE(p.charged_amount_idr, 0), COALESCE(p.official_perda_price_idr, 0),
		       COALESCE(p.overcharge_amount_idr, 0), COALESCE(p.photo_evidence, ''),
		       COALESCE(p.video_evidence, ''), COALESCE(p.upload_format, 'url'),
		       COALESCE(p.latitude, 0), COALESCE(p.longitude, 0),
		       COALESCE(p.description, ''), COALESCE(p.status, 'Masuk'),
		       COALESCE(p.assigned_authority, 'Polisi Pariwisata / Polres'),
		       COALESCE(p.officer_notes, p.satgas_notes, ''),
		       COALESCE(p.satgas_notes, p.officer_notes, ''),
		       p.created_at, p.updated_at
		FROM pungli_reports p
		LEFT JOIN destinations d ON d.id = p.destination_id
		WHERE LOWER(p.id) = LOWER($1) OR LOWER(p.ticket_code) = LOWER($1)
		LIMIT 1;
	`, key).Scan(
		&rep.ID, &rep.TicketCode, &rep.DestinationID, &rep.DestinationName,
		&rep.UserID, &rep.ReporterName, &rep.IsAnonymous, &rep.ReporterContact,
		&rep.CrimeCategory, &rep.IncidentCategory, &rep.Severity, &incTime,
		&rep.LocationDetail, &rep.LossAmountIDR,
		&rep.ChargedAmountIDR, &rep.OfficialPerdaPriceIDR, &rep.OverchargeAmountIDR,
		&rep.PhotoEvidence, &rep.VideoEvidence, &rep.UploadFormat,
		&rep.Latitude, &rep.Longitude, &rep.Description, &rep.Status,
		&rep.AssignedAuthority, &rep.OfficerNotes, &rep.SatgasNotes,
		&rep.CreatedAt, &rep.UpdatedAt,
	)
	if err == nil {
		if incTime.Valid {
			rep.IncidentTime = incTime.Time
		} else {
			rep.IncidentTime = rep.CreatedAt
		}
		return &rep, nil
	}
	return r.fallback.FindReportByIDOrTicket(idOrTicket)
}

func (r *postgresRepository) UpdatePungliReportStatus(idOrTicket, newStatus, satgasNotes string) (*models.CrimeReport, error) {
	return r.UpdateCrimeReportStatus(idOrTicket, newStatus, "", "", satgasNotes)
}

func (r *postgresRepository) UpdateCrimeReportStatus(idOrTicket, newStatus, assignedAuthority, severity, officerNotes string) (*models.CrimeReport, error) {
	updated, err := r.fallback.UpdateCrimeReportStatus(idOrTicket, newStatus, assignedAuthority, severity, officerNotes)

	key := resolveLegacyReportAlias(idOrTicket)
	res, dbErr := r.db.Exec(`
		UPDATE pungli_reports
		SET status = $1,
		    assigned_authority = CASE WHEN $2 <> '' THEN $2 ELSE assigned_authority END,
		    severity = CASE WHEN $3 <> '' THEN $3 ELSE severity END,
		    officer_notes = CASE WHEN $4 <> '' THEN $4 ELSE officer_notes END,
		    satgas_notes = CASE WHEN $4 <> '' THEN $4 ELSE satgas_notes END,
		    updated_at = NOW()
		WHERE LOWER(id) = LOWER($5) OR LOWER(ticket_code) = LOWER($5);
	`, newStatus, strings.TrimSpace(assignedAuthority), strings.TrimSpace(severity), strings.TrimSpace(officerNotes), key)

	if err == nil && updated != nil {
		return updated, nil
	}
	if dbErr == nil {
		if n, _ := res.RowsAffected(); n > 0 {
			if found, fErr := r.FindReportByIDOrTicket(key); fErr == nil {
				found.UpdatedAt = time.Now()
				return found, nil
			}
		}
	}
	return nil, err
}
