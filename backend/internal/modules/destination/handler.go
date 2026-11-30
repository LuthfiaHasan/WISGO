package destination

import (
	"fmt"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// Handler menangani request HTTP untuk domain Direktori Destinasi, Spasial, Offline Bundle, dan CMS Admin
type Handler struct {
	service     Service
	cache       *middleware.InMemoryTTLCache
	rateLimiter *middleware.TokenBucketRateLimiter
}

// NewHandler membuat instance handler baru
func NewHandler(service Service, cache *middleware.InMemoryTTLCache) *Handler {
	return &Handler{
		service: service,
		cache:   cache,
	}
}

// WithRateLimiter memasang Token Bucket Rate Limiter anti-spam pada endpoint usulan destinasi publik
func (h *Handler) WithRateLimiter(rl *middleware.TokenBucketRateLimiter) *Handler {
	h.rateLimiter = rl
	return h
}

func (h *Handler) protectRateLimit(action string) gin.HandlerFunc {
	if h.rateLimiter != nil {
		return h.rateLimiter.Protect(action)
	}
	return func(c *gin.Context) { c.Next() }
}

// RegisterRoutes mendaftarkan seluruh endpoint destinasi ke Gin RouterGroup
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	// Publik
	rg.GET("/categories", h.GetCategories)
	rg.GET("/destinations/categories", h.GetCategories)
	rg.GET("/destinations", h.GetDestinations)
	rg.GET("/destinations/detail", h.GetDestinationDetail)
	rg.GET("/destinations/offline-bundle", h.GetOfflineBundle)
	rg.GET("/destinations/:id", h.GetDestinationByID)
	rg.GET("/destinations/:id/tariffs", h.GetDestinationTariffs)
	rg.GET("/destinations/:id/offline-bundle", h.GetOfflineBundle)
	rg.GET("/destinations/:id/reviews", h.GetDestinationReviews)
	rg.POST("/destinations/:id/reviews", h.PostDestinationReview)
	rg.POST("/destinations/:id/reviews/unlock", h.PostUnlockDestinationReview)

	// Fitur Berbagi Lokasi Wisata & Jejak Petualangan via Foto Visual (Tanpa Link URL)
	rg.GET("/destinations/:id/share-card", h.GetDestinationShareCard)
	rg.POST("/destinations/:id/share-card", h.PostDestinationShareCard)
	rg.GET("/destinations/:id/share-card.svg", h.GetDestinationShareCardSVG)
	rg.GET("/destinations/:id/share-card.png", h.GetDestinationShareCardPNG)
	rg.GET("/destinations/share-card/footprint", h.GetExplorerFootprintShareCard)
	rg.POST("/destinations/share-card/footprint", h.PostExplorerFootprintShareCard)
	rg.GET("/gamification/share-card", h.GetExplorerFootprintShareCard)
	rg.POST("/gamification/share-card", h.PostExplorerFootprintShareCard)
	rg.GET("/gamification/share-card.svg", h.GetExplorerFootprintShareCardSVG)
	rg.GET("/gamification/share-card.png", h.GetExplorerFootprintShareCardPNG)

	// Wisatawan (Role: tourist): Input Wisata Hidden Gem (BE-1 Pilar 2 & 6 — Dilindungi Rate Limiter)
	rg.POST("/destinations/hidden-gem", h.protectRateLimit("ugc_hidden_gem"), h.CreateHiddenGemTourist)

	// CMS Admin (Diproteksi Middleware JWT RBAC)
	cmsDisparOrPokdarwis := middleware.RequireRoles("admin_dispar", "pokdarwis")
	cmsDisparOnly := middleware.RequireRoles("admin_dispar")

	rg.POST("/destinations", cmsDisparOrPokdarwis, h.CreateDestination)
	rg.PUT("/destinations/:id", cmsDisparOrPokdarwis, h.UpdateDestination)
	rg.PUT("/destinations/:id/tariffs", cmsDisparOrPokdarwis, h.UpdateDestinationTariffsCMS)
	rg.DELETE("/destinations/:id", cmsDisparOnly, h.DeleteDestination)

	// Alias rute /admin/destinations (FS-1 CMS)
	rg.POST("/admin/destinations", cmsDisparOrPokdarwis, h.CreateDestination)
	rg.PUT("/admin/destinations/:id", cmsDisparOrPokdarwis, h.UpdateDestination)
	rg.PUT("/admin/destinations/:id/tariffs", cmsDisparOrPokdarwis, h.UpdateDestinationTariffsCMS)
	rg.DELETE("/admin/destinations/:id", cmsDisparOnly, h.DeleteDestination)

	// Kurasi & Verifikasi Input Wisata Hidden Gem oleh Admin Dispar (FS-1)
	rg.GET("/admin/destinations/pending", cmsDisparOrPokdarwis, h.GetPendingDestinationsAdmin)
	rg.PATCH("/admin/destinations/:id/verify", cmsDisparOrPokdarwis, h.VerifyDestinationAdmin)
	rg.PUT("/admin/destinations/:id/verify", cmsDisparOrPokdarwis, h.VerifyDestinationAdmin)

	// Meja Kurasi Usulan Destinasi Wisatawan (Tabel new_tour — Sinkron UgcSubmissionsSubTab.tsx & Mobile)
	rg.GET("/destinations/new-tours", h.GetNewTours)
	rg.POST("/destinations/new-tours", h.protectRateLimit("ugc_new_tour"), h.CreateNewTour)
	rg.POST("/destinations/propose", h.protectRateLimit("ugc_new_tour"), h.CreateNewTour)
	rg.GET("/admin/new-tours", cmsDisparOrPokdarwis, h.GetNewTours)
	rg.POST("/admin/new-tours", cmsDisparOrPokdarwis, h.CreateNewTour)
	rg.PUT("/admin/new-tours/:id/approve", cmsDisparOrPokdarwis, h.ApproveNewTourAdmin)
	rg.POST("/admin/new-tours/:id/approve", cmsDisparOrPokdarwis, h.ApproveNewTourAdmin)
	rg.PUT("/admin/new-tours/:id/reject", cmsDisparOrPokdarwis, h.RejectNewTourAdmin)
	rg.POST("/admin/new-tours/:id/reject", cmsDisparOrPokdarwis, h.RejectNewTourAdmin)
	rg.POST("/admin/new-tours/merge", cmsDisparOrPokdarwis, h.MergeNewToursAdmin)

	// Sistem Pelaporan & Penutupan Lokasi Wisata yang Sudah Tidak Ada / Tertutup Bencana (Galodo, Banjir, Longsor)
	rg.POST("/destinations/:id/report-closed", h.protectRateLimit("closure_report"), h.PostSubmitClosureReport)
	rg.POST("/destinations/closure-reports", h.protectRateLimit("closure_report"), h.PostSubmitClosureReport)
	rg.GET("/destinations/closure-reports", h.GetClosureReports)
	rg.GET("/admin/closure-reports", cmsDisparOrPokdarwis, h.GetClosureReports)
	rg.PUT("/admin/closure-reports/:id/approve", cmsDisparOrPokdarwis, h.ApproveClosureReportAdmin)
	rg.POST("/admin/closure-reports/:id/approve", cmsDisparOrPokdarwis, h.ApproveClosureReportAdmin)
	rg.PUT("/admin/closure-reports/:id/reject", cmsDisparOrPokdarwis, h.RejectClosureReportAdmin)
	rg.POST("/admin/closure-reports/:id/reject", cmsDisparOrPokdarwis, h.RejectClosureReportAdmin)
	rg.PUT("/admin/closure-reports/:id/reopen", cmsDisparOrPokdarwis, h.ReopenClosedDestinationAdmin)
	rg.POST("/admin/closure-reports/:id/reopen", cmsDisparOrPokdarwis, h.ReopenClosedDestinationAdmin)
}

func parseGPS(c *gin.Context) (bool, float64, float64) {
	latStr := c.Query("lat")
	lngStr := c.Query("lng")
	if latStr == "" || lngStr == "" {
		return false, 0, 0
	}
	lat, err1 := strconv.ParseFloat(latStr, 64)
	lng, err2 := strconv.ParseFloat(lngStr, 64)
	if err1 != nil || err2 != nil {
		return false, 0, 0
	}
	return true, lat, lng
}

// GetDestinations menangani GET /api/v1/destinations
func (h *Handler) GetDestinations(c *gin.Context) {
	qCity := c.Query("city_regency")
	if qCity == "" {
		qCity = c.Query("kabupaten_kota")
	}
	if qCity == "" {
		qCity = c.Query("city")
	}
	qCrowd := c.Query("crowd_level")
	if qCrowd == "" {
		qCrowd = c.Query("crowd")
	}
	hasGPS, lat, lng := parseGPS(c)

	catID := c.Query("category_id")
	params := SpatialFilterParams{
		CategoryID:  catID,
		Category:    c.Query("category"),
		CityRegency: qCity,
		CrowdLevel:  qCrowd,
		Signal:      c.Query("signal"),
		SearchQuery: c.Query("q"),
		HasUserGPS:  hasGPS,
		UserLat:     lat,
		UserLng:     lng,
	}

	if h.cache != nil {
		cacheKey := fmt.Sprintf("destinations:%s", c.Request.URL.RawQuery)
		h.cache.WriteCachedJSON(c, cacheKey, func() (interface{}, int, error) {
			list := h.service.FindAllWithSpatial(params)
			return list, http.StatusOK, nil
		})
		return
	}

	list := h.service.FindAllWithSpatial(params)
	c.JSON(http.StatusOK, list)
}

// GetDestinationDetail menangani GET /api/v1/destinations/detail?id=...
func (h *Handler) GetDestinationDetail(c *gin.Context) {
	id := c.Query("id")
	if id == "" {
		id = "dest-001"
	}
	h.writeDetail(c, id)
}

// GetDestinationByID menangani GET /api/v1/destinations/:id
func (h *Handler) GetDestinationByID(c *gin.Context) {
	id := c.Param("id")
	if id == "" {
		id = "dest-001"
	}
	h.writeDetail(c, id)
}

func (h *Handler) writeDetail(c *gin.Context, id string) {
	hasGPS, lat, lng := parseGPS(c)
	dest, err := h.service.FindByID(id, hasGPS, lat, lng)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "DESTINATION_NOT_FOUND",
			"message": fmt.Sprintf("Destinasi '%s' tidak ditemukan", id),
		})
		return
	}
	c.JSON(http.StatusOK, dest)
}

// GetDestinationTariffs menangani GET /api/v1/destinations/:id/tariffs
func (h *Handler) GetDestinationTariffs(c *gin.Context) {
	id := c.Param("id")
	res, err := h.service.GetTariffs(id)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"message": "Destinasi tidak ditemukan",
		})
		return
	}
	c.JSON(http.StatusOK, res)
}

// GetOfflineBundle menangani GET /api/v1/destinations/:id/offline-bundle & GET /api/v1/destinations/offline-bundle
func (h *Handler) GetOfflineBundle(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	if id == "" {
		id = strings.TrimSpace(c.Query("id"))
	}
	if id == "" {
		id = "dest-001"
	}
	res, err := h.service.GetOfflineBundle(id)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"message": "Destinasi tidak ditemukan",
		})
		return
	}
	c.JSON(http.StatusOK, res)
}

// CreateHiddenGemTourist menangani POST /api/v1/destinations/hidden-gem oleh Wisatawan (Role: tourist / publik)
func (h *Handler) CreateHiddenGemTourist(c *gin.Context) {
	// Validasi token jika Authorization header disertakan (mendukung preset token & token dinamis OTP/Google BE-2)
	authHeader := c.GetHeader("Authorization")
	hasValidToken := false
	tokenUserID := ""
	if authHeader != "" && strings.HasPrefix(authHeader, "Bearer ") {
		token := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer "))
		_, uid, valid := middleware.ResolveTokenRole(token)
		if !valid {
			c.JSON(http.StatusUnauthorized, gin.H{
				"status":  "error",
				"code":    "UNAUTHORIZED_INVALID_TOKEN",
				"message": "Token JWT tidak valid atau tidak dikenali oleh server WISGO.",
			})
			return
		}
		hasValidToken = true
		tokenUserID = uid
	}

	var input CreateHiddenGemInput
	if err := c.ShouldBindJSON(&input); err != nil || strings.TrimSpace(input.Name) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_HIDDEN_GEM_PAYLOAD",
			"message": "Field 'name' wajib diisi untuk menginput wisata hidden gem.",
		})
		return
	}

	// Session validation hardening: Wajib valid Bearer token ATAU non-empty user_id
	resolvedUserID := strings.TrimSpace(input.UserID)
	if resolvedUserID == "" {
		resolvedUserID = strings.TrimSpace(c.Query("user_id"))
	}
	if resolvedUserID == "" && tokenUserID != "" {
		resolvedUserID = tokenUserID
	}
	if !hasValidToken && resolvedUserID == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "UNAUTHORIZED_MISSING_USER",
			"message": "user_id atau header Authorization wajib disertakan untuk mengusulkan destinasi hidden gem.",
		})
		return
	}
	if input.UserID == "" && resolvedUserID != "" {
		input.UserID = resolvedUserID
	}
	if input.Contributor == "" && resolvedUserID != "" {
		input.Contributor = resolvedUserID
	}

	created, err := h.service.CreateHiddenGem(input)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":  "success",
		"message": "Wisata Hidden Gem berhasil diajukan dan sedang menunggu verifikasi oleh Admin Dispar sebelum dipublikasikan ke direktori publik.",
		"data":    created,
	})
}

// GetPendingDestinationsAdmin menangani GET /api/v1/admin/destinations/pending
func (h *Handler) GetPendingDestinationsAdmin(c *gin.Context) {
	list := h.service.GetPendingSubmissions()
	c.JSON(http.StatusOK, gin.H{
		"status":       "success",
		"total":        len(list),
		"destinations": list,
	})
}

// VerifyDestinationAdmin menangani PATCH/PUT /api/v1/admin/destinations/:id/verify
func (h *Handler) VerifyDestinationAdmin(c *gin.Context) {
	id := c.Param("id")
	var req VerifyDestinationRequest
	if err := c.ShouldBindJSON(&req); err != nil || req.Status == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_VERIFY_PAYLOAD",
			"message": "Field 'status' wajib diisi dengan nilai 'verified', 'approved', atau 'rejected'.",
		})
		return
	}

	updated, err := h.service.VerifySubmission(id, req.Status)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"message": err.Error(),
		})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	msg := "Destinasi hidden gem berhasil disetujui dan dipublikasikan resmi ke direktori publik WISGO."
	if strings.ToLower(req.Status) == "rejected" {
		msg = "Pengajuan destinasi hidden gem telah ditolak oleh Admin Dispar."
	}

	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": msg,
		"data":    updated,
	})
}

// CreateDestination menangani POST /api/v1/admin/destinations dan POST /api/v1/destinations
func (h *Handler) CreateDestination(c *gin.Context) {
	var input models.Destination
	if err := c.ShouldBindJSON(&input); err != nil || input.Name == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Body JSON tidak valid; field 'name' wajib diisi.",
		})
		return
	}

	created, err := h.service.CreateCMS(input)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusCreated, created)
}

// UpdateDestination menangani PUT /api/v1/admin/destinations/:id dan PUT /api/v1/destinations/:id
func (h *Handler) UpdateDestination(c *gin.Context) {
	id := c.Param("id")
	var payload models.Destination
	if err := c.ShouldBindJSON(&payload); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "JSON tidak valid"})
		return
	}

	updated, err := h.service.UpdateCMS(id, payload)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": "Destinasi tidak ditemukan"})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, updated)
}

// DeleteDestination menangani DELETE /api/v1/admin/destinations/:id dan DELETE /api/v1/destinations/:id
func (h *Handler) DeleteDestination(c *gin.Context) {
	id := c.Param("id")
	deletedID, err := h.service.DeleteCMS(id)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": "Destinasi tidak ditemukan"})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":  "deleted",
		"id":      deletedID,
		"message": "Destinasi berhasil dihapus oleh Admin Dispar.",
	})
}

// UpdateDestinationTariffsCMS menangani PUT /api/v1/admin/destinations/:id/tariffs
func (h *Handler) UpdateDestinationTariffsCMS(c *gin.Context) {
	id := c.Param("id")

	var body SyncTariffsPayload
	if err := c.ShouldBindJSON(&body); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_JSON_BODY",
			"message": "Format JSON tidak valid untuk sinkronisasi tarif Perda.",
		})
		return
	}

	items := body.Tariffs
	if len(items) == 0 {
		items = body.OfficialTariffs
	}

	if len(items) == 0 {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "EMPTY_TARIFFS_ARRAY",
			"message": "Wajib menyertakan minimal 1 item tarif resmi Perda pada array 'tariffs' atau 'official_tariffs'.",
		})
		return
	}

	updated, err := h.service.SyncTariffsCMS(id, items)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "DESTINATION_NOT_FOUND",
			"message": err.Error(),
		})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": "Tabel Fair-Price Barometer (Tarif Resmi Perda) berhasil disinkronkan oleh CMS FS-1.",
		"data":    updated,
	})
}

// GetCategories GET /api/v1/categories (ERD Revisi #1: Master Categories)
func (h *Handler) GetCategories(c *gin.Context) {
	resp := h.service.GetCategories()
	c.JSON(http.StatusOK, resp)
}

// GetNewTours GET /api/v1/destinations/new-tours & GET /api/v1/admin/new-tours
func (h *Handler) GetNewTours(c *gin.Context) {
	statusFilter := c.Query("status")
	list := h.service.ListNewTours(statusFilter)
	pendingCount := 0
	approvedCount := 0
	rejectedCount := 0
	for _, n := range list {
		switch strings.ToLower(n.Status) {
		case "approved":
			approvedCount++
		case "rejected":
			rejectedCount++
		default:
			pendingCount++
		}
	}
	c.JSON(http.StatusOK, gin.H{
		"status":         "success",
		"table":          "new_tour",
		"total":          len(list),
		"pending_count":  pendingCount,
		"approved_count": approvedCount,
		"rejected_count": rejectedCount,
		"new_tours":      list,
	})
}

// CreateNewTour POST /api/v1/destinations/new-tours & POST /api/v1/destinations/propose
func (h *Handler) CreateNewTour(c *gin.Context) {
	var input models.NewTour
	if err := c.ShouldBindJSON(&input); err != nil || strings.TrimSpace(input.Name) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_NEW_TOUR_PAYLOAD",
			"message": "Field 'name' dan 'tips_menjaga' wajib diisi untuk mengusulkan destinasi baru.",
		})
		return
	}

	created, err := h.service.CreateNewTour(input)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":   "success",
		"message":  "Usulan destinasi berhasil disimpan ke tabel new_tour dan masuk antrean Meja Kurasi Dispar Sumbar.",
		"new_tour": created,
	})
}

// ApproveNewTourAdmin PUT/POST /api/v1/admin/new-tours/:id/approve
func (h *Handler) ApproveNewTourAdmin(c *gin.Context) {
	id := c.Param("id")
	dest, tour, err := h.service.ApproveNewTour(id)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":      "approved",
		"message":     fmt.Sprintf("Usulan '%s' oleh %s disetujui & resmi terbit di Direktori Destinasi.", dest.Name, tour.SubmitterName),
		"destination": dest,
		"new_tour":    tour,
	})
}

// RejectNewTourAdmin PUT/POST /api/v1/admin/new-tours/:id/reject
func (h *Handler) RejectNewTourAdmin(c *gin.Context) {
	id := c.Param("id")
	var req RejectNewTourRequest
	_ = c.ShouldBindJSON(&req)
	reason := strings.TrimSpace(req.Reason)
	if reason == "" {
		reason = strings.TrimSpace(req.AdminNotes)
	}

	tour, err := h.service.RejectNewTour(id, reason)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":   "rejected",
		"message":  fmt.Sprintf("Usulan '%s' ditolak dan notifikasi alasan penolakan dikirim ke pengusul.", tour.Name),
		"new_tour": tour,
	})
}

// MergeNewToursAdmin POST /api/v1/admin/new-tours/merge
func (h *Handler) MergeNewToursAdmin(c *gin.Context) {
	var req MergeNewToursInput
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Payload JSON penggabungan usulan tidak valid."})
		return
	}

	dest, tours, err := h.service.MergeNewTours(req)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":       "merged_and_approved",
		"message":      fmt.Sprintf("Destinasi '%s' resmi diterbitkan dari penggabungan %d usulan komunitas!", dest.Name, len(tours)),
		"destination":  dest,
		"merged_tours": tours,
	})
}

// GetDestinationShareCard GET /api/v1/destinations/:id/share-card
func (h *Handler) GetDestinationShareCard(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	req := DestinationShareCardRequest{
		UserID:         strings.TrimSpace(c.Query("user_id")),
		ProposerName:   strings.TrimSpace(c.Query("proposer_name")),
		CustomPhotoURL: strings.TrimSpace(c.Query("custom_photo_url")),
		CategoryLabel:  strings.TrimSpace(c.Query("category_label")),
		Tagline:        strings.TrimSpace(c.Query("tagline")),
	}
	card, svgBytes, pngBytes, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	format := strings.ToLower(strings.TrimSpace(c.Query("format")))
	if format == "svg" {
		c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
		return
	}
	if format == "png" {
		c.Data(http.StatusOK, "image/png", pngBytes)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": fmt.Sprintf("Kartu Foto Berbagi Lokasi '%s' siap diteruskan tanpa link URL", card.LocationName),
		"data":    card,
	})
}

// PostDestinationShareCard POST /api/v1/destinations/:id/share-card
func (h *Handler) PostDestinationShareCard(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req DestinationShareCardRequest
	_ = c.ShouldBindJSON(&req)

	card, svgBytes, pngBytes, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	format := strings.ToLower(strings.TrimSpace(c.Query("format")))
	if format == "svg" {
		c.Data(http.StatusCreated, "image/svg+xml; charset=utf-8", svgBytes)
		return
	}
	if format == "png" {
		c.Data(http.StatusCreated, "image/png", pngBytes)
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":  "success",
		"message": fmt.Sprintf("Kartu Foto Berbagi Lokasi '%s' berhasil dibuat tanpa link URL", card.LocationName),
		"data":    card,
	})
}

// GetDestinationShareCardSVG GET /api/v1/destinations/:id/share-card.svg
func (h *Handler) GetDestinationShareCardSVG(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	req := DestinationShareCardRequest{
		ProposerName: strings.TrimSpace(c.Query("proposer_name")),
	}
	_, svgBytes, _, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
}

// GetDestinationShareCardPNG GET /api/v1/destinations/:id/share-card.png
func (h *Handler) GetDestinationShareCardPNG(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	req := DestinationShareCardRequest{
		ProposerName: strings.TrimSpace(c.Query("proposer_name")),
	}
	_, _, pngBytes, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.Data(http.StatusOK, "image/png", pngBytes)
}

// GetExplorerFootprintShareCard GET /api/v1/gamification/share-card & GET /api/v1/destinations/share-card/footprint
func (h *Handler) GetExplorerFootprintShareCard(c *gin.Context) {
	req := ExplorerFootprintShareRequest{
		UserID:           strings.TrimSpace(c.Query("user_id")),
		FullName:         strings.TrimSpace(c.Query("full_name")),
		FavoriteCategory: strings.TrimSpace(c.Query("favorite_category")),
	}
	card, svgBytes, pngBytes := h.service.GenerateExplorerFootprintShareCard(req)

	format := strings.ToLower(strings.TrimSpace(c.Query("format")))
	if format == "svg" {
		c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
		return
	}
	if format == "png" {
		c.Data(http.StatusOK, "image/png", pngBytes)
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": fmt.Sprintf("Kartu Foto Jejak Petualanganku (%s - %s) siap dibagikan tanpa link URL", card.FullName, card.LevelBadgeText),
		"data":    card,
	})
}

// PostExplorerFootprintShareCard POST /api/v1/gamification/share-card & POST /api/v1/destinations/share-card/footprint
func (h *Handler) PostExplorerFootprintShareCard(c *gin.Context) {
	var req ExplorerFootprintShareRequest
	_ = c.ShouldBindJSON(&req)
	card, svgBytes, pngBytes := h.service.GenerateExplorerFootprintShareCard(req)

	format := strings.ToLower(strings.TrimSpace(c.Query("format")))
	if format == "svg" {
		c.Data(http.StatusCreated, "image/svg+xml; charset=utf-8", svgBytes)
		return
	}
	if format == "png" {
		c.Data(http.StatusCreated, "image/png", pngBytes)
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":  "success",
		"message": fmt.Sprintf("Kartu Foto Jejak Petualanganku (%s) berhasil dibuat & dicatat", card.FullName),
		"data":    card,
	})
}

// GetExplorerFootprintShareCardSVG GET /api/v1/gamification/share-card.svg
func (h *Handler) GetExplorerFootprintShareCardSVG(c *gin.Context) {
	req := ExplorerFootprintShareRequest{
		UserID:   strings.TrimSpace(c.Query("user_id")),
		FullName: strings.TrimSpace(c.Query("full_name")),
	}
	_, svgBytes, _ := h.service.GenerateExplorerFootprintShareCard(req)
	c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
}

// GetExplorerFootprintShareCardPNG GET /api/v1/gamification/share-card.png
func (h *Handler) GetExplorerFootprintShareCardPNG(c *gin.Context) {
	req := ExplorerFootprintShareRequest{
		UserID:   strings.TrimSpace(c.Query("user_id")),
		FullName: strings.TrimSpace(c.Query("full_name")),
	}
	_, _, pngBytes := h.service.GenerateExplorerFootprintShareCard(req)
	c.Data(http.StatusOK, "image/png", pngBytes)
}

// PostSubmitClosureReport POST /api/v1/destinations/:id/report-closed & POST /api/v1/destinations/closure-reports
func (h *Handler) PostSubmitClosureReport(c *gin.Context) {
	destID := strings.TrimSpace(c.Param("id"))
	var req CreateClosureReportRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_CLOSURE_REPORT_PAYLOAD",
			"message": "Payload laporan tidak valid: wajib menyertakan alasan penutupan (misal: GALODO / BANJIR) dan deskripsi kondisi lokasi.",
		})
		return
	}

	report, err := h.service.SubmitClosureReport(destID, req)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":         "submitted",
		"table":          "destination_closure_reports",
		"message":        fmt.Sprintf("Laporan penutupan lokasi '%s' (Alasan: %s) berhasil dikirim dan masuk antrean review Admin WISGO.", report.DestinationName, report.ClosureReason),
		"closure_report": report,
	})
}

// GetClosureReports GET /api/v1/destinations/closure-reports & GET /api/v1/admin/closure-reports
func (h *Handler) GetClosureReports(c *gin.Context) {
	statusFilter := strings.TrimSpace(c.Query("status"))
	reasonFilter := strings.TrimSpace(c.Query("reason"))
	if reasonFilter == "" {
		reasonFilter = strings.TrimSpace(c.Query("closure_reason"))
	}
	list := h.service.ListClosureReports(statusFilter, reasonFilter)
	c.JSON(http.StatusOK, gin.H{
		"status":          "ok",
		"table":           "destination_closure_reports",
		"total":           len(list),
		"closure_reports": list,
	})
}

// ApproveClosureReportAdmin PUT/POST /api/v1/admin/closure-reports/:id/approve
func (h *Handler) ApproveClosureReportAdmin(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req ReviewClosureReportRequest
	_ = c.ShouldBindJSON(&req)

	report, closedDest, err := h.service.ApproveClosureReport(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":             "approved_and_closed",
		"message":            fmt.Sprintf("Laporan disetujui: Lokasi '%s' resmi DITUTUP & disembunyikan dari katalog publik WISGO karena %s.", report.DestinationName, report.ClosureReason),
		"closure_report":     report,
		"closed_destination": closedDest,
	})
}

// RejectClosureReportAdmin PUT/POST /api/v1/admin/closure-reports/:id/reject
func (h *Handler) RejectClosureReportAdmin(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req ReviewClosureReportRequest
	_ = c.ShouldBindJSON(&req)

	report, err := h.service.RejectClosureReport(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":         "rejected",
		"message":        fmt.Sprintf("Laporan penutupan '%s' ditolak. Lokasi tetap aktif di WISGO.", report.DestinationName),
		"closure_report": report,
	})
}

// ReopenClosedDestinationAdmin PUT/POST /api/v1/admin/closure-reports/:id/reopen
func (h *Handler) ReopenClosedDestinationAdmin(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req ReviewClosureReportRequest
	_ = c.ShouldBindJSON(&req)

	dest, report, err := h.service.ReopenClosedDestination(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	if h.cache != nil {
		h.cache.FlushAll()
	}

	c.JSON(http.StatusOK, gin.H{
		"status":               "reopened",
		"message":              fmt.Sprintf("Lokasi '%s' telah dibuka kembali (REOPENED) dan tampil kembali di katalog publik WISGO.", dest.Name),
		"reopened_destination": dest,
		"closure_report":       report,
	})
}

// GetDestinationReviews GET /api/v1/destinations/:id/reviews
func (h *Handler) GetDestinationReviews(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	userID := strings.TrimSpace(c.Query("user_id"))

	dest, reviews, access, err := h.service.GetDestinationReviews(id, userID)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	c.JSON(http.StatusOK, gin.H{
		"status":           "ok",
		"table":            "destination_reviews",
		"destination_id":   dest.ID,
		"destination_name": dest.Name,
		"rating":           dest.Rating,
		"reviews_count":    dest.ReviewsCount,
		"review_access":    access,
		"total_returned":   len(reviews),
		"reviews":          reviews,
	})
}

// PostDestinationReview POST /api/v1/destinations/:id/reviews
func (h *Handler) PostDestinationReview(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req CreateDestinationReviewRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Comment) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_REVIEW_PAYLOAD",
			"message": "Field 'comment' dan 'user_id' wajib diisi untuk mengirim ulasan.",
		})
		return
	}

	review, access, err := h.service.SubmitDestinationReview(id, req)
	if err != nil {
		if err.Error() == "REVIEW_LOCKED" {
			c.JSON(http.StatusForbidden, gin.H{
				"status":        "error",
				"code":          "REVIEW_LOCKED_REQUIRES_CHECKIN_OR_TRIP",
				"review_access": access,
				"message":       access.LockMessage,
			})
			return
		}
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":        "created",
		"table":         "destination_reviews",
		"message":       "Ulasan Terverifikasi GPS berhasil disimpan ke database.",
		"review":        review,
		"review_access": access,
	})
}

// PostUnlockDestinationReview POST /api/v1/destinations/:id/reviews/unlock
func (h *Handler) PostUnlockDestinationReview(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req UnlockReviewAccessRequest
	_ = c.ShouldBindJSON(&req)
	access := h.service.UnlockDestinationReviewAccess(id, req)
	c.JSON(http.StatusOK, gin.H{
		"status":        "unlocked",
		"destination_id": id,
		"review_access": access,
	})
}

