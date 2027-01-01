package reviews

import (
	"crypto/rand"
	"errors"
	"fmt"
	"math"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// MinReviewCharacters batas minimal karakter komentar ulasan destinasi (30 rune UTF-8)
const MinReviewCharacters = 30

// MaxReviewCharacters batas maksimal karakter komentar ulasan destinasi
const MaxReviewCharacters = 2000

// MinReviewCommentCharacters batas minimal karakter komentar balasan ulasan (3 rune UTF-8)
const MinReviewCommentCharacters = 3

// MaxReviewCommentCharacters batas maksimal karakter komentar balasan ulasan (500 rune UTF-8)
const MaxReviewCommentCharacters = 500

// DefaultReviewCommentLimit jumlah default komentar per halaman
const DefaultReviewCommentLimit = 20

// MaxReviewCommentLimit jumlah maksimal komentar per halaman
const MaxReviewCommentLimit = 50

// MaxReviewPhotoDataURILen batas maksimal panjang string data URI foto bukti (~2 MB binary)
const MaxReviewPhotoDataURILen = 2_800_000

var (
	ErrReviewNotFound            = errors.New("ulasan destinasi tidak ditemukan")
	ErrReviewDestinationNotFound = errors.New("destinasi tidak ditemukan")
	ErrReviewUserNotFound        = errors.New("pengguna tidak ditemukan, silakan login terlebih dahulu")
	ErrReviewUserIDRequired      = errors.New("user_id wajib diisi")
	ErrReviewInvalidRating       = errors.New("rating wajib bernilai antara 1 hingga 5")
	ErrReviewTooShort            = errors.New("ulasan minimal 30 karakter agar informatif bagi wisatawan lain")
	ErrReviewTooLong             = errors.New("ulasan maksimal 2000 karakter")
	ErrReviewInvalidPhotoURL     = errors.New("photo_url tidak valid")
	ErrReviewPhotoTooLarge       = errors.New("ukuran foto bukti maksimal 2 MB")
	ErrModerationInvalidPayload  = errors.New("minimal satu field moderasi (is_hidden atau is_important) wajib diisi")
	ErrModerationReasonRequired  = errors.New("alasan moderasi wajib diisi")
	ErrReviewCommentNotFound     = errors.New("komentar ulasan tidak ditemukan")
	ErrReviewCommentTooShort     = errors.New("komentar balasan minimal 3 karakter")
	ErrReviewCommentTooLong      = errors.New("komentar balasan maksimal 500 karakter")
	ErrReviewCommentForbidden    = errors.New("anda tidak memiliki izin untuk menghapus komentar ini")
	ErrReviewCommentInvalidQuery = errors.New("parameter paginasi limit/offset tidak valid")
)

// NotificationRecord catatan notifikasi moderasi untuk pengujian in-memory & audit
type NotificationRecord struct {
	ID               string    `json:"id"`
	UserID           string    `json:"user_id"`
	NotificationType string    `json:"notification_type"`
	Title            string    `json:"title"`
	Message          string    `json:"message"`
	ReferenceID      string    `json:"reference_id"`
	IsRead           bool      `json:"is_read"`
	CreatedAt        time.Time `json:"created_at"`
}

// Repository antarmuka penyimpanan domain destination_reviews (PostgreSQL / In-Memory)
type Repository interface {
	CreateReview(rev models.DestinationReview) (models.DestinationReview, error)
	GetPublicReviews(destinationID string) ([]models.DestinationReview, ReviewListSummary, error)
	ToggleHelpful(reviewID, userID string) (ToggleHelpfulResponse, error)
	ListAdminReviews(destinationID string) ([]models.DestinationReview, error)
	ModerateReview(reviewID string, req ModerateReviewRequest) (models.DestinationReview, error)
	DeleteReviewWithNotice(reviewID, reason string) (models.DestinationReview, error)
	ListReviewComments(reviewID string, limit, offset int) ([]models.ReviewComment, int, error)
	CreateReviewComment(comment models.ReviewComment) (models.ReviewComment, int, error)
	DeleteReviewComment(reviewID, commentID, actorUserID, actorRole string) (int, error)
}

type stampRecord struct {
	ID              string
	UserID          string
	DestinationID   string
	DestinationName string
	CheckedInAt     time.Time
}

type inMemoryRepository struct {
	mu            sync.RWMutex
	reviews       map[string]models.DestinationReview
	reviewOrder   []string
	helpfuls      map[string]map[string]bool // reviewID -> userID -> true
	comments      map[string][]models.ReviewComment
	stamps        []stampRecord
	notifications []NotificationRecord
	seq           int
}

// NewInMemoryRepository membuat repositori ulasan berbasis memori untuk pengujian unit & isolasi
func NewInMemoryRepository() Repository {
	return &inMemoryRepository{
		reviews:  make(map[string]models.DestinationReview),
		helpfuls: make(map[string]map[string]bool),
		comments: make(map[string][]models.ReviewComment),
	}
}

// SeedUserStamp menyuntikkan data stempel check-in GPS pada repositori in-memory untuk pengujian
func (r *inMemoryRepository) SeedUserStamp(userID, destinationID, destinationName, stampID string, checkedInAt time.Time) {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.stamps = append(r.stamps, stampRecord{
		ID:              stampID,
		UserID:          userID,
		DestinationID:   destinationID,
		DestinationName: destinationName,
		CheckedInAt:     checkedInAt,
	})
}

// ListNotificationsByUser mengembalikan catatan notifikasi moderasi untuk verifikasi unit test
func (r *inMemoryRepository) ListNotificationsByUser(userID string) []NotificationRecord {
	r.mu.RLock()
	defer r.mu.RUnlock()
	out := make([]NotificationRecord, 0)
	for _, n := range r.notifications {
		if n.UserID == userID {
			out = append(out, n)
		}
	}
	return out
}

func (r *inMemoryRepository) CreateReview(rev models.DestinationReview) (models.DestinationReview, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	r.seq++
	now := time.Now().UTC()
	if rev.ID == "" {
		rev.ID = fmt.Sprintf("rev-%d-%d", now.UnixNano(), r.seq)
	}
	if rev.CreatedAt.IsZero() {
		rev.CreatedAt = now
	}
	if rev.AuthorBadge == "" {
		rev.AuthorBadge = "Wisatawan WISGO"
	}
	if rev.Tags == nil {
		rev.Tags = []string{}
	}

	// Cek stempel GPS unused milik user pada destinasi yang sama (Hybrid GPS Verification)
	usedStamps := make(map[string]bool, len(r.reviews))
	for _, existing := range r.reviews {
		if existing.StempVisitID != "" {
			usedStamps[existing.StempVisitID] = true
		}
	}

	var matchedStamp *stampRecord
	for i := range r.stamps {
		st := &r.stamps[i]
		if st.UserID == rev.UserID && st.DestinationID == rev.DestinationID && !usedStamps[st.ID] {
			if matchedStamp == nil || st.CheckedInAt.After(matchedStamp.CheckedInAt) {
				matchedStamp = st
			}
		}
	}

	if matchedStamp != nil {
		checked := matchedStamp.CheckedInAt
		rev.StempVisitID = matchedStamp.ID
		rev.IsGPSVerified = true
		rev.VisitedAt = &checked
		if rev.DestinationName == "" {
			rev.DestinationName = matchedStamp.DestinationName
		}
	} else {
		rev.StempVisitID = ""
		rev.IsGPSVerified = false
		rev.VisitedAt = nil
	}

	rev.HelpfulCount = 0
	rev.IsImportant = false
	rev.IsHidden = false
	rev.AdminModerationReason = ""

	cloned := cloneReview(rev)
	r.reviews[cloned.ID] = cloned
	r.reviewOrder = append(r.reviewOrder, cloned.ID)
	return cloneReview(cloned), nil
}

func (r *inMemoryRepository) GetPublicReviews(destinationID string) ([]models.DestinationReview, ReviewListSummary, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	out := make([]models.DestinationReview, 0)
	for _, id := range r.reviewOrder {
		rev, ok := r.reviews[id]
		if !ok || rev.IsHidden || rev.DestinationID != destinationID {
			continue
		}
		cp := cloneReview(rev)
		cp.CommentCount = r.countPublishedCommentsLocked(rev.ID)
		out = append(out, cp)
	}

	sort.SliceStable(out, func(i, j int) bool {
		if out[i].IsImportant != out[j].IsImportant {
			return out[i].IsImportant
		}
		if out[i].IsGPSVerified != out[j].IsGPSVerified {
			return out[i].IsGPSVerified
		}
		if out[i].HelpfulCount != out[j].HelpfulCount {
			return out[i].HelpfulCount > out[j].HelpfulCount
		}
		return out[i].CreatedAt.After(out[j].CreatedAt)
	})

	return out, computeSummary(out), nil
}

func (r *inMemoryRepository) ToggleHelpful(reviewID, userID string) (ToggleHelpfulResponse, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	rev, ok := r.reviews[reviewID]
	if !ok {
		return ToggleHelpfulResponse{}, ErrReviewNotFound
	}

	usersMap, exists := r.helpfuls[reviewID]
	if !exists {
		usersMap = make(map[string]bool)
		r.helpfuls[reviewID] = usersMap
	}

	isHelpful := false
	if usersMap[userID] {
		delete(usersMap, userID)
		if rev.HelpfulCount > 0 {
			rev.HelpfulCount--
		}
	} else {
		usersMap[userID] = true
		rev.HelpfulCount++
		isHelpful = true
	}

	r.reviews[reviewID] = rev
	return ToggleHelpfulResponse{
		ReviewID:     reviewID,
		HelpfulCount: rev.HelpfulCount,
		IsHelpful:    isHelpful,
	}, nil
}

func (r *inMemoryRepository) ListAdminReviews(destinationID string) ([]models.DestinationReview, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	destFilter := strings.TrimSpace(destinationID)
	out := make([]models.DestinationReview, 0)
	for _, id := range r.reviewOrder {
		rev, ok := r.reviews[id]
		if !ok {
			continue
		}
		if destFilter != "" && rev.DestinationID != destFilter {
			continue
		}
		cp := cloneReview(rev)
		cp.CommentCount = r.countPublishedCommentsLocked(rev.ID)
		out = append(out, cp)
	}

	sort.SliceStable(out, func(i, j int) bool {
		return out[i].CreatedAt.After(out[j].CreatedAt)
	})

	return out, nil
}

func (r *inMemoryRepository) ModerateReview(reviewID string, req ModerateReviewRequest) (models.DestinationReview, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	rev, ok := r.reviews[reviewID]
	if !ok {
		return models.DestinationReview{}, ErrReviewNotFound
	}

	if req.IsHidden != nil {
		rev.IsHidden = *req.IsHidden
		if !*req.IsHidden && strings.TrimSpace(req.AdminModerationReason) == "" {
			rev.AdminModerationReason = ""
		}
	}
	if req.IsImportant != nil {
		rev.IsImportant = *req.IsImportant
	}
	if reason := strings.TrimSpace(req.AdminModerationReason); reason != "" {
		rev.AdminModerationReason = reason
	}

	r.reviews[reviewID] = rev
	cp := cloneReview(rev)
	cp.CommentCount = r.countPublishedCommentsLocked(reviewID)
	return cp, nil
}

func (r *inMemoryRepository) DeleteReviewWithNotice(reviewID, reason string) (models.DestinationReview, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	rev, ok := r.reviews[reviewID]
	if !ok {
		return models.DestinationReview{}, ErrReviewNotFound
	}
	rev.CommentCount = r.countPublishedCommentsLocked(reviewID)

	delete(r.reviews, reviewID)
	delete(r.helpfuls, reviewID)
	delete(r.comments, reviewID)

	r.seq++
	now := time.Now().UTC()
	destLabel := strings.TrimSpace(rev.DestinationName)
	if destLabel == "" {
		destLabel = rev.DestinationID
	}
	r.notifications = append(r.notifications, NotificationRecord{
		ID:               fmt.Sprintf("notif-rev-%d-%d", now.UnixNano(), r.seq),
		UserID:           rev.UserID,
		NotificationType: "review_moderation",
		Title:            "Ulasan Anda Dimoderasi oleh Admin",
		Message:          fmt.Sprintf("Ulasan Anda pada destinasi %s dihapus oleh moderator dengan alasan: %s", destLabel, strings.TrimSpace(reason)),
		ReferenceID:      rev.DestinationID,
		IsRead:           false,
		CreatedAt:        now,
	})

	return cloneReview(rev), nil
}

func (r *inMemoryRepository) ListReviewComments(reviewID string, limit, offset int) ([]models.ReviewComment, int, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	if rev, ok := r.reviews[reviewID]; !ok || rev.IsHidden {
		return nil, 0, ErrReviewNotFound
	}

	raw := r.comments[reviewID]
	published := make([]models.ReviewComment, 0, len(raw))
	for i := len(raw) - 1; i >= 0; i-- {
		if raw[i].Status == "published" {
			published = append(published, raw[i])
		}
	}
	sort.SliceStable(published, func(i, j int) bool {
		return published[i].CreatedAt.After(published[j].CreatedAt)
	})

	total := len(published)
	if offset >= total {
		return []models.ReviewComment{}, total, nil
	}
	end := offset + limit
	if end > total {
		end = total
	}
	return published[offset:end], total, nil
}

func (r *inMemoryRepository) CreateReviewComment(comment models.ReviewComment) (models.ReviewComment, int, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if rev, ok := r.reviews[comment.ReviewID]; !ok || rev.IsHidden {
		return models.ReviewComment{}, 0, ErrReviewNotFound
	}

	now := time.Now().UTC()
	if strings.TrimSpace(comment.ID) == "" {
		comment.ID = generateUUIDv4()
	}
	if strings.TrimSpace(comment.UserName) == "" {
		comment.UserName = "Wisatawan WISGO"
	}
	if strings.TrimSpace(comment.UserRole) == "" {
		comment.UserRole = "tourist"
	}
	comment.Status = "published"
	if comment.CreatedAt.IsZero() {
		comment.CreatedAt = now
	}

	r.comments[comment.ReviewID] = append(r.comments[comment.ReviewID], comment)
	return comment, r.countPublishedCommentsLocked(comment.ReviewID), nil
}

func (r *inMemoryRepository) DeleteReviewComment(reviewID, commentID, actorUserID, actorRole string) (int, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if _, ok := r.reviews[reviewID]; !ok {
		return 0, ErrReviewNotFound
	}

	list := r.comments[reviewID]
	for i := range list {
		if list[i].ID == commentID && list[i].Status == "published" {
			if !canDeleteReviewComment(list[i].UserID, actorUserID, actorRole) {
				return 0, ErrReviewCommentForbidden
			}
			list[i].Status = "hidden"
			r.comments[reviewID] = list
			return r.countPublishedCommentsLocked(reviewID), nil
		}
	}
	return 0, ErrReviewCommentNotFound
}

func (r *inMemoryRepository) countPublishedCommentsLocked(reviewID string) int {
	count := 0
	for _, item := range r.comments[reviewID] {
		if item.Status == "published" {
			count++
		}
	}
	return count
}

func canDeleteReviewComment(ownerID, actorUserID, actorRole string) bool {
	if strings.TrimSpace(actorUserID) != "" && ownerID == strings.TrimSpace(actorUserID) {
		return true
	}
	switch strings.ToLower(strings.TrimSpace(actorRole)) {
	case "admin_dispar", "pokdarwis", "admin_utama", "admin":
		return true
	default:
		return false
	}
}

func generateUUIDv4() string {
	var b [16]byte
	if _, err := rand.Read(b[:]); err != nil {
		return fmt.Sprintf("00000000-0000-4000-8000-%012x", time.Now().UnixNano()&0xffffffffffff)
	}
	b[6] = (b[6] & 0x0f) | 0x40
	b[8] = (b[8] & 0x3f) | 0x80
	return fmt.Sprintf("%08x-%04x-%04x-%04x-%012x", b[0:4], b[4:6], b[6:8], b[8:10], b[10:16])
}

func cloneReview(rev models.DestinationReview) models.DestinationReview {
	cp := rev
	if rev.Tags != nil {
		cp.Tags = append([]string{}, rev.Tags...)
	} else {
		cp.Tags = []string{}
	}
	if rev.VisitedAt != nil {
		t := *rev.VisitedAt
		cp.VisitedAt = &t
	}
	return cp
}

func computeSummary(list []models.DestinationReview) ReviewListSummary {
	total := len(list)
	if total == 0 {
		return ReviewListSummary{}
	}
	var sumRating int
	var verified int
	for _, rev := range list {
		sumRating += rev.Rating
		if rev.IsGPSVerified {
			verified++
		}
	}
	avg := math.Round((float64(sumRating)/float64(total))*100) / 100
	return ReviewListSummary{
		AvgRating:     avg,
		TotalReviews:  total,
		VerifiedCount: verified,
	}
}
