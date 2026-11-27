package reviews

import (
	"encoding/base64"
	"strings"
	"unicode/utf8"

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

	comment := strings.TrimSpace(req.ReviewComment)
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

	badge := strings.TrimSpace(req.AuthorBadge)
	if badge == "" {
		badge = "Wisatawan WISGO"
	}

	rev := models.DestinationReview{
		DestinationID:   destID,
		DestinationName: destName,
		UserID:          userID,
		UserName:        strings.TrimSpace(req.UserName),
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
	if photoURL == "" {
		return nil
	}
	lower := strings.ToLower(photoURL)
	if strings.HasPrefix(lower, "http://") ||
		strings.HasPrefix(lower, "https://") ||
		strings.HasPrefix(lower, "/") {
		return nil
	}

	allowedPrefixes := []string{
		"data:image/jpeg;base64,",
		"data:image/png;base64,",
		"data:image/webp;base64,",
	}
	for _, prefix := range allowedPrefixes {
		if strings.HasPrefix(lower, prefix) {
			if len(photoURL) > MaxReviewPhotoDataURILen {
				return ErrReviewPhotoTooLarge
			}
			encoded := strings.TrimSpace(photoURL[len(prefix):])
			if encoded == "" {
				return ErrReviewInvalidPhotoURL
			}
			decoded, err := base64.StdEncoding.DecodeString(encoded)
			if err != nil || len(decoded) == 0 {
				return ErrReviewInvalidPhotoURL
			}
			return nil
		}
	}
	return ErrReviewInvalidPhotoURL
}
