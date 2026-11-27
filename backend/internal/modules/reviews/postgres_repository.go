package reviews

import (
	"database/sql"
	"encoding/json"
	"errors"
	"fmt"
	"log"
	"strings"
	"time"
	"unicode/utf8"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

type postgresRepository struct {
	db *sql.DB
}

// NewPostgresRepository membuat repositori destination_reviews berbasis PostgreSQL (Supabase)
func NewPostgresRepository(db *sql.DB) Repository {
	repo := &postgresRepository{db: db}
	repo.ensureTables()
	return repo
}

func (r *postgresRepository) ensureTables() {
	if r.db == nil {
		return
	}

	ddl := `
		ALTER TABLE IF EXISTS destination_reviews
			ADD COLUMN IF NOT EXISTS author_badge VARCHAR(100) NOT NULL DEFAULT 'Wisatawan WISGO',
			ADD COLUMN IF NOT EXISTS tags JSONB NOT NULL DEFAULT '[]'::jsonb,
			ADD COLUMN IF NOT EXISTS helpful_count INT NOT NULL DEFAULT 0,
			ADD COLUMN IF NOT EXISTS is_important BOOLEAN NOT NULL DEFAULT FALSE,
			ADD COLUMN IF NOT EXISTS is_hidden BOOLEAN NOT NULL DEFAULT FALSE,
			ADD COLUMN IF NOT EXISTS admin_moderation_reason TEXT NOT NULL DEFAULT '';

		CREATE INDEX IF NOT EXISTS idx_destination_reviews_public
			ON destination_reviews (destination_id, is_hidden, is_important DESC, created_at DESC);

		CREATE TABLE IF NOT EXISTS destination_review_helpfuls (
			review_id VARCHAR(64) NOT NULL REFERENCES destination_reviews(id) ON DELETE CASCADE,
			user_id VARCHAR(64) NOT NULL,
			created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
			PRIMARY KEY (review_id, user_id)
		);
	`
	if _, err := r.db.Exec(ddl); err != nil {
		log.Printf("[Reviews WARN] Gagal memastikan DDL destination_reviews: %v", err)
	}
}

const reviewSelectColumns = `
	r.id,
	r.destination_id,
	COALESCE(d.name, ''),
	r.user_id,
	COALESCE(NULLIF(TRIM(u.full_name), ''), 'Wisatawan WISGO'),
	COALESCE(NULLIF(TRIM(r.author_badge), ''), 'Wisatawan WISGO'),
	COALESCE(r.stemp_visit_id, ''),
	r.rating,
	r.review_comment,
	COALESCE(r.photo_url, ''),
	COALESCE(r.tags, '[]'::jsonb),
	r.helpful_count,
	r.is_gps_verified,
	r.is_important,
	r.is_hidden,
	COALESCE(r.admin_moderation_reason, ''),
	sv.checked_in_at,
	r.created_at
`

type rowScanner interface {
	Scan(dest ...interface{}) error
}

func scanReviewRow(scanner rowScanner) (models.DestinationReview, error) {
	var rev models.DestinationReview
	var tagsBytes []byte
	var visitedAt sql.NullTime

	err := scanner.Scan(
		&rev.ID,
		&rev.DestinationID,
		&rev.DestinationName,
		&rev.UserID,
		&rev.UserName,
		&rev.AuthorBadge,
		&rev.StempVisitID,
		&rev.Rating,
		&rev.ReviewComment,
		&rev.PhotoURL,
		&tagsBytes,
		&rev.HelpfulCount,
		&rev.IsGPSVerified,
		&rev.IsImportant,
		&rev.IsHidden,
		&rev.AdminModerationReason,
		&visitedAt,
		&rev.CreatedAt,
	)
	if err != nil {
		return models.DestinationReview{}, err
	}

	rev.RawText = rev.ReviewComment
	rev.CharacterCount = utf8.RuneCountInString(rev.ReviewComment)
	if len(tagsBytes) > 0 {
		if unmarshalErr := json.Unmarshal(tagsBytes, &rev.Tags); unmarshalErr != nil {
			rev.Tags = []string{}
		}
	}
	if rev.Tags == nil {
		rev.Tags = []string{}
	}
	if visitedAt.Valid {
		t := visitedAt.Time.UTC()
		rev.VisitedAt = &t
	}
	return rev, nil
}

func (r *postgresRepository) CreateReview(rev models.DestinationReview) (models.DestinationReview, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return models.DestinationReview{}, err
	}
	defer func() { _ = tx.Rollback() }()

	// Pastikan destinasi ada di DB (lindungi FK)
	var destName string
	err = tx.QueryRow(`SELECT COALESCE(name, '') FROM destinations WHERE id = $1;`, rev.DestinationID).Scan(&destName)
	if errors.Is(err, sql.ErrNoRows) {
		return models.DestinationReview{}, ErrReviewDestinationNotFound
	}
	if err != nil {
		return models.DestinationReview{}, err
	}

	// Pastikan pengguna ada di DB (lindungi FK users)
	var dbUserName string
	err = tx.QueryRow(`SELECT COALESCE(full_name, '') FROM users WHERE id = $1;`, rev.UserID).Scan(&dbUserName)
	if errors.Is(err, sql.ErrNoRows) {
		return models.DestinationReview{}, ErrReviewUserNotFound
	}
	if err != nil {
		return models.DestinationReview{}, err
	}

	resolvedUserName := strings.TrimSpace(dbUserName)
	if resolvedUserName == "" {
		resolvedUserName = strings.TrimSpace(rev.UserName)
		if resolvedUserName != "" {
			_, _ = tx.Exec(`UPDATE users SET full_name = $2 WHERE id = $1 AND COALESCE(TRIM(full_name), '') = '';`, rev.UserID, resolvedUserName)
		} else {
			resolvedUserName = "Wisatawan WISGO"
		}
	}

	// Cari stempel check-in GPS yang belum pernah dipakai untuk ulasan (Hybrid GPS)
	var nullStampID sql.NullString
	var checkedInAt sql.NullTime
	var isGPSVerified bool

	var foundStampID string
	var foundCheckedAt time.Time
	err = tx.QueryRow(`
		SELECT sv.id, sv.checked_in_at
		FROM stemp_visit sv
		WHERE sv.user_id = $1
		  AND sv.destination_id = $2
		  AND COALESCE(sv.is_gps_valid, TRUE) = TRUE
		  AND NOT EXISTS (
		      SELECT 1 FROM destination_reviews dr
		      WHERE dr.stemp_visit_id = sv.id
		  )
		ORDER BY sv.checked_in_at DESC
		LIMIT 1
		FOR UPDATE OF sv;
	`, rev.UserID, rev.DestinationID).Scan(&foundStampID, &foundCheckedAt)
	if err == nil {
		nullStampID = sql.NullString{String: foundStampID, Valid: true}
		checkedInAt = sql.NullTime{Time: foundCheckedAt.UTC(), Valid: true}
		isGPSVerified = true
	} else if !errors.Is(err, sql.ErrNoRows) {
		return models.DestinationReview{}, err
	}

	now := time.Now().UTC()
	reviewID := rev.ID
	if reviewID == "" {
		reviewID = fmt.Sprintf("rev-%d", now.UnixNano())
	}
	badge := strings.TrimSpace(rev.AuthorBadge)
	if badge == "" {
		badge = "Wisatawan WISGO"
	}

	tags := rev.Tags
	if tags == nil {
		tags = []string{}
	}
	tagsBytes, err := json.Marshal(tags)
	if err != nil {
		return models.DestinationReview{}, err
	}

	var photoPtr *string
	if p := strings.TrimSpace(rev.PhotoURL); p != "" {
		photoPtr = &p
	}

	var createdAt time.Time
	err = tx.QueryRow(`
		INSERT INTO destination_reviews (
			id, destination_id, user_id, stemp_visit_id, rating,
			review_comment, photo_url, is_gps_verified, author_badge,
			tags, helpful_count, is_important, is_hidden, admin_moderation_reason, created_at
		) VALUES (
			$1, $2, $3, $4, $5,
			$6, $7, $8, $9,
			$10::jsonb, 0, FALSE, FALSE, '', $11
		)
		RETURNING created_at;
	`, reviewID, rev.DestinationID, rev.UserID, nullStampID, rev.Rating,
		rev.ReviewComment, photoPtr, isGPSVerified, badge, string(tagsBytes), now).Scan(&createdAt)
	if err != nil {
		return models.DestinationReview{}, err
	}

	if err := tx.Commit(); err != nil {
		return models.DestinationReview{}, err
	}

	out := models.DestinationReview{
		ID:              reviewID,
		DestinationID:   rev.DestinationID,
		DestinationName: destName,
		UserID:          rev.UserID,
		UserName:        resolvedUserName,
		AuthorBadge:     badge,
		StempVisitID:    nullStampID.String,
		Rating:          rev.Rating,
		ReviewComment:   rev.ReviewComment,
		RawText:         rev.ReviewComment,
		PhotoURL:        strings.TrimSpace(rev.PhotoURL),
		Tags:            tags,
		HelpfulCount:    0,
		IsGPSVerified:   isGPSVerified,
		IsImportant:     false,
		IsHidden:        false,
		CharacterCount:  utf8.RuneCountInString(rev.ReviewComment),
		CreatedAt:       createdAt.UTC(),
	}
	if checkedInAt.Valid {
		t := checkedInAt.Time.UTC()
		out.VisitedAt = &t
	}
	return out, nil
}

func (r *postgresRepository) GetPublicReviews(destinationID string) ([]models.DestinationReview, ReviewListSummary, error) {
	rows, err := r.db.Query(fmt.Sprintf(`
		SELECT %s
		FROM destination_reviews r
		LEFT JOIN destinations d ON d.id = r.destination_id
		LEFT JOIN users u ON u.id = r.user_id
		LEFT JOIN stemp_visit sv ON sv.id = r.stemp_visit_id
		WHERE r.destination_id = $1 AND r.is_hidden = FALSE
		ORDER BY r.is_important DESC, r.is_gps_verified DESC, r.helpful_count DESC, r.created_at DESC;
	`, reviewSelectColumns), destinationID)
	if err != nil {
		return nil, ReviewListSummary{}, err
	}
	defer rows.Close()

	list := make([]models.DestinationReview, 0)
	for rows.Next() {
		rev, scanErr := scanReviewRow(rows)
		if scanErr != nil {
			return nil, ReviewListSummary{}, scanErr
		}
		list = append(list, rev)
	}
	if err := rows.Err(); err != nil {
		return nil, ReviewListSummary{}, err
	}
	return list, computeSummary(list), nil
}

func (r *postgresRepository) ToggleHelpful(reviewID, userID string) (ToggleHelpfulResponse, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return ToggleHelpfulResponse{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var lockedID string
	err = tx.QueryRow(`SELECT id FROM destination_reviews WHERE id = $1 FOR UPDATE;`, reviewID).Scan(&lockedID)
	if errors.Is(err, sql.ErrNoRows) {
		return ToggleHelpfulResponse{}, ErrReviewNotFound
	}
	if err != nil {
		return ToggleHelpfulResponse{}, err
	}

	var removedID string
	delErr := tx.QueryRow(`
		DELETE FROM destination_review_helpfuls
		WHERE review_id = $1 AND user_id = $2
		RETURNING review_id;
	`, reviewID, userID).Scan(&removedID)

	var newCount int
	isHelpful := false
	if delErr == nil {
		err = tx.QueryRow(`
			UPDATE destination_reviews
			SET helpful_count = GREATEST(helpful_count - 1, 0)
			WHERE id = $1
			RETURNING helpful_count;
		`, reviewID).Scan(&newCount)
		if err != nil {
			return ToggleHelpfulResponse{}, err
		}
	} else if errors.Is(delErr, sql.ErrNoRows) {
		_, err = tx.Exec(`
			INSERT INTO destination_review_helpfuls (review_id, user_id, created_at)
			VALUES ($1, $2, NOW())
			ON CONFLICT DO NOTHING;
		`, reviewID, userID)
		if err != nil {
			return ToggleHelpfulResponse{}, err
		}
		err = tx.QueryRow(`
			UPDATE destination_reviews
			SET helpful_count = helpful_count + 1
			WHERE id = $1
			RETURNING helpful_count;
		`, reviewID).Scan(&newCount)
		if err != nil {
			return ToggleHelpfulResponse{}, err
		}
		isHelpful = true
	} else {
		return ToggleHelpfulResponse{}, delErr
	}

	if err := tx.Commit(); err != nil {
		return ToggleHelpfulResponse{}, err
	}

	return ToggleHelpfulResponse{
		ReviewID:     reviewID,
		HelpfulCount: newCount,
		IsHelpful:    isHelpful,
	}, nil
}

func (r *postgresRepository) ListAdminReviews(destinationID string) ([]models.DestinationReview, error) {
	destFilter := strings.TrimSpace(destinationID)
	var rows *sql.Rows
	var err error
	if destFilter != "" {
		rows, err = r.db.Query(fmt.Sprintf(`
			SELECT %s
			FROM destination_reviews r
			LEFT JOIN destinations d ON d.id = r.destination_id
			LEFT JOIN users u ON u.id = r.user_id
			LEFT JOIN stemp_visit sv ON sv.id = r.stemp_visit_id
			WHERE r.destination_id = $1
			ORDER BY r.created_at DESC;
		`, reviewSelectColumns), destFilter)
	} else {
		rows, err = r.db.Query(fmt.Sprintf(`
			SELECT %s
			FROM destination_reviews r
			LEFT JOIN destinations d ON d.id = r.destination_id
			LEFT JOIN users u ON u.id = r.user_id
			LEFT JOIN stemp_visit sv ON sv.id = r.stemp_visit_id
			ORDER BY r.created_at DESC;
		`, reviewSelectColumns))
	}
	if err != nil {
		return nil, err
	}
	defer rows.Close()

	list := make([]models.DestinationReview, 0)
	for rows.Next() {
		rev, scanErr := scanReviewRow(rows)
		if scanErr != nil {
			return nil, scanErr
		}
		list = append(list, rev)
	}
	if err := rows.Err(); err != nil {
		return nil, err
	}
	return list, nil
}

func (r *postgresRepository) ModerateReview(reviewID string, req ModerateReviewRequest) (models.DestinationReview, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return models.DestinationReview{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var curHidden, curImportant bool
	var curReason string
	err = tx.QueryRow(`
		SELECT is_hidden, is_important, COALESCE(admin_moderation_reason, '')
		FROM destination_reviews
		WHERE id = $1
		FOR UPDATE;
	`, reviewID).Scan(&curHidden, &curImportant, &curReason)
	if errors.Is(err, sql.ErrNoRows) {
		return models.DestinationReview{}, ErrReviewNotFound
	}
	if err != nil {
		return models.DestinationReview{}, err
	}

	nextHidden := curHidden
	if req.IsHidden != nil {
		nextHidden = *req.IsHidden
	}
	nextImportant := curImportant
	if req.IsImportant != nil {
		nextImportant = *req.IsImportant
	}
	nextReason := curReason
	if reason := strings.TrimSpace(req.AdminModerationReason); reason != "" {
		nextReason = reason
	} else if req.IsHidden != nil && !*req.IsHidden {
		nextReason = ""
	}

	_, err = tx.Exec(`
		UPDATE destination_reviews
		SET is_hidden = $2,
		    is_important = $3,
		    admin_moderation_reason = $4
		WHERE id = $1;
	`, reviewID, nextHidden, nextImportant, nextReason)
	if err != nil {
		return models.DestinationReview{}, err
	}

	rev, err := scanReviewRow(tx.QueryRow(fmt.Sprintf(`
		SELECT %s
		FROM destination_reviews r
		LEFT JOIN destinations d ON d.id = r.destination_id
		LEFT JOIN users u ON u.id = r.user_id
		LEFT JOIN stemp_visit sv ON sv.id = r.stemp_visit_id
		WHERE r.id = $1;
	`, reviewSelectColumns), reviewID))
	if err != nil {
		return models.DestinationReview{}, err
	}

	if err := tx.Commit(); err != nil {
		return models.DestinationReview{}, err
	}
	return rev, nil
}

func (r *postgresRepository) DeleteReviewWithNotice(reviewID, reason string) (models.DestinationReview, error) {
	tx, err := r.db.Begin()
	if err != nil {
		return models.DestinationReview{}, err
	}
	defer func() { _ = tx.Rollback() }()

	var lockedID string
	err = tx.QueryRow(`SELECT id FROM destination_reviews WHERE id = $1 FOR UPDATE;`, reviewID).Scan(&lockedID)
	if errors.Is(err, sql.ErrNoRows) {
		return models.DestinationReview{}, ErrReviewNotFound
	}
	if err != nil {
		return models.DestinationReview{}, err
	}

	rev, err := scanReviewRow(tx.QueryRow(fmt.Sprintf(`
		SELECT %s
		FROM destination_reviews r
		LEFT JOIN destinations d ON d.id = r.destination_id
		LEFT JOIN users u ON u.id = r.user_id
		LEFT JOIN stemp_visit sv ON sv.id = r.stemp_visit_id
		WHERE r.id = $1;
	`, reviewSelectColumns), reviewID))
	if err != nil {
		return models.DestinationReview{}, err
	}

	if _, err = tx.Exec(`DELETE FROM destination_reviews WHERE id = $1;`, reviewID); err != nil {
		return models.DestinationReview{}, err
	}

	destLabel := strings.TrimSpace(rev.DestinationName)
	if destLabel == "" {
		destLabel = rev.DestinationID
	}
	now := time.Now().UTC()
	notifID := fmt.Sprintf("notif-rev-%d", now.UnixNano())
	msg := fmt.Sprintf("Ulasan Anda pada destinasi %s dihapus oleh moderator dengan alasan: %s", destLabel, strings.TrimSpace(reason))

	if _, err = tx.Exec(`
		INSERT INTO notifikasi (id, user_id, notification_type, title, message, reference_id, is_read, created_at)
		VALUES ($1, $2, 'review_moderation', $3, $4, $5, FALSE, $6);
	`, notifID, rev.UserID, "Ulasan Anda Dimoderasi oleh Admin", msg, rev.DestinationID, now); err != nil {
		return models.DestinationReview{}, err
	}

	if err := tx.Commit(); err != nil {
		return models.DestinationReview{}, err
	}
	return rev, nil
}
