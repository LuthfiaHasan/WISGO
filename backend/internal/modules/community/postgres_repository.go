package community

import (
	"database/sql"
	"errors"
	"sort"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db *sql.DB
}

// NewPostgresRepository membuat instance repository komunitas berbasis PostgreSQL (Supabase)
func NewPostgresRepository(db *sql.DB) Repository {
	if db != nil {
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS destination_id VARCHAR(100) DEFAULT '';`)
		_, _ = db.Exec(`ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS category VARCHAR(100) DEFAULT '';`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_participants (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				user_id VARCHAR(100) NOT NULL,
				full_name VARCHAR(150) DEFAULT '',
				phone_number VARCHAR(30) DEFAULT '',
				joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				UNIQUE(trip_id, user_id)
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_participants_trip_id ON open_trip_participants (trip_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_rundowns (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				sort_order INT NOT NULL DEFAULT 0,
				time_slot VARCHAR(50) NOT NULL,
				activity TEXT NOT NULL,
				location VARCHAR(255) DEFAULT '',
				notes TEXT DEFAULT '',
				status VARCHAR(50) DEFAULT 'Akan Datang',
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_rundowns_trip_order ON open_trip_rundowns (trip_id, sort_order);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_rundown_proposals (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				proposer_id VARCHAR(100) NOT NULL,
				proposer_name VARCHAR(150) DEFAULT '',
				time_slot VARCHAR(50) NOT NULL,
				activity TEXT NOT NULL,
				location VARCHAR(255) DEFAULT '',
				notes TEXT DEFAULT '',
				status VARCHAR(30) DEFAULT 'PENDING',
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				reviewed_at TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_rundown_proposals_trip_id ON open_trip_rundown_proposals (trip_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_payments (
				id VARCHAR(100) PRIMARY KEY,
				booking_code VARCHAR(50) UNIQUE NOT NULL,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				user_id VARCHAR(100) NOT NULL,
				full_name VARCHAR(150) DEFAULT '',
				phone_number VARCHAR(30) DEFAULT '',
				seats INT NOT NULL DEFAULT 1,
				amount DOUBLE PRECISION NOT NULL,
				payment_method VARCHAR(30) NOT NULL DEFAULT 'QRIS',
				status VARCHAR(30) NOT NULL DEFAULT 'PENDING_PAYMENT',
				qr_ticket_code VARCHAR(120) DEFAULT '',
				paid_at TIMESTAMP,
				redeemed_at TIMESTAMP,
				refunded_at TIMESTAMP,
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_payments_trip_id ON open_trip_payments(trip_id);`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_payments_user_id ON open_trip_payments(user_id);`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_arrival_reports (
				trip_id VARCHAR(100) PRIMARY KEY REFERENCES open_trips(id) ON DELETE CASCADE,
				host_user_id VARCHAR(100) NOT NULL,
				latitude DOUBLE PRECISION NOT NULL,
				longitude DOUBLE PRECISION NOT NULL,
				distance_meters DOUBLE PRECISION NOT NULL DEFAULT 0,
				notes TEXT NOT NULL DEFAULT '',
				photo_url TEXT DEFAULT '',
				status VARCHAR(40) NOT NULL DEFAULT 'PENDING_PARTICIPANT_CONFIRM',
				confirmed_by_user_id VARCHAR(100) DEFAULT '',
				confirmed_by_name VARCHAR(150) DEFAULT '',
				released_amount DOUBLE PRECISION NOT NULL DEFAULT 0,
				released_count INT NOT NULL DEFAULT 0,
				reported_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				confirmed_at TIMESTAMP
			);
		`)
		_, _ = db.Exec(`
			CREATE TABLE IF NOT EXISTS open_trip_readiness_items (
				id VARCHAR(100) PRIMARY KEY,
				trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
				sort_order INT NOT NULL DEFAULT 0,
				title VARCHAR(200) NOT NULL,
				description TEXT DEFAULT '',
				category VARCHAR(60) NOT NULL DEFAULT 'Logistik',
				is_done BOOLEAN NOT NULL DEFAULT FALSE,
				created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
				updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
			);
		`)
		_, _ = db.Exec(`CREATE INDEX IF NOT EXISTS idx_open_trip_readiness_trip_order ON open_trip_readiness_items (trip_id, sort_order);`)
	}
	return &postgresRepository{db: db}
}

func (r *postgresRepository) SaveCommunityPlace(p models.CommunityPlace) error {
	now := time.Now()
	if p.CreatedAt.IsZero() {
		p.CreatedAt = now
	}

	// Pastikan user ada di tabel users
	_, _ = r.db.Exec(`
		INSERT INTO users (id, phone_number, full_name, role, created_at)
		VALUES ($1, '628120000000', 'Kontributor Komunitas', 'tourist', NOW())
		ON CONFLICT (id) DO NOTHING;
	`, p.UserID)

	categoryID := "cat_dst_alam"
	if p.Category != "" {
		if len(p.Category) > 4 && p.Category[:4] == "cat_" {
			categoryID = p.Category
		} else {
			switch p.Category {
			case "Budaya", "budaya":
				categoryID = "cat_dst_budaya"
			case "Kuliner", "kuliner":
				categoryID = "cat_dst_kuliner"
			case "Bahari", "bahari":
				categoryID = "cat_dst_bahari"
			default:
				categoryID = "cat_dst_alam"
			}
		}
	}

	// Migrated to v2: new_tour
	_, err := r.db.Exec(`
		INSERT INTO new_tour (
			id, user_id, name, category_id, city_regency, description,
			latitude, longitude, tips_menjaga, is_sensitive, status, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12)
		ON CONFLICT (id) DO UPDATE SET
			name = EXCLUDED.name, description = EXCLUDED.description;
	`, p.ID, p.UserID, p.Name, categoryID, p.CityRegency, p.Description,
		p.Latitude, p.Longitude, p.TipsMenjaga, p.IsSensitive, p.Status, p.CreatedAt)

	return err
}

func (r *postgresRepository) GetCommunityPlaces() []models.CommunityPlace {
	// Migrated to v2: new_tour with categories join
	query := `
		SELECT n.id, n.user_id, n.name, COALESCE(c.name, 'Alam & Geopark'), n.city_regency, COALESCE(n.description, ''),
		       n.latitude, n.longitude, n.tips_menjaga, n.is_sensitive, n.status, n.created_at
		FROM new_tour n
		LEFT JOIN categories c ON n.category_id = c.id
		ORDER BY n.created_at DESC;
	`
	rows, err := r.db.Query(query)
	if err != nil {
		return []models.CommunityPlace{}
	}
	defer rows.Close()

	var results []models.CommunityPlace
	for rows.Next() {
		var p models.CommunityPlace
		if err := rows.Scan(
			&p.ID, &p.UserID, &p.Name, &p.Category, &p.CityRegency, &p.Description,
			&p.Latitude, &p.Longitude, &p.TipsMenjaga, &p.IsSensitive, &p.Status, &p.CreatedAt,
		); err == nil {
			results = append(results, p)
		}
	}
	return results
}

func (r *postgresRepository) SaveSharedTrip(trip models.SharedTrip) error {
	now := time.Now()
	if trip.CreatedAt.IsZero() {
		trip.CreatedAt = now
	}

	// Pastikan user ada di tabel users
	_, _ = r.db.Exec(`
		INSERT INTO users (id, phone_number, full_name, role, created_at)
		VALUES ($1, '628120000000', 'Inisiator Tebengan', 'tourist', NOW())
		ON CONFLICT (id) DO NOTHING;
	`, trip.UserID)

	// Migrated to v2: open_trips
	_, err := r.db.Exec(`
		INSERT INTO open_trips (
			id, user_id, title, destination_id, category, destination_route, departure_date,
			available_seats, cost_per_person, contact_wa, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11)
		ON CONFLICT (id) DO NOTHING;
	`, trip.ID, trip.UserID, trip.Title, trip.DestinationID, trip.Category, trip.DestinationRoute, trip.DepartureDate,
		trip.AvailableSeats, trip.CostPerPerson, trip.ContactWA, trip.CreatedAt)

	return err
}

func (r *postgresRepository) GetSharedTrips() []models.SharedTrip {
	// Migrated to v2: open_trips
	query := `
		SELECT id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		       available_seats, cost_per_person, contact_wa, created_at
		FROM open_trips
		ORDER BY departure_date ASC;
	`
	rows, err := r.db.Query(query)
	if err != nil {
		return []models.SharedTrip{}
	}
	defer rows.Close()

	var results []models.SharedTrip
	for rows.Next() {
		var t models.SharedTrip
		if err := rows.Scan(
			&t.ID, &t.UserID, &t.Title, &t.DestinationID, &t.Category, &t.DestinationRoute, &t.DepartureDate,
			&t.AvailableSeats, &t.CostPerPerson, &t.ContactWA, &t.CreatedAt,
		); err == nil {
			results = append(results, t)
		}
	}
	return results
}

func (r *postgresRepository) JoinSharedTrip(id, userID, fullName, phoneNumber string) (*models.SharedTrip, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	var seats int
	err = tx.QueryRow(`
		SELECT user_id, available_seats
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, id).Scan(&ownerID, &seats)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	if ownerID == userID {
		return nil, ErrHostCannotJoinOwnTrip
	}

	var exists int
	err = tx.QueryRow(`
		SELECT 1
		FROM open_trip_participants
		WHERE trip_id = $1 AND user_id = $2;
	`, id, userID).Scan(&exists)
	if err == nil {
		return nil, ErrAlreadyJoined
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	if seats <= 0 {
		return nil, ErrSharedTripFull
	}

	// Jika full_name atau phone_number kosong, coba ambil dari tabel users bila ada
	if fullName == "" || phoneNumber == "" {
		var dbFullName, dbPhone string
		if uErr := tx.QueryRow(`
			SELECT COALESCE(full_name, ''), COALESCE(phone_number, '')
			FROM users
			WHERE id = $1;
		`, userID).Scan(&dbFullName, &dbPhone); uErr == nil {
			if fullName == "" {
				fullName = dbFullName
			}
			if phoneNumber == "" {
				phoneNumber = dbPhone
			}
		}
	}

	var updated models.SharedTrip
	err = tx.QueryRow(`
		UPDATE open_trips
		SET available_seats = available_seats - 1
		WHERE id = $1 AND available_seats > 0
		RETURNING id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		          available_seats, cost_per_person, contact_wa, created_at;
	`, id).Scan(
		&updated.ID, &updated.UserID, &updated.Title, &updated.DestinationID, &updated.Category,
		&updated.DestinationRoute, &updated.DepartureDate, &updated.AvailableSeats,
		&updated.CostPerPerson, &updated.ContactWA, &updated.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripFull
		}
		return nil, err
	}

	_, err = tx.Exec(`
		INSERT INTO open_trip_participants (id, trip_id, user_id, full_name, phone_number, joined_at)
		VALUES ($1, $2, $3, $4, $5, $6);
	`, generateID("otp"), id, userID, fullName, phoneNumber, time.Now())
	if err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return &updated, nil
}

func (r *postgresRepository) DeleteSharedTrip(id, userID string) error {
	var ownerID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, id).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return ErrSharedTripNotFound
		}
		return err
	}

	if ownerID != userID {
		return ErrUnauthorizedDelete
	}

	res, err := r.db.Exec(`
		DELETE FROM open_trips
		WHERE id = $1 AND user_id = $2;
	`, id, userID)
	if err != nil {
		return err
	}
	if rows, err := res.RowsAffected(); err == nil && rows == 0 {
		return ErrSharedTripNotFound
	}
	return nil
}

func (r *postgresRepository) GetSharedTripRundownData(tripID string) (*SharedTripRundownResponse, error) {
	var hostUserID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	rundowns, err := r.queryRundowns(r.db, tripID)
	if err != nil {
		return nil, err
	}

	proposals := make([]models.OpenTripRundownProposal, 0)
	pRows, err := r.db.Query(`
		SELECT id, trip_id, proposer_id, COALESCE(proposer_name, ''), time_slot, activity,
		       COALESCE(location, ''), COALESCE(notes, ''), status, created_at, reviewed_at
		FROM open_trip_rundown_proposals
		WHERE trip_id = $1
		ORDER BY created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer pRows.Close()

	for pRows.Next() {
		var p models.OpenTripRundownProposal
		var reviewedAt sql.NullTime
		if scanErr := pRows.Scan(
			&p.ID, &p.TripID, &p.ProposerID, &p.ProposerName, &p.TimeSlot, &p.Activity,
			&p.Location, &p.Notes, &p.Status, &p.CreatedAt, &reviewedAt,
		); scanErr == nil {
			if reviewedAt.Valid {
				t := reviewedAt.Time
				p.ReviewedAt = &t
			}
			proposals = append(proposals, p)
		}
	}

	participants := make([]models.OpenTripParticipant, 0)
	partRows, err := r.db.Query(`
		SELECT id, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''), joined_at
		FROM open_trip_participants
		WHERE trip_id = $1
		ORDER BY joined_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer partRows.Close()

	for partRows.Next() {
		var part models.OpenTripParticipant
		if scanErr := partRows.Scan(
			&part.ID, &part.TripID, &part.UserID, &part.FullName, &part.PhoneNumber, &part.JoinedAt,
		); scanErr == nil {
			participants = append(participants, part)
		}
	}

	return &SharedTripRundownResponse{
		TripID:       tripID,
		HostUserID:   hostUserID,
		Rundown:      rundowns,
		Proposals:    proposals,
		Participants: participants,
	}, nil
}

type sqlQueryer interface {
	Query(query string, args ...any) (*sql.Rows, error)
}

func (r *postgresRepository) queryRundowns(q sqlQueryer, tripID string) ([]models.OpenTripRundown, error) {
	rundowns := make([]models.OpenTripRundown, 0)
	rows, err := q.Query(`
		SELECT id, trip_id, sort_order, time_slot, activity, COALESCE(location, ''), COALESCE(notes, ''),
		       COALESCE(status, 'Akan Datang'), created_at, updated_at
		FROM open_trip_rundowns
		WHERE trip_id = $1
		ORDER BY sort_order ASC, created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var item models.OpenTripRundown
		if scanErr := rows.Scan(
			&item.ID, &item.TripID, &item.SortOrder, &item.TimeSlot, &item.Activity,
			&item.Location, &item.Notes, &item.Status, &item.CreatedAt, &item.UpdatedAt,
		); scanErr == nil {
			rundowns = append(rundowns, item)
		}
	}
	return rundowns, nil
}

func (r *postgresRepository) ReplaceSharedTripRundown(tripID, userID string, items []models.OpenTripRundown) ([]models.OpenTripRundown, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID != userID {
		return nil, ErrUnauthorizedRundown
	}

	if _, err := tx.Exec(`DELETE FROM open_trip_rundowns WHERE trip_id = $1;`, tripID); err != nil {
		return nil, err
	}

	now := time.Now()
	saved := make([]models.OpenTripRundown, 0, len(items))
	for i, item := range items {
		if item.ID == "" {
			item.ID = generateID("rd")
		}
		item.TripID = tripID
		item.SortOrder = i + 1
		if item.Status == "" {
			item.Status = "Akan Datang"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now

		_, err = tx.Exec(`
			INSERT INTO open_trip_rundowns (
				id, trip_id, sort_order, time_slot, activity, location, notes, status, created_at, updated_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
		`, item.ID, item.TripID, item.SortOrder, item.TimeSlot, item.Activity,
			item.Location, item.Notes, item.Status, item.CreatedAt, item.UpdatedAt)
		if err != nil {
			return nil, err
		}
		saved = append(saved, item)
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return saved, nil
}

func (r *postgresRepository) CreateRundownProposal(tripID, userID string, proposal models.OpenTripRundownProposal) (*models.OpenTripRundownProposal, error) {
	var ownerID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID == userID {
		return nil, ErrHostCannotProposeRundown
	}

	var participantName string
	err = r.db.QueryRow(`
		SELECT COALESCE(full_name, '')
		FROM open_trip_participants
		WHERE trip_id = $1 AND user_id = $2;
	`, tripID, userID).Scan(&participantName)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrNotTripParticipant
		}
		return nil, err
	}

	if proposal.ID == "" {
		proposal.ID = generateID("prp")
	}
	proposal.TripID = tripID
	proposal.ProposerID = userID
	if proposal.ProposerName == "" {
		proposal.ProposerName = participantName
	}
	if proposal.ProposerName == "" {
		var dbFullName string
		if uErr := r.db.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, userID).Scan(&dbFullName); uErr == nil {
			proposal.ProposerName = dbFullName
		}
	}
	proposal.Status = "PENDING"
	if proposal.CreatedAt.IsZero() {
		proposal.CreatedAt = time.Now()
	}

	_, err = r.db.Exec(`
		INSERT INTO open_trip_rundown_proposals (
			id, trip_id, proposer_id, proposer_name, time_slot, activity, location, notes, status, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10);
	`, proposal.ID, proposal.TripID, proposal.ProposerID, proposal.ProposerName,
		proposal.TimeSlot, proposal.Activity, proposal.Location, proposal.Notes,
		proposal.Status, proposal.CreatedAt)
	if err != nil {
		return nil, err
	}

	return &proposal, nil
}

func (r *postgresRepository) ReviewRundownProposal(tripID, proposalID, userID, action string) (*models.OpenTripRundownProposal, []models.OpenTripRundown, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	if ownerID != userID {
		return nil, nil, ErrUnauthorizedReviewProposal
	}

	var p models.OpenTripRundownProposal
	var reviewedAt sql.NullTime
	err = tx.QueryRow(`
		SELECT id, trip_id, proposer_id, COALESCE(proposer_name, ''), time_slot, activity,
		       COALESCE(location, ''), COALESCE(notes, ''), status, created_at, reviewed_at
		FROM open_trip_rundown_proposals
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, proposalID, tripID).Scan(
		&p.ID, &p.TripID, &p.ProposerID, &p.ProposerName, &p.TimeSlot, &p.Activity,
		&p.Location, &p.Notes, &p.Status, &p.CreatedAt, &reviewedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrProposalNotFound
		}
		return nil, nil, err
	}
	if p.Status != "PENDING" {
		return nil, nil, ErrProposalAlreadyReviewed
	}

	now := time.Now()
	if action == "approve" {
		var maxOrder int
		if err := tx.QueryRow(`
			SELECT COALESCE(MAX(sort_order), 0)
			FROM open_trip_rundowns
			WHERE trip_id = $1;
		`, tripID).Scan(&maxOrder); err != nil {
			return nil, nil, err
		}

		_, err = tx.Exec(`
			INSERT INTO open_trip_rundowns (
				id, trip_id, sort_order, time_slot, activity, location, notes, status, created_at, updated_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, 'Akan Datang', $8, $8);
		`, generateID("rd"), tripID, maxOrder+1, p.TimeSlot, p.Activity, p.Location, p.Notes, now)
		if err != nil {
			return nil, nil, err
		}
		p.Status = "APPROVED"
	} else {
		p.Status = "REJECTED"
	}

	_, err = tx.Exec(`
		UPDATE open_trip_rundown_proposals
		SET status = $1, reviewed_at = $2
		WHERE id = $3 AND trip_id = $4;
	`, p.Status, now, proposalID, tripID)
	if err != nil {
		return nil, nil, err
	}
	p.ReviewedAt = &now

	rundowns, err := r.queryRundowns(tx, tripID)
	if err != nil {
		return nil, nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &p, rundowns, nil
}

func (r *postgresRepository) GetSharedTripByID(id string) (*models.SharedTrip, []models.OpenTripParticipant, error) {
	var t models.SharedTrip
	err := r.db.QueryRow(`
		SELECT id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		       available_seats, cost_per_person, contact_wa, created_at
		FROM open_trips
		WHERE id = $1;
	`, id).Scan(
		&t.ID, &t.UserID, &t.Title, &t.DestinationID, &t.Category, &t.DestinationRoute, &t.DepartureDate,
		&t.AvailableSeats, &t.CostPerPerson, &t.ContactWA, &t.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}

	participants := make([]models.OpenTripParticipant, 0)
	rows, err := r.db.Query(`
		SELECT user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''), joined_at
		FROM open_trip_participants
		WHERE trip_id = $1
		ORDER BY joined_at ASC;
	`, id)
	if err == nil {
		defer rows.Close()
		for rows.Next() {
			var p models.OpenTripParticipant
			if scanErr := rows.Scan(&p.UserID, &p.FullName, &p.PhoneNumber, &p.JoinedAt); scanErr == nil {
				participants = append(participants, p)
			}
		}
	}

	return &t, participants, nil
}

func (r *postgresRepository) UpdateSharedTrip(trip models.SharedTrip, userID string) (*models.SharedTrip, error) {
	var ownerID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, trip.ID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID != userID {
		return nil, ErrUnauthorizedUpdate
	}

	var updated models.SharedTrip
	err = r.db.QueryRow(`
		UPDATE open_trips
		SET title = $2,
		    destination_id = $3,
		    category = $4,
		    destination_route = $5,
		    departure_date = $6,
		    available_seats = $7,
		    cost_per_person = $8,
		    contact_wa = $9
		WHERE id = $1 AND user_id = $10
		RETURNING id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		          available_seats, cost_per_person, contact_wa, created_at;
	`, trip.ID, trip.Title, trip.DestinationID, trip.Category, trip.DestinationRoute,
		trip.DepartureDate, trip.AvailableSeats, trip.CostPerPerson, trip.ContactWA, userID).Scan(
		&updated.ID, &updated.UserID, &updated.Title, &updated.DestinationID, &updated.Category,
		&updated.DestinationRoute, &updated.DepartureDate, &updated.AvailableSeats,
		&updated.CostPerPerson, &updated.ContactWA, &updated.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	return &updated, nil
}

type sqlScanner interface {
	Scan(dest ...any) error
}

func scanOpenTripPayment(s sqlScanner) (models.OpenTripPayment, error) {
	var p models.OpenTripPayment
	var paidAt, redeemedAt, refundedAt sql.NullTime
	err := s.Scan(
		&p.ID, &p.BookingCode, &p.TripID, &p.UserID, &p.FullName, &p.PhoneNumber,
		&p.Seats, &p.Amount, &p.PaymentMethod, &p.Status, &p.QRTicketCode,
		&paidAt, &redeemedAt, &refundedAt, &p.CreatedAt,
	)
	if err != nil {
		return p, err
	}
	if paidAt.Valid {
		t := paidAt.Time
		p.PaidAt = &t
	}
	if redeemedAt.Valid {
		t := redeemedAt.Time
		p.RedeemedAt = &t
	}
	if refundedAt.Valid {
		t := refundedAt.Time
		p.RefundedAt = &t
	}
	return p, nil
}

func (r *postgresRepository) CreateOpenTripPayment(tripID string, payment models.OpenTripPayment) (*models.OpenTripPayment, error) {
	var ownerID string
	var availableSeats int
	var costPerPerson float64
	err := r.db.QueryRow(`
		SELECT user_id, available_seats, cost_per_person
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&ownerID, &availableSeats, &costPerPerson)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID == payment.UserID {
		return nil, ErrHostCannotPayOwnTrip
	}

	var exists int
	err = r.db.QueryRow(`
		SELECT 1
		FROM open_trip_payments
		WHERE trip_id = $1 AND user_id = $2 AND status IN ('ESCROW_LOCKED', 'RELEASED')
		LIMIT 1;
	`, tripID, payment.UserID).Scan(&exists)
	if err == nil {
		return nil, ErrAlreadyJoined
	}
	if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	if payment.Seats > availableSeats {
		return nil, ErrSharedTripFull
	}

	if payment.FullName == "" || payment.PhoneNumber == "" {
		var dbFullName, dbPhone string
		if uErr := r.db.QueryRow(`
			SELECT COALESCE(full_name, ''), COALESCE(phone_number, '')
			FROM users
			WHERE id = $1;
		`, payment.UserID).Scan(&dbFullName, &dbPhone); uErr == nil {
			if payment.FullName == "" {
				payment.FullName = dbFullName
			}
			if payment.PhoneNumber == "" {
				payment.PhoneNumber = dbPhone
			}
		}
	}

	payment.ID = generateID("pay")
	payment.BookingCode = generateBookingCode()
	payment.TripID = tripID
	payment.Amount = costPerPerson * float64(payment.Seats)
	payment.Status = PaymentStatusPending
	payment.QRTicketCode = ""
	payment.PaidAt = nil
	payment.RedeemedAt = nil
	payment.RefundedAt = nil
	payment.CreatedAt = time.Now()

	_, err = r.db.Exec(`
		INSERT INTO open_trip_payments (
			id, booking_code, trip_id, user_id, full_name, phone_number,
			seats, amount, payment_method, status, qr_ticket_code, created_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9, $10, $11, $12);
	`, payment.ID, payment.BookingCode, payment.TripID, payment.UserID, payment.FullName, payment.PhoneNumber,
		payment.Seats, payment.Amount, payment.PaymentMethod, payment.Status, payment.QRTicketCode, payment.CreatedAt)
	if err != nil {
		return nil, err
	}

	return &payment, nil
}

func (r *postgresRepository) ConfirmOpenTripPayment(tripID, paymentID, userID string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var availableSeats int
	err = tx.QueryRow(`
		SELECT available_seats
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&availableSeats)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}

	p, err := scanOpenTripPayment(tx.QueryRow(`
		SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
		       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
		       paid_at, redeemed_at, refunded_at, created_at
		FROM open_trip_payments
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, paymentID, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrPaymentNotFound
		}
		return nil, nil, err
	}

	if p.UserID != userID {
		return nil, nil, ErrPaymentUnauthorized
	}
	if p.Status != PaymentStatusPending {
		return nil, nil, ErrPaymentAlreadyProcessed
	}
	if availableSeats < p.Seats {
		return nil, nil, ErrSharedTripFull
	}

	var updatedTrip models.SharedTrip
	err = tx.QueryRow(`
		UPDATE open_trips
		SET available_seats = available_seats - $2
		WHERE id = $1 AND available_seats >= $2
		RETURNING id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		          available_seats, cost_per_person, contact_wa, created_at;
	`, tripID, p.Seats).Scan(
		&updatedTrip.ID, &updatedTrip.UserID, &updatedTrip.Title, &updatedTrip.DestinationID, &updatedTrip.Category,
		&updatedTrip.DestinationRoute, &updatedTrip.DepartureDate, &updatedTrip.AvailableSeats,
		&updatedTrip.CostPerPerson, &updatedTrip.ContactWA, &updatedTrip.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripFull
		}
		return nil, nil, err
	}

	now := time.Now()
	_, err = tx.Exec(`
		INSERT INTO open_trip_participants (id, trip_id, user_id, full_name, phone_number, joined_at)
		VALUES ($1, $2, $3, $4, $5, $6)
		ON CONFLICT (trip_id, user_id) DO NOTHING;
	`, generateID("otp"), tripID, p.UserID, p.FullName, p.PhoneNumber, now)
	if err != nil {
		return nil, nil, err
	}

	qrCode := buildQRTicketCode(tripID, p.BookingCode)
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, qr_ticket_code = $2, paid_at = $3
		WHERE id = $4 AND trip_id = $5;
	`, PaymentStatusEscrowLocked, qrCode, now, paymentID, tripID)
	if err != nil {
		return nil, nil, err
	}

	p.Status = PaymentStatusEscrowLocked
	p.QRTicketCode = qrCode
	p.PaidAt = &now

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &p, &updatedTrip, nil
}

func (r *postgresRepository) RedeemOpenTripEscrow(tripID, paymentID, userID, qrTicketCode string) (*models.OpenTripPayment, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	p, err := scanOpenTripPayment(tx.QueryRow(`
		SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
		       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
		       paid_at, redeemed_at, refunded_at, created_at
		FROM open_trip_payments
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, paymentID, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrPaymentNotFound
		}
		return nil, err
	}

	if ownerID != userID {
		return nil, ErrUnauthorizedRedeem
	}
	if p.Status != PaymentStatusEscrowLocked {
		return nil, ErrPaymentNotEscrowLocked
	}
	if strings.TrimSpace(qrTicketCode) != p.QRTicketCode {
		return nil, ErrInvalidQRTicketCode
	}

	now := time.Now()
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, redeemed_at = $2
		WHERE id = $3 AND trip_id = $4;
	`, PaymentStatusReleased, now, paymentID, tripID)
	if err != nil {
		return nil, err
	}

	p.Status = PaymentStatusReleased
	p.RedeemedAt = &now

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return &p, nil
}

func (r *postgresRepository) RefundOpenTripPayment(tripID, paymentID, userID, reason string) (*models.OpenTripPayment, *models.SharedTrip, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var trip models.SharedTrip
	err = tx.QueryRow(`
		SELECT id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		       available_seats, cost_per_person, contact_wa, created_at
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(
		&trip.ID, &trip.UserID, &trip.Title, &trip.DestinationID, &trip.Category,
		&trip.DestinationRoute, &trip.DepartureDate, &trip.AvailableSeats,
		&trip.CostPerPerson, &trip.ContactWA, &trip.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}

	p, err := scanOpenTripPayment(tx.QueryRow(`
		SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
		       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
		       paid_at, redeemed_at, refunded_at, created_at
		FROM open_trip_payments
		WHERE id = $1 AND trip_id = $2
		FOR UPDATE;
	`, paymentID, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrPaymentNotFound
		}
		return nil, nil, err
	}

	if p.UserID != userID && trip.UserID != userID {
		return nil, nil, ErrPaymentUnauthorized
	}
	if p.Status == PaymentStatusReleased || p.Status == PaymentStatusRefunded {
		return nil, nil, ErrPaymentCannotRefund
	}

	if p.Status == PaymentStatusEscrowLocked {
		err = tx.QueryRow(`
			UPDATE open_trips
			SET available_seats = available_seats + $2
			WHERE id = $1
			RETURNING id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
			          available_seats, cost_per_person, contact_wa, created_at;
		`, tripID, p.Seats).Scan(
			&trip.ID, &trip.UserID, &trip.Title, &trip.DestinationID, &trip.Category,
			&trip.DestinationRoute, &trip.DepartureDate, &trip.AvailableSeats,
			&trip.CostPerPerson, &trip.ContactWA, &trip.CreatedAt,
		)
		if err != nil {
			return nil, nil, err
		}

		_, err = tx.Exec(`
			DELETE FROM open_trip_participants
			WHERE trip_id = $1 AND user_id = $2;
		`, tripID, p.UserID)
		if err != nil {
			return nil, nil, err
		}
	}

	now := time.Now()
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, refunded_at = $2
		WHERE id = $3 AND trip_id = $4;
	`, PaymentStatusRefunded, now, paymentID, tripID)
	if err != nil {
		return nil, nil, err
	}

	p.Status = PaymentStatusRefunded
	p.RefundedAt = &now

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &p, &trip, nil
}

func (r *postgresRepository) ListOpenTripPayments(tripID, userID string) ([]models.OpenTripPayment, error) {
	var hostUserID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	var rows *sql.Rows
	if userID != "" && userID != hostUserID {
		rows, err = r.db.Query(`
			SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
			       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
			       paid_at, redeemed_at, refunded_at, created_at
			FROM open_trip_payments
			WHERE trip_id = $1 AND user_id = $2
			ORDER BY created_at ASC;
		`, tripID, userID)
	} else {
		rows, err = r.db.Query(`
			SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
			       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
			       paid_at, redeemed_at, refunded_at, created_at
			FROM open_trip_payments
			WHERE trip_id = $1
			ORDER BY created_at ASC;
		`, tripID)
	}
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	results := make([]models.OpenTripPayment, 0)
	for rows.Next() {
		p, scanErr := scanOpenTripPayment(rows)
		if scanErr == nil {
			results = append(results, p)
		}
	}
	return results, nil
}

func (r *postgresRepository) GetUserOpenTripParticipation(userID string) ([]string, []models.OpenTripPayment, error) {
	tripSet := make(map[string]struct{})

	partRows, err := r.db.Query(`
		SELECT DISTINCT trip_id
		FROM open_trip_participants
		WHERE user_id = $1;
	`, userID)
	if err != nil {
		return nil, nil, err
	}
	defer partRows.Close()

	for partRows.Next() {
		var tripID string
		if scanErr := partRows.Scan(&tripID); scanErr == nil && tripID != "" {
			tripSet[tripID] = struct{}{}
		}
	}
	if err := partRows.Err(); err != nil {
		return nil, nil, err
	}

	payRows, err := r.db.Query(`
		SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
		       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
		       paid_at, redeemed_at, refunded_at, created_at
		FROM open_trip_payments
		WHERE user_id = $1 AND status IN ('ESCROW_LOCKED', 'RELEASED')
		ORDER BY created_at DESC;
	`, userID)
	if err != nil {
		return nil, nil, err
	}
	defer payRows.Close()

	activePayments := make([]models.OpenTripPayment, 0)
	for payRows.Next() {
		p, scanErr := scanOpenTripPayment(payRows)
		if scanErr == nil {
			activePayments = append(activePayments, p)
			if p.TripID != "" {
				tripSet[p.TripID] = struct{}{}
			}
		}
	}
	if err := payRows.Err(); err != nil {
		return nil, nil, err
	}

	joinedTripIDs := make([]string, 0, len(tripSet))
	for tripID := range tripSet {
		joinedTripIDs = append(joinedTripIDs, tripID)
	}
	sort.Strings(joinedTripIDs)

	return joinedTripIDs, activePayments, nil
}

func scanHostArrivalReport(s sqlScanner) (models.OpenTripArrivalReport, error) {
	var rep models.OpenTripArrivalReport
	var confirmedAt sql.NullTime
	err := s.Scan(
		&rep.TripID, &rep.HostUserID, &rep.Latitude, &rep.Longitude, &rep.DistanceMeters,
		&rep.Notes, &rep.PhotoURL, &rep.Status, &rep.ConfirmedByUserID, &rep.ConfirmedByName,
		&rep.ReleasedAmount, &rep.ReleasedCount, &rep.ReportedAt, &confirmedAt,
	)
	if err != nil {
		return rep, err
	}
	if confirmedAt.Valid {
		t := confirmedAt.Time
		rep.ConfirmedAt = &t
	}
	return rep, nil
}

func (r *postgresRepository) UpsertHostArrivalReport(report models.OpenTripArrivalReport) (*models.OpenTripArrivalReport, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, report.TripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if ownerID != report.HostUserID {
		return nil, ErrUnauthorizedHostArrival
	}

	var existingStatus string
	err = tx.QueryRow(`
		SELECT status
		FROM open_trip_arrival_reports
		WHERE trip_id = $1
		FOR UPDATE;
	`, report.TripID).Scan(&existingStatus)
	if err == nil {
		if existingStatus == ArrivalStatusReleased {
			return nil, ErrArrivalAlreadyReleased
		}
	} else if !errors.Is(err, sql.ErrNoRows) {
		return nil, err
	}

	if report.ReportedAt.IsZero() {
		report.ReportedAt = time.Now()
	}
	report.Status = ArrivalStatusPendingConfirm
	report.ConfirmedByUserID = ""
	report.ConfirmedByName = ""
	report.ReleasedAmount = 0
	report.ReleasedCount = 0
	report.ConfirmedAt = nil

	_, err = tx.Exec(`
		INSERT INTO open_trip_arrival_reports (
			trip_id, host_user_id, latitude, longitude, distance_meters, notes, photo_url,
			status, confirmed_by_user_id, confirmed_by_name, released_amount, released_count,
			reported_at, confirmed_at
		) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, '', '', 0, 0, $9, NULL)
		ON CONFLICT (trip_id) DO UPDATE SET
			host_user_id = EXCLUDED.host_user_id,
			latitude = EXCLUDED.latitude,
			longitude = EXCLUDED.longitude,
			distance_meters = EXCLUDED.distance_meters,
			notes = EXCLUDED.notes,
			photo_url = EXCLUDED.photo_url,
			status = EXCLUDED.status,
			confirmed_by_user_id = '',
			confirmed_by_name = '',
			released_amount = 0,
			released_count = 0,
			reported_at = EXCLUDED.reported_at,
			confirmed_at = NULL;
	`, report.TripID, report.HostUserID, report.Latitude, report.Longitude, report.DistanceMeters,
		report.Notes, report.PhotoURL, report.Status, report.ReportedAt)
	if err != nil {
		return nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}
	return &report, nil
}

func (r *postgresRepository) ConfirmHostArrival(tripID, userID, fullName string) (*models.OpenTripArrivalReport, []models.OpenTripPayment, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var ownerID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&ownerID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, err
	}
	if ownerID == userID {
		return nil, nil, ErrHostCannotConfirmOwnArrival
	}

	payRows, err := tx.Query(`
		SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
		       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
		       paid_at, redeemed_at, refunded_at, created_at
		FROM open_trip_payments
		WHERE trip_id = $1
		ORDER BY created_at ASC
		FOR UPDATE;
	`, tripID)
	if err != nil {
		return nil, nil, err
	}

	var allPayments []models.OpenTripPayment
	hasEscrowLocked := false
	hasReleased := false
	var fallbackPayName string
	for payRows.Next() {
		p, scanErr := scanOpenTripPayment(payRows)
		if scanErr != nil {
			_ = payRows.Close()
			return nil, nil, scanErr
		}
		allPayments = append(allPayments, p)
		if p.UserID == userID {
			if p.Status == PaymentStatusEscrowLocked {
				hasEscrowLocked = true
			} else if p.Status == PaymentStatusReleased {
				hasReleased = true
			}
			if fallbackPayName == "" && p.FullName != "" {
				fallbackPayName = p.FullName
			}
		}
	}
	if rowsErr := payRows.Err(); rowsErr != nil {
		_ = payRows.Close()
		return nil, nil, rowsErr
	}
	_ = payRows.Close()

	if !hasEscrowLocked && !hasReleased {
		return nil, nil, ErrParticipantNotEscrowLocked
	}

	report, err := scanHostArrivalReport(tx.QueryRow(`
		SELECT trip_id, host_user_id, latitude, longitude, distance_meters, notes, COALESCE(photo_url, ''),
		       status, COALESCE(confirmed_by_user_id, ''), COALESCE(confirmed_by_name, ''),
		       released_amount, released_count, reported_at, confirmed_at
		FROM open_trip_arrival_reports
		WHERE trip_id = $1
		FOR UPDATE;
	`, tripID))
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, ErrHostArrivalNotSubmitted
		}
		return nil, nil, err
	}
	if report.Status == ArrivalStatusReleased {
		return nil, nil, ErrHostArrivalAlreadyConfirmed
	}
	if !hasEscrowLocked {
		return nil, nil, ErrParticipantNotEscrowLocked
	}

	if fullName == "" {
		var dbFullName string
		if uErr := tx.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, userID).Scan(&dbFullName); uErr == nil && dbFullName != "" {
			fullName = dbFullName
		}
	}
	if fullName == "" {
		fullName = fallbackPayName
	}
	if fullName == "" {
		var partName string
		if pErr := tx.QueryRow(`
			SELECT COALESCE(full_name, '')
			FROM open_trip_participants
			WHERE trip_id = $1 AND user_id = $2;
		`, tripID, userID).Scan(&partName); pErr == nil && partName != "" {
			fullName = partName
		}
	}

	now := time.Now()
	_, err = tx.Exec(`
		UPDATE open_trip_payments
		SET status = $1, redeemed_at = $2
		WHERE trip_id = $3 AND status = $4;
	`, PaymentStatusReleased, now, tripID, PaymentStatusEscrowLocked)
	if err != nil {
		return nil, nil, err
	}

	updatedPayments := make([]models.OpenTripPayment, 0)
	var totalReleased float64
	for _, p := range allPayments {
		if p.Status == PaymentStatusEscrowLocked {
			p.Status = PaymentStatusReleased
			t := now
			p.RedeemedAt = &t
			totalReleased += p.Amount
			updatedPayments = append(updatedPayments, p)
		}
	}

	report.Status = ArrivalStatusReleased
	report.ConfirmedByUserID = userID
	report.ConfirmedByName = fullName
	report.ReleasedAmount = totalReleased
	report.ReleasedCount = len(updatedPayments)
	report.ConfirmedAt = &now

	_, err = tx.Exec(`
		UPDATE open_trip_arrival_reports
		SET status = $1, confirmed_by_user_id = $2, confirmed_by_name = $3,
		    released_amount = $4, released_count = $5, confirmed_at = $6
		WHERE trip_id = $7;
	`, report.Status, report.ConfirmedByUserID, report.ConfirmedByName,
		report.ReleasedAmount, report.ReleasedCount, report.ConfirmedAt, tripID)
	if err != nil {
		return nil, nil, err
	}

	if err := tx.Commit(); err != nil {
		return nil, nil, err
	}

	return &report, updatedPayments, nil
}

func (r *postgresRepository) GetHostArrivalData(tripID string) (*models.SharedTrip, *models.OpenTripArrivalReport, []models.OpenTripPayment, error) {
	var trip models.SharedTrip
	err := r.db.QueryRow(`
		SELECT id, user_id, title, COALESCE(destination_id, ''), COALESCE(category, ''), destination_route, departure_date,
		       available_seats, cost_per_person, contact_wa, created_at
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(
		&trip.ID, &trip.UserID, &trip.Title, &trip.DestinationID, &trip.Category, &trip.DestinationRoute, &trip.DepartureDate,
		&trip.AvailableSeats, &trip.CostPerPerson, &trip.ContactWA, &trip.CreatedAt,
	)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, nil, nil, ErrSharedTripNotFound
		}
		return nil, nil, nil, err
	}

	var reportPtr *models.OpenTripArrivalReport
	rep, repErr := scanHostArrivalReport(r.db.QueryRow(`
		SELECT trip_id, host_user_id, latitude, longitude, distance_meters, notes, COALESCE(photo_url, ''),
		       status, COALESCE(confirmed_by_user_id, ''), COALESCE(confirmed_by_name, ''),
		       released_amount, released_count, reported_at, confirmed_at
		FROM open_trip_arrival_reports
		WHERE trip_id = $1;
	`, tripID))
	if repErr == nil {
		reportPtr = &rep
	} else if !errors.Is(repErr, sql.ErrNoRows) {
		return nil, nil, nil, repErr
	}

	payRows, err := r.db.Query(`
		SELECT id, booking_code, trip_id, user_id, COALESCE(full_name, ''), COALESCE(phone_number, ''),
		       seats, amount, payment_method, status, COALESCE(qr_ticket_code, ''),
		       paid_at, redeemed_at, refunded_at, created_at
		FROM open_trip_payments
		WHERE trip_id = $1
		ORDER BY created_at ASC;
	`, tripID)
	if err != nil {
		return nil, nil, nil, err
	}
	defer payRows.Close()

	payments := make([]models.OpenTripPayment, 0)
	for payRows.Next() {
		p, scanErr := scanOpenTripPayment(payRows)
		if scanErr != nil {
			return nil, nil, nil, scanErr
		}
		payments = append(payments, p)
	}
	if err := payRows.Err(); err != nil {
		return nil, nil, nil, err
	}

	return &trip, reportPtr, payments, nil
}

func (r *postgresRepository) GetSharedTripReadiness(tripID string) (*SharedTripReadinessResponse, error) {
	var hostUserID string
	err := r.db.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}

	items := make([]models.OpenTripReadinessItem, 0)
	rows, err := r.db.Query(`
		SELECT id, trip_id, sort_order, title, COALESCE(description, ''),
		       COALESCE(category, 'Logistik'), is_done, created_at, updated_at
		FROM open_trip_readiness_items
		WHERE trip_id = $1
		ORDER BY sort_order ASC, created_at ASC;
	`, tripID)
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	for rows.Next() {
		var item models.OpenTripReadinessItem
		if scanErr := rows.Scan(
			&item.ID, &item.TripID, &item.SortOrder, &item.Title,
			&item.Description, &item.Category, &item.IsDone,
			&item.CreatedAt, &item.UpdatedAt,
		); scanErr != nil {
			return nil, scanErr
		}
		items = append(items, item)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}

	return &SharedTripReadinessResponse{
		TripID:     tripID,
		HostUserID: hostUserID,
		Readiness:  items,
		Summary:    computeReadinessSummary(items),
	}, nil
}

func (r *postgresRepository) ReplaceSharedTripReadiness(tripID, userID string, items []models.OpenTripReadinessItem) ([]models.OpenTripReadinessItem, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return nil, err
	}
	defer func() { _ = tx.Rollback() }()

	var hostUserID string
	err = tx.QueryRow(`
		SELECT user_id
		FROM open_trips
		WHERE id = $1
		FOR UPDATE;
	`, tripID).Scan(&hostUserID)
	if err != nil {
		if errors.Is(err, sql.ErrNoRows) {
			return nil, ErrSharedTripNotFound
		}
		return nil, err
	}
	if hostUserID != userID {
		return nil, ErrUnauthorizedReadiness
	}

	if _, err := tx.Exec(`DELETE FROM open_trip_readiness_items WHERE trip_id = $1;`, tripID); err != nil {
		return nil, err
	}

	now := time.Now()
	saved := make([]models.OpenTripReadinessItem, 0, len(items))
	for i, item := range items {
		if strings.TrimSpace(item.ID) == "" {
			item.ID = generateID("rdy")
		}
		item.TripID = tripID
		item.SortOrder = i
		if strings.TrimSpace(item.Category) == "" {
			item.Category = "Logistik"
		}
		if item.CreatedAt.IsZero() {
			item.CreatedAt = now
		}
		item.UpdatedAt = now

		_, err = tx.Exec(`
			INSERT INTO open_trip_readiness_items (
				id, trip_id, sort_order, title, description, category, is_done, created_at, updated_at
			) VALUES ($1, $2, $3, $4, $5, $6, $7, $8, $9);
		`, item.ID, item.TripID, item.SortOrder, item.Title, item.Description,
			item.Category, item.IsDone, item.CreatedAt, item.UpdatedAt)
		if err != nil {
			return nil, err
		}
		saved = append(saved, item)
	}

	if err := tx.Commit(); err != nil {
		return nil, err
	}

	return saved, nil
}
