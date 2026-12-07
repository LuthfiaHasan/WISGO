package reviews

import (
	"errors"
	"net/http"
	"strings"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/gin-gonic/gin"
)

var errReviewTokenUserMismatch = errors.New("user_id pada permintaan tidak cocok dengan token sesi autentikasi")

// Handler menangani HTTP request endpoint destination_reviews & moderasi admin
type Handler struct {
	service Service
}

// NewHandler membuat instance handler HTTP modul reviews
func NewHandler(service Service) *Handler {
	return &Handler{service: service}
}

// RegisterRoutes mendaftarkan rute publik dan rute admin moderasi ulasan ke router v1
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/destinations/:id/reviews", h.GetDestinationReviews)
	rg.POST("/destinations/:id/reviews", h.CreateDestinationReview)
	rg.POST("/reviews/:review_id/helpful", h.ToggleHelpful)

	admin := rg.Group("/admin/reviews")
	admin.Use(middleware.RequireRoles("admin_dispar", "pokdarwis"))
	{
		admin.GET("", h.ListAdminReviews)
		admin.PATCH("/:review_id/moderate", h.ModerateReview)
		admin.DELETE("/:review_id", h.DeleteReviewAdmin)
	}
}

// GetDestinationReviews menangani GET /api/v1/destinations/:id/reviews
func (h *Handler) GetDestinationReviews(c *gin.Context) {
	destinationID := strings.TrimSpace(c.Param("id"))
	res, err := h.service.GetPublicReviews(destinationID)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar ulasan destinasi berhasil dimuat", res)
}

// CreateDestinationReview menangani POST /api/v1/destinations/:id/reviews
func (h *Handler) CreateDestinationReview(c *gin.Context) {
	destinationID := strings.TrimSpace(c.Param("id"))

	var req CreateReviewRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload ulasan destinasi tidak valid")
		return
	}

	uid, err := resolveRequestUserID(c, req.UserID)
	if err != nil {
		respondReviewError(c, err)
		return
	}
	req.UserID = uid

	created, err := h.service.CreateReview(destinationID, req)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	msg := "Ulasan berhasil dipublikasikan"
	if created.IsGPSVerified {
		msg = "Ulasan Terverifikasi GPS berhasil dipublikasikan"
	}
	common.Success(c, http.StatusCreated, msg, map[string]interface{}{
		"review": created,
	})
}

// ToggleHelpful menangani POST /api/v1/reviews/:review_id/helpful
func (h *Handler) ToggleHelpful(c *gin.Context) {
	reviewID := strings.TrimSpace(c.Param("review_id"))

	var req ToggleHelpfulRequest
	if c.Request.ContentLength > 0 {
		if err := c.ShouldBindJSON(&req); err != nil {
			common.Error(c, http.StatusBadRequest, "Payload vote helpful tidak valid")
			return
		}
	}

	uid, err := resolveRequestUserID(c, req.UserID)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	res, err := h.service.ToggleHelpful(reviewID, uid)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Status bermanfaat ulasan berhasil diperbarui", res)
}

// ListAdminReviews menangani GET /api/v1/admin/reviews
func (h *Handler) ListAdminReviews(c *gin.Context) {
	destinationID := strings.TrimSpace(c.Query("destination_id"))
	list, err := h.service.ListAdminReviews(destinationID)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar seluruh ulasan untuk moderasi admin berhasil dimuat", map[string]interface{}{
		"total":   len(list),
		"reviews": list,
	})
}

// ModerateReview menangani PATCH /api/v1/admin/reviews/:review_id/moderate
func (h *Handler) ModerateReview(c *gin.Context) {
	reviewID := strings.TrimSpace(c.Param("review_id"))

	var req ModerateReviewRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload moderasi ulasan tidak valid")
		return
	}

	updated, err := h.service.ModerateReview(reviewID, req)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Status moderasi ulasan berhasil diperbarui", map[string]interface{}{
		"review": updated,
	})
}

// DeleteReviewAdmin menangani DELETE /api/v1/admin/reviews/:review_id
func (h *Handler) DeleteReviewAdmin(c *gin.Context) {
	reviewID := strings.TrimSpace(c.Param("review_id"))

	var req DeleteReviewAdminRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload penghapusan ulasan wajib menyertakan reason")
		return
	}

	deleted, err := h.service.DeleteReviewWithNotice(reviewID, req.Reason)
	if err != nil {
		respondReviewError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Ulasan berhasil dihapus dan notifikasi moderasi telah dikirim ke pengguna", map[string]interface{}{
		"deleted_review_id": deleted.ID,
		"notified_user_id":  deleted.UserID,
	})
}

func resolveRequestUserID(c *gin.Context, candidate string) (string, error) {
	uid := strings.TrimSpace(candidate)
	if uid == "" {
		uid = strings.TrimSpace(c.Query("user_id"))
	}

	authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
	if !strings.HasPrefix(authHeader, "Bearer ") {
		return uid, nil
	}

	token := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer "))
	_, tokenUID, valid := middleware.ResolveTokenRole(token)
	if !valid || tokenUID == "" {
		return uid, nil
	}

	// Token OTP dinamis membawa akhiran -<timestamp>; potong bila formatnya numeric suffix
	if strings.HasPrefix(token, "jwt-wisgo-") {
		tokenUID = stripNumericTimestampSuffix(tokenUID)
	}

	if uid == "" {
		return tokenUID, nil
	}
	if uid != tokenUID {
		return "", errReviewTokenUserMismatch
	}
	return uid, nil
}

func stripNumericTimestampSuffix(value string) string {
	lastDash := strings.LastIndex(value, "-")
	if lastDash <= 0 || lastDash >= len(value)-1 {
		return value
	}
	suffix := value[lastDash+1:]
	for _, r := range suffix {
		if r < '0' || r > '9' {
			return value
		}
	}
	return strings.TrimSpace(value[:lastDash])
}

func respondReviewError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, ErrReviewNotFound), errors.Is(err, ErrReviewDestinationNotFound):
		common.Error(c, http.StatusNotFound, err.Error())
	case errors.Is(err, errReviewTokenUserMismatch):
		common.Error(c, http.StatusForbidden, err.Error())
	case errors.Is(err, ErrReviewUserNotFound),
		errors.Is(err, ErrReviewUserIDRequired),
		errors.Is(err, ErrReviewInvalidRating),
		errors.Is(err, ErrReviewTooShort),
		errors.Is(err, ErrReviewTooLong),
		errors.Is(err, ErrReviewInvalidPhotoURL),
		errors.Is(err, ErrReviewPhotoTooLarge),
		errors.Is(err, ErrModerationInvalidPayload),
		errors.Is(err, ErrModerationReasonRequired):
		common.Error(c, http.StatusBadRequest, err.Error())
	default:
		common.Error(c, http.StatusInternalServerError, err.Error())
	}
}
