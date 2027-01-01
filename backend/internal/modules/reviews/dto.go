package reviews

import (
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// CreateReviewRequest payload pengajuan ulasan destinasi & kondisi lapangan oleh wisatawan
type CreateReviewRequest struct {
	UserID        string   `json:"user_id"`
	UserName      string   `json:"user_name"`
	AuthorBadge   string   `json:"author_badge"`
	Rating        int      `json:"rating"`
	ReviewComment string   `json:"review_comment"`
	PhotoURL      string   `json:"photo_url"`
	Tags          []string `json:"tags"`
}

// ToggleHelpfulRequest payload toggle vote terbantu oleh wisatawan
type ToggleHelpfulRequest struct {
	UserID string `json:"user_id"`
}

// ModerateReviewRequest payload moderasi ulasan oleh Admin Dispar / Pokdarwis (FS-1)
type ModerateReviewRequest struct {
	IsHidden              *bool  `json:"is_hidden"`
	IsImportant           *bool  `json:"is_important"`
	AdminModerationReason string `json:"admin_moderation_reason"`
}

// DeleteReviewAdminRequest payload penghapusan ulasan oleh Admin beserta alasan moderasi
type DeleteReviewAdminRequest struct {
	Reason string `json:"reason"`
}

// ReviewListSummary ringkasan rating & ulasan terverifikasi pada destinasi
type ReviewListSummary struct {
	AvgRating     float64 `json:"avg_rating"`
	TotalReviews  int     `json:"total_reviews"`
	VerifiedCount int     `json:"verified_count"`
}

// DestinationReviewsResponse respon daftar ulasan publik destinasi
type DestinationReviewsResponse struct {
	DestinationID string                     `json:"destination_id"`
	Summary       ReviewListSummary          `json:"summary"`
	Reviews       []models.DestinationReview `json:"reviews"`
}

// ToggleHelpfulResponse respon setelah toggle vote terbantu
type ToggleHelpfulResponse struct {
	ReviewID     string `json:"review_id"`
	HelpfulCount int    `json:"helpful_count"`
	IsHelpful    bool   `json:"is_helpful"`
}

// CreateReviewCommentRequest payload penambahan komentar balasan pada ulasan destinasi
type CreateReviewCommentRequest struct {
	UserID  string `json:"user_id,omitempty"` // opsional: hanya untuk deteksi spoofing terhadap klaim JWT
	Content string `json:"content"`
}

// ReviewCommentsResponse respon daftar komentar publik pada sebuah ulasan destinasi
type ReviewCommentsResponse struct {
	ReviewID      string                 `json:"review_id"`
	TotalComments int                    `json:"total_comments"`
	Comments      []models.ReviewComment `json:"comments"`
}

// CreateReviewCommentResponse respon setelah berhasil menambahkan komentar balasan
type CreateReviewCommentResponse struct {
	Comment       models.ReviewComment `json:"comment"`
	TotalComments int                  `json:"total_comments"`
}

// DeleteReviewCommentResponse respon setelah berhasil menghapus (soft-hide) komentar balasan
type DeleteReviewCommentResponse struct {
	ReviewID      string `json:"review_id"`
	CommentID     string `json:"comment_id"`
	TotalComments int    `json:"total_comments"`
}
