package reviews

import (
	"errors"
	"strings"
	"unicode/utf8"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// DestinationLookup antarmuka minimal untuk memvalidasi eksistensi & nama destinasi dari BE-1
type DestinationLookup interface {
	FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error)
}

// Service kontrak logika bisnis ulasan destinasi & moderasi admin
type Service interface {
	CreateReview(destinationID string, req CreateReviewRequest) (models.DestinationReview, error)
	GetPublicReviews(destinationID string) (DestinationReviewsResponse, error)
	ToggleHelpful(reviewID, userID string) (ToggleHelpfulResponse, error)
	ListAdminReviews(destinationID string) ([]models.DestinationReview, error)
	ModerateReview(reviewID string, req ModerateReviewRequest) (models.DestinationReview, error)
	DeleteReviewWithNotice(reviewID, reason string) (models.DestinationReview, error)
	ListReviewComments(reviewID string, limit, offset int) (ReviewCommentsResponse, error)
	CreateReviewComment(reviewID, userID, userName, userRole string, req CreateReviewCommentRequest) (CreateReviewCommentResponse, error)
	DeleteReviewComment(reviewID, commentID, actorUserID, actorRole string) (DeleteReviewCommentResponse, error)
}

type service struct {
	repo       Repository
	destLookup DestinationLookup
}

// NewService membuat instance service ulasan tanpa lookup destinasi eksternal
func NewService(repo Repository) Service {
	return &service{repo: repo}
}

// NewServiceWithDestinations membuat instance service ulasan dengan validasi destinasi BE-1
func NewServiceWithDestinations(repo Repository, destLookup DestinationLookup) Service {
	return &service{
		repo:       repo,
		destLookup: destLookup,
	}
}

func (s *service) resolveDestination(destinationID string) (string, string, error) {
	id := strings.TrimSpace(destinationID)
	if id == "" {
		return "", "", ErrReviewDestinationNotFound
	}
	if s.destLookup == nil {
		return id, "", nil
	}
	dest, err := s.destLookup.FindByID(id, false, 0, 0)
	if err != nil || dest == nil {
		return "", "", ErrReviewDestinationNotFound
	}
	return dest.ID, dest.Name, nil
}

func (s *service) CreateReview(destinationID string, req CreateReviewRequest) (models.DestinationReview, error) {
	destID, destName, err := s.resolveDestination(destinationID)
	if err != nil {
		return models.DestinationReview{}, err
	}

	userID := strings.TrimSpace(req.UserID)
	if userID == "" {
		return models.DestinationReview{}, ErrReviewUserIDRequired
	}
	if req.Rating < 1 || req.Rating > 5 {
		return models.DestinationReview{}, ErrReviewInvalidRating
	}

	comment := common.SanitizePlainText(req.ReviewComment, 0)
	charCount := utf8.RuneCountInString(comment)
	if charCount < MinReviewCharacters {
		return models.DestinationReview{}, ErrReviewTooShort
	}
	if charCount > MaxReviewCharacters {
		return models.DestinationReview{}, ErrReviewTooLong
	}

	photoURL := strings.TrimSpace(req.PhotoURL)
	if err := validateReviewPhotoURL(photoURL); err != nil {
		return models.DestinationReview{}, err
	}

	badge := common.SanitizePlainText(req.AuthorBadge, 80)
	if badge == "" {
		badge = "Wisatawan WISGO"
	}

	rev := models.DestinationReview{
		DestinationID:   destID,
		DestinationName: destName,
		UserID:          userID,
		UserName:        common.SanitizePlainText(req.UserName, 120),
		AuthorBadge:     badge,
		Rating:          req.Rating,
		ReviewComment:   comment,
		RawText:         comment,
		PhotoURL:        photoURL,
		Tags:            sanitizeTags(req.Tags),
		CharacterCount:  charCount,
	}

	return s.repo.CreateReview(rev)
}

func (s *service) GetPublicReviews(destinationID string) (DestinationReviewsResponse, error) {
	destID, _, err := s.resolveDestination(destinationID)
	if err != nil {
		return DestinationReviewsResponse{}, err
	}

	list, summary, err := s.repo.GetPublicReviews(destID)
	if err != nil {
		return DestinationReviewsResponse{}, err
	}
	if list == nil {
		list = []models.DestinationReview{}
	}
	return DestinationReviewsResponse{
		DestinationID: destID,
		Summary:       summary,
		Reviews:       list,
	}, nil
}

func (s *service) ToggleHelpful(reviewID, userID string) (ToggleHelpfulResponse, error) {
	rid := strings.TrimSpace(reviewID)
	if rid == "" {
		return ToggleHelpfulResponse{}, ErrReviewNotFound
	}
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return ToggleHelpfulResponse{}, ErrReviewUserIDRequired
	}
	return s.repo.ToggleHelpful(rid, uid)
}

func (s *service) ListAdminReviews(destinationID string) ([]models.DestinationReview, error) {
	list, err := s.repo.ListAdminReviews(strings.TrimSpace(destinationID))
	if err != nil {
		return nil, err
	}
	if list == nil {
		list = []models.DestinationReview{}
	}
	return list, nil
}

func (s *service) ModerateReview(reviewID string, req ModerateReviewRequest) (models.DestinationReview, error) {
	rid := strings.TrimSpace(reviewID)
	if rid == "" {
		return models.DestinationReview{}, ErrReviewNotFound
	}
	if req.IsHidden == nil && req.IsImportant == nil {
		return models.DestinationReview{}, ErrModerationInvalidPayload
	}
	reason := strings.TrimSpace(req.AdminModerationReason)
	if req.IsHidden != nil && *req.IsHidden && reason == "" {
		return models.DestinationReview{}, ErrModerationReasonRequired
	}
	req.AdminModerationReason = reason
	return s.repo.ModerateReview(rid, req)
}

func (s *service) DeleteReviewWithNotice(reviewID, reason string) (models.DestinationReview, error) {
	rid := strings.TrimSpace(reviewID)
	if rid == "" {
		return models.DestinationReview{}, ErrReviewNotFound
	}
	cleanReason := strings.TrimSpace(reason)
	if cleanReason == "" {
		return models.DestinationReview{}, ErrModerationReasonRequired
	}
	return s.repo.DeleteReviewWithNotice(rid, cleanReason)
}

func (s *service) ListReviewComments(reviewID string, limit, offset int) (ReviewCommentsResponse, error) {
	rid := strings.TrimSpace(reviewID)
	if rid == "" {
		return ReviewCommentsResponse{}, ErrReviewNotFound
	}
	if limit <= 0 {
		limit = DefaultReviewCommentLimit
	}
	if limit > MaxReviewCommentLimit {
		limit = MaxReviewCommentLimit
	}
	if offset < 0 {
		offset = 0
	}

	items, total, err := s.repo.ListReviewComments(rid, limit, offset)
	if err != nil {
		return ReviewCommentsResponse{}, err
	}
	if items == nil {
		items = []models.ReviewComment{}
	}
	return ReviewCommentsResponse{
		ReviewID:      rid,
		TotalComments: total,
		Comments:      items,
	}, nil
}

func (s *service) CreateReviewComment(reviewID, userID, userName, userRole string, req CreateReviewCommentRequest) (CreateReviewCommentResponse, error) {
	rid := strings.TrimSpace(reviewID)
	if rid == "" {
		return CreateReviewCommentResponse{}, ErrReviewNotFound
	}
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return CreateReviewCommentResponse{}, ErrReviewUserIDRequired
	}

	content := common.SanitizePlainText(req.Content, 0)
	charCount := utf8.RuneCountInString(content)
	if charCount < MinReviewCommentCharacters {
		return CreateReviewCommentResponse{}, ErrReviewCommentTooShort
	}
	if charCount > MaxReviewCommentCharacters {
		return CreateReviewCommentResponse{}, ErrReviewCommentTooLong
	}

	cleanName := common.SanitizePlainText(userName, 120)
	role := strings.TrimSpace(userRole)
	if role == "" {
		role = "tourist"
	}

	created, total, err := s.repo.CreateReviewComment(models.ReviewComment{
		ReviewID: rid,
		UserID:   uid,
		UserName: cleanName,
		UserRole: role,
		Content:  content,
	})
	if err != nil {
		return CreateReviewCommentResponse{}, err
	}
	return CreateReviewCommentResponse{
		Comment:       created,
		TotalComments: total,
	}, nil
}

func (s *service) DeleteReviewComment(reviewID, commentID, actorUserID, actorRole string) (DeleteReviewCommentResponse, error) {
	rid := strings.TrimSpace(reviewID)
	if rid == "" {
		return DeleteReviewCommentResponse{}, ErrReviewNotFound
	}
	cid := strings.TrimSpace(commentID)
	if cid == "" {
		return DeleteReviewCommentResponse{}, ErrReviewCommentNotFound
	}
	uid := strings.TrimSpace(actorUserID)
	if uid == "" {
		return DeleteReviewCommentResponse{}, ErrReviewUserIDRequired
	}

	total, err := s.repo.DeleteReviewComment(rid, cid, uid, strings.TrimSpace(actorRole))
	if err != nil {
		return DeleteReviewCommentResponse{}, err
	}
	return DeleteReviewCommentResponse{
		ReviewID:      rid,
		CommentID:     cid,
		TotalComments: total,
	}, nil
}

func sanitizeTags(raw []string) []string {
	if len(raw) == 0 {
		return []string{}
	}
	seen := make(map[string]struct{}, len(raw))
	out := make([]string, 0, len(raw))
	for _, item := range raw {
		clean := strings.TrimSpace(item)
		if clean == "" {
			continue
		}
		key := strings.ToLower(clean)
		if _, exists := seen[key]; exists {
			continue
		}
		seen[key] = struct{}{}
		out = append(out, clean)
		if len(out) >= 8 {
			break
		}
	}
	return out
}

func validateReviewPhotoURL(photoURL string) error {
	err := common.ValidatePhotoURL(photoURL, MaxReviewPhotoDataURILen, true)
	if err == nil {
		return nil
	}
	if errors.Is(err, common.ErrPhotoTooLarge) {
		return ErrReviewPhotoTooLarge
	}
	return ErrReviewInvalidPhotoURL
}
