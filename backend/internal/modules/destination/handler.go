package destination

import (
	"errors"
	"fmt"
	"math"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/gin-gonic/gin"
)

// Handler menangani request HTTP untuk domain Direktori Destinasi, Spasial, Offline Bundle, dan CMS Admin
type Handler struct {
	service Service
	cache   *middleware.InMemoryTTLCache
}

// NewHandler membuat instance handler baru
func NewHandler(service Service, cache *middleware.InMemoryTTLCache) *Handler {
	return &Handler{
		service: service,
		cache:   cache,
	}
}

// RegisterRoutes mendaftarkan seluruh endpoint destinasi ke Gin RouterGroup
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	// Publik
	rg.GET("/categories", h.GetCategories)
	rg.GET("/destinations/categories", h.GetCategories)
	rg.GET("/destinations", h.GetDestinations)
	rg.GET("/destinations/detail", h.GetDestinationDetail)
	rg.GET("/destinations/offline-bundle", h.GetOfflineBundle)
	rg.GET("/destinations/my-submissions", h.GetMySubmissions)
	rg.GET("/destinations/:id", h.GetDestinationByID)
	rg.GET("/destinations/:id/tariffs", h.GetDestinationTariffs)
	rg.GET("/destinations/:id/offline-bundle", h.GetOfflineBundle)

	// Wisatawan (Role: tourist): Input Wisata Hidden Gem (BE-1 Pilar 2 & 6)
	rg.POST("/destinations/hidden-gem", h.CreateHiddenGemTourist)

	// CMS Admin (Diproteksi Middleware JWT RBAC)
	cmsDisparOrPokdarwis := middleware.RequireRoles("admin_dispar", "pokdarwis")
	cmsDisparOnly := middleware.RequireRoles("admin_dispar")

	rg.POST("/destinations", cmsDisparOrPokdarwis, h.CreateDestination)
	rg.PUT("/destinations/:id", cmsDisparOrPokdarwis, h.UpdateDestination)
	rg.PUT("/destinations/:id/tariffs", cmsDisparOrPokdarwis, h.UpdateDestinationTariffsCMS)
	rg.DELETE("/destinations/:id", cmsDisparOnly, h.DeleteDestination)

	// Alias rute /admin/destinations (FS-1 CMS)
	rg.POST("/admin/destinations/resolve-maps-url", cmsDisparOrPokdarwis, h.ResolveGoogleMapsURL)
	rg.POST("/admin/destinations", cmsDisparOrPokdarwis, h.CreateDestination)
	rg.PUT("/admin/destinations/:id", cmsDisparOrPokdarwis, h.UpdateDestination)
	rg.PUT("/admin/destinations/:id/tariffs", cmsDisparOrPokdarwis, h.UpdateDestinationTariffsCMS)
	rg.DELETE("/admin/destinations/:id", cmsDisparOnly, h.DeleteDestination)

	// Kurasi & Verifikasi Input Wisata Hidden Gem oleh Admin Dispar (FS-1)
	rg.GET("/admin/destinations/pending", cmsDisparOrPokdarwis, h.GetPendingDestinationsAdmin)
	rg.GET("/admin/destinations/submissions", cmsDisparOrPokdarwis, h.GetDestinationSubmissionsAdmin)
	rg.PATCH("/admin/destinations/:id/verify", cmsDisparOrPokdarwis, h.VerifyDestinationAdmin)
	rg.PUT("/admin/destinations/:id/verify", cmsDisparOrPokdarwis, h.VerifyDestinationAdmin)
}

func parseGPS(c *gin.Context) (bool, float64, float64) {
	latStr := strings.TrimSpace(c.Query("lat"))
	lngStr := strings.TrimSpace(c.Query("lng"))
	if latStr == "" || lngStr == "" {
		return false, 0, 0
	}
	lat, err1 := strconv.ParseFloat(latStr, 64)
	lng, err2 := strconv.ParseFloat(lngStr, 64)
	if err1 != nil || err2 != nil {
		return false, 0, 0
	}
	if math.IsNaN(lat) || math.IsInf(lat, 0) || math.IsNaN(lng) || math.IsInf(lng, 0) {
		return false, 0, 0
	}
	if lat < -90 || lat > 90 || lng < -180 || lng > 180 {
		return false, 0, 0
	}
	if lat == 0 && lng == 0 {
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

	newlyApproved := false
	switch strings.ToLower(strings.TrimSpace(c.Query("newly_approved"))) {
	case "true", "1", "yes":
		newlyApproved = true
	}

	recentDays := 0
	if rawDays := strings.TrimSpace(c.Query("recent_days")); rawDays != "" {
		if parsed, err := strconv.Atoi(rawDays); err == nil && parsed > 0 {
			recentDays = parsed
		}
	}

	radiusKm := 0.0
	if rawRadius := strings.TrimSpace(c.Query("radius_km")); rawRadius != "" {
		if parsed, err := strconv.ParseFloat(rawRadius, 64); err == nil && !math.IsNaN(parsed) && !math.IsInf(parsed, 0) && parsed > 0 {
			radiusKm = clampNotifyRadius(parsed, defaultNotifyRadiusKm)
		}
	} else if newlyApproved {
		radiusKm = h.service.GetActiveDiscoveryRadiusKm()
	}

	catID := c.Query("category_id")
	params := SpatialFilterParams{
		CategoryID:    catID,
		Category:      c.Query("category"),
		CityRegency:   qCity,
		CrowdLevel:    qCrowd,
		Signal:        c.Query("signal"),
		SearchQuery:   c.Query("q"),
		NewlyApproved: newlyApproved,
		RecentDays:    recentDays,
		RadiusKm:      radiusKm,
		HasUserGPS:    hasGPS,
		UserLat:       lat,
		UserLng:       lng,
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
		if errors.Is(err, ErrDuplicateHiddenGem) {
			c.JSON(http.StatusConflict, gin.H{
				"status":  "error",
				"code":    "DUPLICATE_DESTINATION",
				"message": err.Error(),
			})
			return
		}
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

// GetMySubmissions menangani GET /api/v1/destinations/my-submissions untuk melacak status usulan destinasi wisatawan
func (h *Handler) GetMySubmissions(c *gin.Context) {
	authHeader := c.GetHeader("Authorization")
	tokenUserID := ""
	if authHeader != "" {
		if !strings.HasPrefix(authHeader, "Bearer ") {
			c.JSON(http.StatusUnauthorized, gin.H{
				"status":  "error",
				"code":    "UNAUTHORIZED_INVALID_TOKEN",
				"message": "Token JWT tidak valid atau tidak dikenali oleh server WISGO.",
			})
			return
		}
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
		tokenUserID = strings.TrimSpace(uid)
	}

	userID := tokenUserID
	if userID == "" {
		userID = strings.TrimSpace(c.Query("user_id"))
	}
	if userID == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "MISSING_USER_ID",
			"message": "user_id atau header Authorization Bearer token wajib disertakan.",
		})
		return
	}

	list := h.service.GetMySubmissions(userID)
	c.JSON(http.StatusOK, gin.H{
		"status":       "success",
		"total":        len(list),
		"destinations": list,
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

// GetDestinationSubmissionsAdmin menangani GET /api/v1/admin/destinations/submissions
func (h *Handler) GetDestinationSubmissionsAdmin(c *gin.Context) {
	rawStatus := strings.TrimSpace(c.Query("status"))
	normStatus, ok := normalizeSubmissionStatusFilter(rawStatus)
	if !ok {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_STATUS_FILTER",
			"message": "Parameter status harus 'all', 'pending', 'verified', 'approved', atau 'rejected'.",
		})
		return
	}

	resp := h.service.GetAdminSubmissions(normStatus)
	c.JSON(http.StatusOK, resp)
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

	updated, err := h.service.VerifySubmissionWithOptions(id, req.Status, req.NotifyRadiusKm, req.AdminNotes)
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
	var req CreateDestinationAdminRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Name) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Body JSON tidak valid; field 'name' wajib diisi.",
		})
		return
	}

	notifyNearby := true
	if req.NotifyNearby != nil {
		notifyNearby = *req.NotifyNearby
	}

	created, err := h.service.CreateCMSWithNotify(req.Destination, notifyNearby, req.NotifyRadiusKm)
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
		if errors.Is(err, ErrInvalidCMSPayload) {
			c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
			return
		}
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

func isAllowedGoogleMapsHost(host string) bool {
	h := strings.ToLower(strings.TrimSpace(host))
	switch h {
	case "maps.app.goo.gl", "goo.gl", "maps.google.com", "www.google.com", "google.com", "www.google.co.id", "google.co.id":
		return true
	default:
		return strings.HasSuffix(h, ".google.com") || strings.HasSuffix(h, ".google.co.id")
	}
}

// ResolveGoogleMapsURL menangani POST /api/v1/admin/destinations/resolve-maps-url
// Mengikuti redirect shortlink Google Maps (maps.app.goo.gl / goo.gl/maps) dengan allowlist domain ketat anti-SSRF.
func (h *Handler) ResolveGoogleMapsURL(c *gin.Context) {
	var req struct {
		URL string `json:"url"`
	}
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.URL) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Field 'url' wajib diisi."})
		return
	}

	parsed, err := url.Parse(strings.TrimSpace(req.URL))
	if err != nil || (parsed.Scheme != "https" && parsed.Scheme != "http") || !isAllowedGoogleMapsHost(parsed.Hostname()) {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Hanya URL Google Maps resmi yang diperbolehkan."})
		return
	}

	client := &http.Client{
		Timeout: 6 * time.Second,
		CheckRedirect: func(nextReq *http.Request, via []*http.Request) error {
			if len(via) >= 5 {
				return errors.New("terlalu banyak redirect")
			}
			if (nextReq.URL.Scheme != "https" && nextReq.URL.Scheme != "http") || !isAllowedGoogleMapsHost(nextReq.URL.Hostname()) {
				return errors.New("redirect ke domain di luar Google Maps ditolak")
			}
			return nil
		},
	}

	httpReq, err := http.NewRequestWithContext(c.Request.Context(), http.MethodGet, parsed.String(), nil)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "URL Google Maps tidak valid."})
		return
	}
	httpReq.Header.Set("User-Agent", "Mozilla/5.0 (compatible; WISGO-Admin/1.0)")

	resp, err := client.Do(httpReq)
	if err != nil {
		c.JSON(http.StatusBadGateway, gin.H{"status": "error", "message": "Gagal membuka tautan Google Maps."})
		return
	}
	defer resp.Body.Close()

	c.JSON(http.StatusOK, gin.H{
		"status": "success",
		"data": gin.H{
			"resolved_url": resp.Request.URL.String(),
		},
	})
}
