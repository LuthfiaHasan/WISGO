package community

import (
	"errors"
	"io"
	"net/http"
	"os"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// Handler menangani request HTTP untuk domain Komunitas, Hidden Gem, dan Shared Trips (Gin Framework)
type Handler struct {
	service Service
}

// NewHandler membuat instance handler baru
func NewHandler(service Service) *Handler {
	return &Handler{service: service}
}

// RegisterRoutes mendaftarkan rute-rute komunitas ke Gin RouterGroup
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/community/categories", h.GetCommunityCategories)
	rg.GET("/community/places", h.GetCommunityPlaces)
	rg.POST("/community/places", h.CreateCommunityPlace)
	rg.GET("/community/shared-trips", h.GetSharedTrips)
	rg.POST("/community/shared-trips", h.CreateSharedTrip)
	rg.GET("/community/shared-trips/:id", h.GetSharedTripDetail)
	rg.PUT("/community/shared-trips/:id", h.UpdateSharedTrip)
	rg.DELETE("/community/shared-trips/:id", h.DeleteSharedTrip)
	rg.GET("/community/shared-trips/:id/rundown", h.GetSharedTripRundown)
	rg.PUT("/community/shared-trips/:id/rundown", h.UpdateSharedTripRundown)
	rg.POST("/community/shared-trips/:id/rundown/proposals", h.CreateRundownProposal)
	rg.POST("/community/shared-trips/:id/rundown/proposals/:proposal_id/review", h.ReviewRundownProposal)
	rg.POST("/community/shared-trips/:id/payments", h.CreateOpenTripPayment)
	rg.POST("/community/shared-trips/:id/payments/:payment_id/confirm", h.ConfirmOpenTripPayment)
	rg.POST("/community/shared-trips/:id/payments/:payment_id/redeem", h.RedeemOpenTripEscrow)
	rg.POST("/community/shared-trips/:id/payments/:payment_id/refund", h.RefundOpenTripPayment)
	rg.GET("/community/shared-trips/:id/payments", h.ListOpenTripPayments)
	rg.POST("/community/shared-trips/:id/host-arrival", h.SubmitHostArrival)
	rg.POST("/community/shared-trips/:id/confirm-host-arrival", h.ConfirmHostArrival)
	rg.GET("/community/shared-trips/:id/host-arrival", h.GetHostArrivalStatus)
	rg.GET("/community/shared-trips/:id/readiness", h.GetSharedTripReadiness)
	rg.PUT("/community/shared-trips/:id/readiness", h.UpdateSharedTripReadiness)
	rg.GET("/community/shared-trips/:id/packing", h.GetSharedTripPacking)
	rg.PUT("/community/shared-trips/:id/packing", h.UpdateSharedTripPacking)
	rg.PUT("/community/shared-trips/:id/packing/checks", h.TogglePackingCheck)
	rg.POST("/community/shared-trips/:id/packing/confirm", h.ConfirmPacking)
	rg.POST("/community/shared-trips/:id/organizer-review", h.CreateOrganizerReview)
	rg.GET("/community/organizers/:user_id/reviews", h.GetOrganizerReviews)
	rg.POST("/community/open-trip/kyc/upload", h.UploadOpenTripKYCDocument)

	// Admin CMS & Moderasi Open Trip (Diproteksi JWT RBAC: admin_dispar & pokdarwis)
	adminCat := rg.Group("/admin/community")
	adminCat.Use(middleware.RequireRoles("admin_dispar", "pokdarwis"))
	{
		adminCat.GET("/categories", h.GetAdminCommunityCategories)
		adminCat.POST("/categories", h.CreateCommunityCategory)
		adminCat.PUT("/categories/:id", h.UpdateCommunityCategory)
		adminCat.DELETE("/categories/:id", h.DeleteCommunityCategory)
		adminCat.GET("/shared-trips", h.ListAdminSharedTrips)
		adminCat.POST("/shared-trips/:id/verify", h.VerifySharedTrip)
		adminCat.GET("/payments", h.ListAdminOpenTripPayments)
		adminCat.GET("/kyc-files/:filename", h.ServePrivateKYCFile)
	}
}

// GetCommunityPlaces menangani GET /api/v1/community/places
func (h *Handler) GetCommunityPlaces(c *gin.Context) {
	list, err := h.service.GetCommunityPlaces()
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar tempat komunitas berhasil dimuat", map[string]interface{}{
		"total":  len(list),
		"places": list,
	})
}

// CreateCommunityPlace menangani POST /api/v1/community/places
func (h *Handler) CreateCommunityPlace(c *gin.Context) {
	var req CreateCommunityPlaceRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload tidak valid: nama tempat dan tips_menjaga wajib diisi")
		return
	}

	res, err := h.service.CreateCommunityPlace(req)
	if err != nil {
		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	data := map[string]interface{}{
		"place":           res.Place,
		"masking_applied": res.MaskingApplied,
	}
	if res.Note != "" {
		data["note"] = res.Note
	}

	common.Success(c, http.StatusCreated, "Tempat baru berhasil diajukan dan sedang menunggu kurasi Pokdarwis", data)
}

// GetSharedTrips menangani GET /api/v1/community/shared-trips
// Feed publik hanya menampilkan Open Trip berstatus APPROVED (serta trip PENDING_ADMIN/REJECTED milik Host sendiri).
func (h *Handler) GetSharedTrips(c *gin.Context) {
	rawList, err := h.service.GetSharedTrips()
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	userID := strings.TrimSpace(c.Query("user_id"))
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if userID != "" && userID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada query tidak cocok dengan sesi token aktif.")
			return
		}
		userID = tokenUID
	}

	list := make([]models.SharedTrip, 0, len(rawList))
	for _, t := range rawList {
		if isTripApproved(t.VerificationStatus) || (userID != "" && t.UserID == userID) {
			list = append(list, t)
		}
	}

	data := map[string]interface{}{
		"total": len(list),
		"trips": list,
	}

	if userID != "" {
		joinedTripIDs, rawPayments, err := h.service.GetUserOpenTripParticipation(userID)
		if err != nil {
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
			return
		}
		if joinedTripIDs == nil {
			joinedTripIDs = make([]string, 0)
		}
		activePayments := make([]models.OpenTripPayment, 0, len(rawPayments))
		refundedPayments := make([]models.OpenTripPayment, 0)
		for _, p := range rawPayments {
			if p.Status == PaymentStatusRefunded {
				refundedPayments = append(refundedPayments, p)
			} else {
				activePayments = append(activePayments, p)
			}
		}
		data["joined_trip_ids"] = joinedTripIDs
		data["user_payments"] = activePayments
		data["refunded_payments"] = refundedPayments

		finalizedTripIDs, finErr := h.service.GetUserFinalizedTripIDs(userID)
		if finErr != nil {
			finalizedTripIDs = make([]string, 0)
		}
		reviewedTripIDs, revErr := h.service.GetUserReviewedTripIDs(userID)
		if revErr != nil {
			reviewedTripIDs = make([]string, 0)
		}
		data["finalized_trip_ids"] = finalizedTripIDs
		data["reviewed_trip_ids"] = reviewedTripIDs
	}

	common.Success(c, http.StatusOK, "Papan cari barengan berhasil dimuat", data)
}

// CreateSharedTrip menangani POST /api/v1/community/shared-trips
func (h *Handler) CreateSharedTrip(c *gin.Context) {
	var req CreateSharedTripRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload tidak valid: title wajib diisi")
		return
	}

	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if strings.TrimSpace(req.UserID) != "" && strings.TrimSpace(req.UserID) != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}

	trip, err := h.service.CreateSharedTrip(req)
	if err != nil {
		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	common.Success(c, http.StatusCreated, "Postingan cari barengan berhasil diterbitkan di papan komunitas", map[string]interface{}{
		"trip": trip,
	})
}

// DeleteSharedTrip menangani DELETE /api/v1/community/shared-trips/:id
func (h *Handler) DeleteSharedTrip(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	userID := strings.TrimSpace(c.Query("user_id"))
	if userID == "" {
		var req DeleteSharedTripRequest
		_ = c.ShouldBindJSON(&req)
		userID = strings.TrimSpace(req.UserID)
	}
	if userID == "" {
		common.Error(c, http.StatusBadRequest, ErrDeleteUserIDRequired.Error())
		return
	}

	if err := h.service.DeleteSharedTrip(id, userID); err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedDelete):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrDeleteUserIDRequired):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Open Trip berhasil dihapus", map[string]interface{}{
		"deleted_id": id,
	})
}

// GetSharedTripRundown menangani GET /api/v1/community/shared-trips/:id/rundown
func (h *Handler) GetSharedTripRundown(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	res, err := h.service.GetSharedTripRundown(id)
	if err != nil {
		if errors.Is(err, ErrSharedTripNotFound) {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	common.Success(c, http.StatusOK, "Data rundown Open Trip berhasil dimuat", res)
}

// UpdateSharedTripRundown menangani PUT /api/v1/community/shared-trips/:id/rundown (Khusus Host)
func (h *Handler) UpdateSharedTripRundown(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req UpdateRundownRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload rundown tidak valid")
		return
	}
	actorUID, ok := resolveActorUserID(c, req.UserID)
	if !ok {
		return
	}
	req.UserID = actorUID

	rundown, err := h.service.UpdateSharedTripRundown(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedRundown):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrRundownUserIDRequired),
			errors.Is(err, ErrRundownActivityRequired):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Rundown Open Trip berhasil diperbarui", map[string]interface{}{
		"rundown": rundown,
	})
}

// CreateRundownProposal menangani POST /api/v1/community/shared-trips/:id/rundown/proposals (Khusus Peserta Terdaftar)
func (h *Handler) CreateRundownProposal(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req CreateRundownProposalRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload usulan rundown tidak valid")
		return
	}

	proposal, err := h.service.CreateRundownProposal(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrNotTripParticipant):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrProposalInvalidPayload),
			errors.Is(err, ErrHostCannotProposeRundown):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusCreated, "Usulan rundown berhasil dikirim ke Host", map[string]interface{}{
		"proposal": proposal,
	})
}

// ReviewRundownProposal menangani POST /api/v1/community/shared-trips/:id/rundown/proposals/:proposal_id/review (Khusus Host)
func (h *Handler) ReviewRundownProposal(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	proposalID := strings.TrimSpace(c.Param("proposal_id"))

	var req ReviewRundownProposalRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload review usulan rundown tidak valid")
		return
	}

	proposal, rundown, err := h.service.ReviewRundownProposal(id, proposalID, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound),
			errors.Is(err, ErrProposalNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedReviewProposal):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrInvalidProposalReview),
			errors.Is(err, ErrProposalAlreadyReviewed):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	msg := "Usulan rundown telah ditolak"
	if proposal.Status == "APPROVED" {
		msg = "Usulan rundown berhasil disetujui dan ditambahkan ke jadwal resmi"
	}

	common.Success(c, http.StatusOK, msg, map[string]interface{}{
		"proposal": proposal,
		"rundown":  rundown,
	})
}

// GetSharedTripDetail menangani GET /api/v1/community/shared-trips/:id
// GetSharedTripDetail menangani GET /api/v1/community/shared-trips/:id
// PII peserta (phone_number, emergency_contact, special_notes, booking_code, qr_ticket_code)
// hanya ditampilkan ke Host trip atau peserta pemilik baris tersebut.
func (h *Handler) GetSharedTripDetail(c *gin.Context) {
	id := c.Param("id")
	viewerUID := strings.TrimSpace(c.Query("user_id"))
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if viewerUID != "" && viewerUID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada query tidak cocok dengan sesi token aktif.")
			return
		}
		viewerUID = tokenUID
	}

	res, err := h.service.GetSharedTripDetail(id)
	if err != nil {
		if errors.Is(err, ErrSharedTripNotFound) {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	isHost := viewerUID != "" && viewerUID == res.Trip.UserID
	if !isHost {
		for i := range res.Participants {
			if viewerUID == "" || res.Participants[i].UserID != viewerUID {
				res.Participants[i].PhoneNumber = ""
				res.Participants[i].EmergencyContact = ""
				res.Participants[i].SpecialNotes = ""
				res.Participants[i].BookingCode = ""
				res.Participants[i].QRTicketCode = ""
				res.Participants[i].PaymentMethod = ""
				res.Participants[i].TotalPaid = 0
			}
		}
	}

	common.Success(c, http.StatusOK, "Detail Open Trip berhasil dimuat", res)
}

// resolveActorUserID menegakkan Anti-IDOR berbasis Bearer JWT:
// - Bila header Authorization hadir, wajib JWT HS256 sah dan harus cocok dengan payload user_id.
// - Di mode production (APP_ENV=production), header Authorization Bearer wajib ada.
func resolveActorUserID(c *gin.Context, payloadUID string) (string, bool) {
	uid := strings.TrimSpace(payloadUID)
	if uid == "" {
		uid = strings.TrimSpace(c.Query("user_id"))
	}
	authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
	if authHeader != "" {
		tokenUID := extractUserIDFromBearer(authHeader)
		if tokenUID == "" {
			common.Error(c, http.StatusUnauthorized, "Token autentikasi tidak valid atau sesi telah berakhir.")
			return "", false
		}
		if uid != "" && uid != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return "", false
		}
		return tokenUID, true
	}
	if strings.EqualFold(strings.TrimSpace(os.Getenv("APP_ENV")), "production") {
		common.Error(c, http.StatusUnauthorized, "Autentikasi Bearer token wajib disertakan.")
		return "", false
	}
	return uid, true
}

// UpdateSharedTrip menangani PUT /api/v1/community/shared-trips/:id (Khusus Host)
func (h *Handler) UpdateSharedTrip(c *gin.Context) {
	id := c.Param("id")

	var req UpdateSharedTripRequest
	_ = c.ShouldBindJSON(&req)
	actorUID, ok := resolveActorUserID(c, req.UserID)
	if !ok {
		return
	}
	req.UserID = actorUID

	trip, err := h.service.UpdateSharedTrip(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedUpdate):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrUpdateUserIDRequired),
			errors.Is(err, ErrInvalidUpdatePayload):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Open Trip berhasil diperbarui", map[string]interface{}{
		"trip": trip,
	})
}

// CreateOpenTripPayment menangani POST /api/v1/community/shared-trips/:id/payments
func (h *Handler) CreateOpenTripPayment(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req CreateOpenTripPaymentRequest
	_ = c.ShouldBindJSON(&req)
	req.UserID = strings.TrimSpace(req.UserID)
	if req.UserID == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if req.UserID != "" && req.UserID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}

	payment, err := h.service.CreateOpenTripPayment(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrOverlappingTrip):
			common.Error(c, http.StatusConflict, err.Error())
		case errors.Is(err, ErrPaymentUserIDRequired),
			errors.Is(err, ErrPaymentInvalidSeats),
			errors.Is(err, ErrPaymentInvalidMethod),
			errors.Is(err, ErrPaymentEmergencyContactRequired),
			errors.Is(err, ErrHostCannotPayOwnTrip),
			errors.Is(err, ErrTripNotApproved),
			errors.Is(err, ErrSharedTripFull),
			errors.Is(err, ErrAlreadyJoined):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusCreated, "Checkout pembayaran Open Trip berhasil dibuat", map[string]interface{}{
		"payment": payment,
	})
}

// ConfirmOpenTripPayment menangani POST /api/v1/community/shared-trips/:id/payments/:payment_id/confirm
func (h *Handler) ConfirmOpenTripPayment(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	paymentID := strings.TrimSpace(c.Param("payment_id"))

	var req ConfirmOpenTripPaymentRequest
	_ = c.ShouldBindJSON(&req)
	userID := strings.TrimSpace(req.UserID)
	if userID == "" {
		userID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if userID != "" && userID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		userID = tokenUID
	}

	payment, trip, err := h.service.ConfirmOpenTripPayment(id, paymentID, userID)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound),
			errors.Is(err, ErrPaymentNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrPaymentUnauthorized):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrOverlappingTrip):
			common.Error(c, http.StatusConflict, err.Error())
		case errors.Is(err, ErrPaymentUserIDRequired),
			errors.Is(err, ErrPaymentAlreadyProcessed),
			errors.Is(err, ErrTripNotApproved),
			errors.Is(err, ErrSharedTripFull):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Pembayaran terkonfirmasi dan dana diamankan di Escrow", map[string]interface{}{
		"payment": payment,
		"trip":    trip,
	})
}

// RedeemOpenTripEscrow menangani POST /api/v1/community/shared-trips/:id/payments/:payment_id/redeem
func (h *Handler) RedeemOpenTripEscrow(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	paymentID := strings.TrimSpace(c.Param("payment_id"))

	var req RedeemOpenTripEscrowRequest
	_ = c.ShouldBindJSON(&req)
	req.UserID = strings.TrimSpace(req.UserID)
	if req.UserID == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if req.UserID != "" && req.UserID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}

	payment, err := h.service.RedeemOpenTripEscrow(id, paymentID, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound),
			errors.Is(err, ErrPaymentNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedRedeem):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrRedeemPayloadRequired),
			errors.Is(err, ErrPaymentNotEscrowLocked),
			errors.Is(err, ErrInvalidQRTicketCode):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "E-Ticket tervalidasi dan dana Escrow berhasil dicairkan ke Host", map[string]interface{}{
		"payment": payment,
	})
}

// RefundOpenTripPayment menangani POST /api/v1/community/shared-trips/:id/payments/:payment_id/refund
func (h *Handler) RefundOpenTripPayment(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	paymentID := strings.TrimSpace(c.Param("payment_id"))

	var req RefundOpenTripPaymentRequest
	_ = c.ShouldBindJSON(&req)
	req.UserID = strings.TrimSpace(req.UserID)
	if req.UserID == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if req.UserID != "" && req.UserID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}

	payment, trip, err := h.service.RefundOpenTripPayment(id, paymentID, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound),
			errors.Is(err, ErrPaymentNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrPaymentUnauthorized):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrOverlappingTrip):
			common.Error(c, http.StatusConflict, err.Error())
		case errors.Is(err, ErrPaymentUserIDRequired),
			errors.Is(err, ErrPaymentCannotRefund):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Pembayaran berhasil dibatalkan dan dana Escrow dikembalikan", map[string]interface{}{
		"payment": payment,
		"trip":    trip,
	})
}

// ListOpenTripPayments menangani GET /api/v1/community/shared-trips/:id/payments
func (h *Handler) ListOpenTripPayments(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	userID := strings.TrimSpace(c.Query("user_id"))
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if userID != "" && userID != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada query tidak cocok dengan sesi token aktif.")
			return
		}
		userID = tokenUID
	}

	payments, err := h.service.ListOpenTripPayments(id, userID)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrPaymentUnauthorized):
			common.Error(c, http.StatusForbidden, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Daftar transaksi pembayaran Open Trip berhasil dimuat", map[string]interface{}{
		"trip_id":  id,
		"payments": payments,
		"total":    len(payments),
	})
}

// SubmitHostArrival menangani POST /api/v1/community/shared-trips/:id/host-arrival (Khusus Host)
func (h *Handler) SubmitHostArrival(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req SubmitHostArrivalRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload laporan kedatangan Host tidak valid")
		return
	}
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if strings.TrimSpace(req.UserID) != "" && strings.TrimSpace(req.UserID) != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}

	res, err := h.service.SubmitHostArrival(id, req)
	if err != nil {
		var geoErr *GeofenceError
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedHostArrival):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.As(err, &geoErr),
			errors.Is(err, ErrHostArrivalInvalidPayload),
			errors.Is(err, ErrInvalidGPSCoordinates),
			errors.Is(err, ErrArrivalAlreadyReleased):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Laporan kehadiran Host berhasil dikirim dan menunggu konfirmasi peserta", res)
}

// ConfirmHostArrival menangani POST /api/v1/community/shared-trips/:id/confirm-host-arrival (Khusus Peserta ESCROW_LOCKED)
func (h *Handler) ConfirmHostArrival(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req ConfirmHostArrivalRequest
	_ = c.ShouldBindJSON(&req)
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if strings.TrimSpace(req.UserID) != "" && strings.TrimSpace(req.UserID) != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}
	if strings.TrimSpace(req.FullName) == "" {
		req.FullName = strings.TrimSpace(c.Query("full_name"))
	}

	res, err := h.service.ConfirmHostArrival(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrHostCannotConfirmOwnArrival),
			errors.Is(err, ErrParticipantNotEscrowLocked):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrConfirmArrivalUserIDRequired),
			errors.Is(err, ErrHostArrivalNotSubmitted),
			errors.Is(err, ErrHostArrivalAlreadyConfirmed):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Kehadiran Host dikonfirmasi dan 100% dana Escrow berhasil dicairkan ke Host", res)
}

// GetHostArrivalStatus menangani GET /api/v1/community/shared-trips/:id/host-arrival
func (h *Handler) GetHostArrivalStatus(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	res, err := h.service.GetHostArrivalStatus(id)
	if err != nil {
		if errors.Is(err, ErrSharedTripNotFound) {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	common.Success(c, http.StatusOK, "Status kedatangan Host dan ringkasan Escrow berhasil dimuat", res)
}

// GetCommunityCategories menangani GET /api/v1/community/categories?module_type=trip_readiness|trip_packing
func (h *Handler) GetCommunityCategories(c *gin.Context) {
	moduleType := strings.TrimSpace(c.Query("module_type"))
	list, err := h.service.ListCategories(moduleType)
	if err != nil {
		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	common.Success(c, http.StatusOK, "Daftar kategori berhasil dimuat", map[string]interface{}{
		"module_type": strings.ToLower(moduleType),
		"total":       len(list),
		"categories":  list,
	})
}

func respondCategoryError(c *gin.Context, err error) {
	switch {
	case errors.Is(err, ErrInvalidCategoryModuleType), errors.Is(err, ErrCategoryNameRequired):
		common.Error(c, http.StatusBadRequest, err.Error())
	case errors.Is(err, ErrCategoryForbiddenModule):
		common.Error(c, http.StatusForbidden, err.Error())
	case errors.Is(err, ErrCategoryNotFound):
		common.Error(c, http.StatusNotFound, err.Error())
	case errors.Is(err, ErrCategoryDuplicate):
		common.Error(c, http.StatusConflict, err.Error())
	default:
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
	}
}

// GetAdminCommunityCategories menangani GET /api/v1/admin/community/categories?module_type=trip_readiness|trip_packing
func (h *Handler) GetAdminCommunityCategories(c *gin.Context) {
	moduleType := strings.TrimSpace(c.Query("module_type"))
	list, err := h.service.ListAdminCategories(moduleType)
	if err != nil {
		respondCategoryError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar kategori Admin BE-2 berhasil dimuat", map[string]interface{}{
		"module_type": strings.ToLower(moduleType),
		"total":       len(list),
		"categories":  list,
	})
}

// CreateCommunityCategory menangani POST /api/v1/admin/community/categories
func (h *Handler) CreateCommunityCategory(c *gin.Context) {
	var req CreateCommunityCategoryRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload kategori tidak valid")
		return
	}

	created, err := h.service.CreateCommunityCategory(req)
	if err != nil {
		respondCategoryError(c, err)
		return
	}

	common.Success(c, http.StatusCreated, "Kategori baru berhasil ditambahkan", map[string]interface{}{
		"category": created,
	})
}

// UpdateCommunityCategory menangani PUT /api/v1/admin/community/categories/:id
func (h *Handler) UpdateCommunityCategory(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req UpdateCommunityCategoryRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembaruan kategori tidak valid")
		return
	}

	updated, err := h.service.UpdateCommunityCategory(id, req)
	if err != nil {
		respondCategoryError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Kategori berhasil diperbarui", map[string]interface{}{
		"category": updated,
	})
}

// DeleteCommunityCategory menangani DELETE /api/v1/admin/community/categories/:id (Soft-delete is_active=false)
func (h *Handler) DeleteCommunityCategory(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	deleted, err := h.service.DeleteCommunityCategory(id)
	if err != nil {
		respondCategoryError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Kategori berhasil dinonaktifkan (soft-delete)", map[string]interface{}{
		"category": deleted,
	})
}

// GetSharedTripReadiness menangani GET /api/v1/community/shared-trips/:id/readiness
func (h *Handler) GetSharedTripReadiness(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	res, err := h.service.GetSharedTripReadiness(id)
	if err != nil {
		if errors.Is(err, ErrSharedTripNotFound) {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	common.Success(c, http.StatusOK, "Data kesiapan Open Trip berhasil dimuat", res)
}

// extractUserIDFromBearer mengekstrak user_id dari header Authorization Bearer JWT HS256 yang terverifikasi.
func extractUserIDFromBearer(authHeader string) string {
	h := strings.TrimSpace(authHeader)
	if !strings.HasPrefix(h, "Bearer ") {
		return ""
	}
	token := strings.TrimSpace(strings.TrimPrefix(h, "Bearer "))
	if token == middleware.TokenTourist || token == middleware.TokenVendor || token == middleware.TokenPokdarwis || token == middleware.TokenAdminDispar {
		return ""
	}
	if _, uid, ok := middleware.ResolveTokenRole(token); ok {
		return strings.TrimSpace(uid)
	}
	return ""
}

// UpdateSharedTripReadiness menangani PUT /api/v1/community/shared-trips/:id/readiness (Khusus Host)
func (h *Handler) UpdateSharedTripReadiness(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req UpdateReadinessRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload kesiapan Open Trip tidak valid")
		return
	}
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if strings.TrimSpace(req.UserID) == "" {
			req.UserID = tokenUID
		} else if strings.TrimSpace(req.UserID) != tokenUID {
			common.Error(c, http.StatusForbidden, ErrUnauthorizedReadiness.Error())
			return
		}
	}

	res, err := h.service.UpdateSharedTripReadiness(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedReadiness):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrReadinessUserIDRequired),
			errors.Is(err, ErrReadinessTitleRequired):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Kesiapan Open Trip berhasil diperbarui", res)
}

// GetSharedTripPacking menangani GET /api/v1/community/shared-trips/:id/packing?user_id=...
func (h *Handler) GetSharedTripPacking(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	viewerID := strings.TrimSpace(c.Query("user_id"))

	res, err := h.service.GetSharedTripPacking(id, viewerID)
	if err != nil {
		if errors.Is(err, ErrSharedTripNotFound) {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	common.Success(c, http.StatusOK, "Data barang bawaan Open Trip berhasil dimuat", res)
}

// UpdateSharedTripPacking menangani PUT /api/v1/community/shared-trips/:id/packing (Khusus Host)
func (h *Handler) UpdateSharedTripPacking(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req UpdatePackingListRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload barang bawaan Open Trip tidak valid")
		return
	}
	actorUID, ok := resolveActorUserID(c, req.UserID)
	if !ok {
		return
	}
	req.UserID = actorUID

	res, err := h.service.UpdateSharedTripPacking(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrUnauthorizedPackingManage):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrPackingUserIDRequired),
			errors.Is(err, ErrPackingItemNameRequired):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Daftar barang bawaan Open Trip berhasil diperbarui", res)
}

// TogglePackingCheck menangani PUT /api/v1/community/shared-trips/:id/packing/checks (Khusus Peserta Terdaftar)
func (h *Handler) TogglePackingCheck(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req TogglePackingCheckRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload checklist barang bawaan tidak valid")
		return
	}
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}

	chk, conf, err := h.service.TogglePackingCheck(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound), errors.Is(err, ErrPackingItemNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrPackingNotParticipant):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrPackingUserIDRequired), errors.Is(err, ErrHostCannotCheckPacking):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Status checklist barang bawaan berhasil disimpan", map[string]interface{}{
		"check":           chk,
		"my_confirmation": conf,
	})
}

// ConfirmPacking menangani POST /api/v1/community/shared-trips/:id/packing/confirm (Khusus Peserta Terdaftar)
func (h *Handler) ConfirmPacking(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req ConfirmPackingRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload konfirmasi kelengkapan barang bawaan tidak valid")
		return
	}
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}

	conf, err := h.service.ConfirmPacking(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrPackingNotParticipant):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrPackingUserIDRequired),
			errors.Is(err, ErrHostCannotCheckPacking),
			errors.Is(err, ErrPackingListEmpty),
			errors.Is(err, ErrPackingIncompleteRequired):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Kelengkapan barang bawaan berhasil dikonfirmasi dan tersimpan sebagai bukti", map[string]interface{}{
		"my_confirmation": conf,
	})
}



// UploadOpenTripKYCDocument menangani POST /api/v1/community/open-trip/kyc/upload (multipart/form-data)
func (h *Handler) UploadOpenTripKYCDocument(c *gin.Context) {
	docType := strings.TrimSpace(c.PostForm("doc_type"))
	if docType == "" {
		docType = strings.TrimSpace(c.Query("doc_type"))
	}
	userID := strings.TrimSpace(c.PostForm("user_id"))
	if userID == "" {
		userID = strings.TrimSpace(c.Query("user_id"))
	}
	if userID == "" {
		userID = extractUserIDFromBearer(c.GetHeader("Authorization"))
	}

	fileHeader, err := c.FormFile("file")
	if err != nil {
		fileHeader, err = c.FormFile("photo")
	}
	if err != nil || fileHeader == nil {
		common.Error(c, http.StatusBadRequest, ErrKYCFileEmpty.Error())
		return
	}

	src, openErr := fileHeader.Open()
	if openErr != nil {
		common.Error(c, http.StatusBadRequest, "Gagal membaca file dokumen KYC")
		return
	}
	defer src.Close()

	rawBytes, readErr := io.ReadAll(io.LimitReader(src, maxKYCFileBytes+1))
	if readErr != nil {
		common.Error(c, http.StatusInternalServerError, "Gagal membaca isi file dokumen KYC")
		return
	}

	res, err := h.service.UploadKYCDocument(userID, docType, rawBytes)
	if err != nil {
		switch {
		case errors.Is(err, ErrKYCFileEmpty),
			errors.Is(err, ErrKYCFileTooLarge),
			errors.Is(err, ErrKYCFileInvalidType),
			errors.Is(err, ErrKYCDocTypeInvalid):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	common.Success(c, http.StatusCreated, "Dokumen KYC penyelenggara berhasil diunggah", res)
}

// ListAdminSharedTrips menangani GET /api/v1/admin/community/shared-trips?status=PENDING_ADMIN|APPROVED|REJECTED
func (h *Handler) ListAdminSharedTrips(c *gin.Context) {
	statusFilter := strings.TrimSpace(c.Query("status"))
	items, err := h.service.ListAdminOpenTripsWithKYC(statusFilter)
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar moderasi Open Trip dan dokumen KYC berhasil dimuat", map[string]interface{}{
		"status_filter": strings.ToUpper(statusFilter),
		"total":         len(items),
		"items":         items,
	})
}

// VerifySharedTrip menangani POST /api/v1/admin/community/shared-trips/:id/verify (Khusus Admin RBAC)
func (h *Handler) VerifySharedTrip(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req VerifyOpenTripRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload moderasi Open Trip tidak valid")
		return
	}
	if strings.TrimSpace(req.AdminID) == "" {
		req.AdminID = extractUserIDFromBearer(c.GetHeader("Authorization"))
	}

	trip, kyc, err := h.service.VerifyOpenTrip(id, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrInvalidVerifyAction),
			errors.Is(err, ErrRejectionReasonRequired):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data komunitas.", err)
		}
		return
	}

	msg := "Pengajuan Open Trip disetujui dan resmi tayang di feed publik"
	if trip.VerificationStatus == VerificationStatusRejected {
		msg = "Pengajuan Open Trip ditolak oleh Admin"
	}

	common.Success(c, http.StatusOK, msg, map[string]interface{}{
		"trip": trip,
		"kyc":  kyc,
	})
}

// ListAdminOpenTripPayments menangani GET /api/v1/admin/community/payments?trip_id=&status= (Khusus Admin RBAC)
func (h *Handler) ListAdminOpenTripPayments(c *gin.Context) {
	tripIDFilter := strings.TrimSpace(c.Query("trip_id"))
	statusFilter := strings.TrimSpace(c.Query("status"))
	payments, totalRevenue, err := h.service.ListAdminOpenTripPayments(tripIDFilter, statusFilter)
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses data transaksi Open Trip.", err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar transaksi pembayaran Open Trip berhasil dimuat", map[string]interface{}{
		"total":         len(payments),
		"total_revenue": totalRevenue,
		"payments":      payments,
	})
}

// ServePrivateKYCFile menangani GET /api/v1/admin/community/kyc-files/:filename (Khusus Admin RBAC)
func (h *Handler) ServePrivateKYCFile(c *gin.Context) {
	fullPath, err := resolvePrivateKYCFilePath(c.Param("filename"))
	if err != nil {
		common.Error(c, http.StatusNotFound, "File dokumen KYC tidak ditemukan")
		return
	}
	c.File(fullPath)
}

// CreateOrganizerReview menangani POST /api/v1/community/shared-trips/:id/organizer-review
func (h *Handler) CreateOrganizerReview(c *gin.Context) {
	tripID := strings.TrimSpace(c.Param("id"))

	var req CreateOrganizerReviewRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload ulasan penyelenggara tidak valid")
		return
	}

	if tokenUID := extractUserIDFromBearer(c.GetHeader("Authorization")); tokenUID != "" {
		if strings.TrimSpace(req.UserID) != "" && strings.TrimSpace(req.UserID) != tokenUID {
			common.Error(c, http.StatusForbidden, "User ID pada payload tidak cocok dengan sesi token aktif.")
			return
		}
		req.UserID = tokenUID
	}

	review, err := h.service.CreateOrganizerReview(tripID, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrSharedTripNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrOrganizerReviewInvalid):
			common.Error(c, http.StatusBadRequest, err.Error())
		case errors.Is(err, ErrHostCannotReviewSelf),
			errors.Is(err, ErrOrganizerReviewNotEligible):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrOrganizerReviewDuplicate):
			common.Error(c, http.StatusConflict, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat menyimpan ulasan penyelenggara.", err)
		}
		return
	}

	common.Success(c, http.StatusCreated, "Ulasan penyelenggara berhasil disimpan", map[string]interface{}{
		"review": review,
	})
}

// GetOrganizerReviews menangani GET /api/v1/community/organizers/:user_id/reviews
func (h *Handler) GetOrganizerReviews(c *gin.Context) {
	orgID := strings.TrimSpace(c.Param("user_id"))
	res, err := h.service.GetOrganizerReviews(orgID)
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memuat ulasan penyelenggara.", err)
		return
	}

	common.Success(c, http.StatusOK, "Ulasan penyelenggara berhasil dimuat", res)
}
