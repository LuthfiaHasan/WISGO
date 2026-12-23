package destination

import (
	"errors"
	"fmt"
	"io"
	"math"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/gin-gonic/gin"
)

// Handler menangani request HTTP untuk domain Direktori Destinasi, Spasial, Offline Bundle, dan CMS Admin
type Handler struct {
	service          Service
	cache            *middleware.InMemoryTTLCache
	rateLimiter      *middleware.TokenBucketRateLimiter
	skipReviewRoutes bool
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

// WithoutReviewRoutes mencegah konflik registrasi route GET/POST /destinations/:id/reviews ketika modul reviews BE-2 aktif di router utama
func (h *Handler) WithoutReviewRoutes() *Handler {
	h.skipReviewRoutes = true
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
	rg.GET("/destinations/my-submissions", h.GetMySubmissions)
	rg.GET("/destinations/:id", h.GetDestinationByID)
	rg.GET("/destinations/:id/tariffs", h.GetDestinationTariffs)
	rg.GET("/destinations/:id/offline-bundle", h.GetOfflineBundle)
	rg.GET("/offline-maps/regions", h.GetOfflineMapRegions)
	rg.GET("/offline-maps/estimate", h.GetOfflineMapEstimate)
	rg.GET("/offline-maps/trails", h.GetAllDestinationTrails)
	rg.GET("/offline-maps/my-areas", h.GetUserOfflineMaps)
	rg.POST("/offline-maps/my-areas", h.PostSaveUserOfflineMap)
	rg.DELETE("/offline-maps/my-areas/:id", h.DeleteUserOfflineMap)
	rg.GET("/destinations/:id/trail", h.GetDestinationTrail)
	rg.POST("/destinations/:id/trail", h.PostUpsertDestinationTrail)
	if !h.skipReviewRoutes {
		rg.GET("/destinations/:id/reviews", h.GetDestinationReviews)
		rg.POST("/destinations/:id/reviews", h.PostDestinationReview)
	}
	rg.POST("/destinations/:id/reviews/unlock", h.PostUnlockDestinationReview)

	// Fitur Berbagi Lokasi Wisata & Jejak Petualangan via Foto Visual (Stiker Transparan PNG, Kartu Penuh, Upload Foto, Preset, & Riwayat Cloud)
	rg.GET("/destinations/share-card/photo-presets", h.GetShareCardPhotoPresets)
	rg.POST("/destinations/share-card/upload-photo", h.UploadShareCardPhoto)
	rg.GET("/destinations/share-cards/history", h.GetShareCardHistory)
	rg.DELETE("/destinations/share-cards/:cardId", h.DeleteShareCardHistory)
	rg.GET("/destinations/:id/share-card", h.GetDestinationShareCard)
	rg.POST("/destinations/:id/share-card", h.PostDestinationShareCard)
	rg.GET("/destinations/:id/share-card.svg", h.GetDestinationShareCardSVG)
	rg.GET("/destinations/:id/share-card.png", h.GetDestinationShareCardPNG)
	rg.GET("/destinations/:id/qr.png", h.GetDestinationQRPNG)
	rg.GET("/destinations/:id/qr.svg", h.GetDestinationQRSVG)
	rg.GET("/destinations/share-card/footprint", h.GetExplorerFootprintShareCard)
	rg.POST("/destinations/share-card/footprint", h.PostExplorerFootprintShareCard)
	rg.GET("/gamification/share-card", h.GetExplorerFootprintShareCard)
	rg.POST("/gamification/share-card", h.PostExplorerFootprintShareCard)
	rg.GET("/gamification/share-card.svg", h.GetExplorerFootprintShareCardSVG)
	rg.GET("/gamification/share-card.png", h.GetExplorerFootprintShareCardPNG)
	rg.GET("/gamification/qr.png", h.GetExplorerQRPNG)
	rg.GET("/gamification/qr.svg", h.GetExplorerQRSVG)

	// Wisatawan (Role: tourist): Input Wisata Hidden Gem & Upload Foto Destinasi (Dilindungi Rate Limiter)
	rg.POST("/destinations/upload-photo", h.protectRateLimit("ugc_hidden_gem"), h.UploadDestinationPhoto)
	rg.POST("/destinations/upload-panorama-360", h.protectRateLimit("ugc_hidden_gem"), h.UploadDestinationPanorama360)
	rg.POST("/destinations/hidden-gem", h.protectRateLimit("ugc_hidden_gem"), h.CreateHiddenGemTourist)

	// CMS Admin (Diproteksi Middleware JWT RBAC)
	cmsDisparOrPokdarwis := middleware.RequireRoles("admin_dispar", "pokdarwis")
	cmsDisparOnly := middleware.RequireRoles("admin_dispar")

	rg.POST("/destinations", cmsDisparOrPokdarwis, h.CreateDestination)
	rg.PUT("/destinations/:id", cmsDisparOrPokdarwis, h.UpdateDestination)
	rg.PUT("/destinations/:id/tariffs", cmsDisparOrPokdarwis, h.UpdateDestinationTariffsCMS)
	rg.DELETE("/destinations/:id", cmsDisparOnly, h.DeleteDestination)

	// Master Kategori Destinasi CMS Admin (termasuk toggle requires_trekking)
	rg.GET("/admin/categories", cmsDisparOrPokdarwis, h.GetAdminCategories)
	rg.POST("/admin/categories", cmsDisparOrPokdarwis, h.CreateCategoryAdmin)
	rg.PUT("/admin/categories/:id", cmsDisparOrPokdarwis, h.UpdateCategoryAdmin)
	rg.DELETE("/admin/categories/:id", cmsDisparOnly, h.DeleteCategoryAdmin)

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
// Mendukung ?radius_km=5|15|30|50|100 untuk menghitung map_pack (bbox, zoom adaptif, estimasi ubin/MB, & tile URL)
func (h *Handler) GetOfflineBundle(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	if id == "" {
		id = strings.TrimSpace(c.Query("id"))
	}
	if id == "" {
		id = "dest-001"
	}
	radiusKm := 15.0
	if rStr := strings.TrimSpace(c.Query("radius_km")); rStr != "" {
		if parsed, err := strconv.ParseFloat(rStr, 64); err == nil && parsed > 0 {
			radiusKm = parsed
		}
	}
	res, err := h.service.GetOfflineBundleWithRadius(id, radiusKm)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"message": "Destinasi tidak ditemukan",
		})
		return
	}
	c.JSON(http.StatusOK, res)
}

// GetOfflineMapRegions GET /api/v1/offline-maps/regions
func (h *Handler) GetOfflineMapRegions(c *gin.Context) {
	regions := h.service.GetOfflineMapRegions()
	mapboxToken := ResolveMapboxPublicToken()
	provider, tileURL := ResolveActiveOfflineTileConfig()
	c.JSON(http.StatusOK, gin.H{
		"status":              "ok",
		"download_strategy":   "HYBRID_CLIENT_TILE_DOWNLOAD",
		"mapbox_enabled":      mapboxToken != "",
		"mapbox_public_token": mapboxToken,
		"active_provider":     provider,
		"active_tile_url":     tileURL,
		"supported_radii_km":  SupportedOfflineRadiiKm,
		"total_regions":       len(regions),
		"regions":             regions,
	})
}

// GetOfflineMapEstimate GET /api/v1/offline-maps/estimate?destination_id=...&lat=...&lng=...&radius_km=30
func (h *Handler) GetOfflineMapEstimate(c *gin.Context) {
	destID := strings.TrimSpace(c.Query("destination_id"))
	_, lat, lng := parseGPS(c)
	radiusKm := 15.0
	if rStr := strings.TrimSpace(c.Query("radius_km")); rStr != "" {
		if parsed, err := strconv.ParseFloat(rStr, 64); err == nil && parsed > 0 {
			radiusKm = parsed
		}
	}
	pack, label := h.service.EstimateOfflineMapArea(destID, lat, lng, radiusKm)
	c.JSON(http.StatusOK, gin.H{
		"status":   "ok",
		"label":    label,
		"map_pack": pack,
	})
}

// GetUserOfflineMaps GET /api/v1/offline-maps/my-areas?user_id=...
func (h *Handler) GetUserOfflineMaps(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	summary := h.service.ListUserOfflineMaps(userID)
	c.JSON(http.StatusOK, summary)
}

// PostSaveUserOfflineMap POST /api/v1/offline-maps/my-areas
func (h *Handler) PostSaveUserOfflineMap(c *gin.Context) {
	var req SaveUserOfflineMapRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Payload tidak valid: sertakan minimal 'area_id' dan 'area_name'.",
		})
		return
	}
	saved, err := h.service.UpsertUserOfflineMap(req)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.JSON(http.StatusCreated, gin.H{
		"status":  "saved",
		"table":   "user_offline_maps",
		"message": fmt.Sprintf("Peta offline '%s' (Radius %.0f km, %d ubin) berhasil disinkronkan ke cloud.", saved.AreaName, saved.RadiusKm, saved.TileCount),
		"area":    saved,
	})
}

// DeleteUserOfflineMap DELETE /api/v1/offline-maps/my-areas/:id?user_id=...
func (h *Handler) DeleteUserOfflineMap(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	userID := strings.TrimSpace(c.Query("user_id"))
	if err := h.service.DeleteUserOfflineMap(id, userID); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status":  "deleted",
		"id":      id,
		"message": fmt.Sprintf("Area peta offline '%s' berhasil dihapus dari daftar cloud.", id),
	})
}

// GetAllDestinationTrails GET /api/v1/offline-maps/trails
func (h *Handler) GetAllDestinationTrails(c *gin.Context) {
	trails := h.service.ListDestinationTrails()
	c.JSON(http.StatusOK, gin.H{
		"status":       "ok",
		"table":        "destination_trails",
		"total_trails": len(trails),
		"trails":       trails,
	})
}

// GetDestinationTrail GET /api/v1/destinations/:id/trail
func (h *Handler) GetDestinationTrail(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	trail, ok := h.service.GetDestinationTrail(id)
	if !ok || trail == nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "not_found",
			"message": "Belum ada jalur trekking kurasi untuk destinasi ini; gunakan mode routing jalan kaki otomatis.",
		})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status": "ok",
		"table":  "destination_trails",
		"trail":  trail,
	})
}

// PostUpsertDestinationTrail POST /api/v1/destinations/:id/trail
func (h *Handler) PostUpsertDestinationTrail(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req UpsertDestinationTrailRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Payload jalur trekking tidak valid.",
		})
		return
	}
	saved, err := h.service.UpsertDestinationTrail(id, req)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.JSON(http.StatusCreated, gin.H{
		"status":  "saved",
		"table":   "destination_trails",
		"message": fmt.Sprintf("Jalur trekking '%s' (%.1f km, %d checkpoint) berhasil disimpan.", saved.TrailName, saved.DistanceKm, len(saved.Checkpoints)),
		"trail":   saved,
	})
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

// GetAdminCategories GET /api/v1/admin/categories
func (h *Handler) GetAdminCategories(c *gin.Context) {
	c.JSON(http.StatusOK, h.service.ListAdminCategories())
}

// CreateCategoryAdmin POST /api/v1/admin/categories
func (h *Handler) CreateCategoryAdmin(c *gin.Context) {
	var req CreateCategoryRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Payload kategori tidak valid."})
		return
	}
	created, err := h.service.CreateCategoryAdmin(req)
	if err != nil {
		status := http.StatusBadRequest
		if strings.Contains(strings.ToLower(err.Error()), "sudah terdaftar") {
			status = http.StatusConflict
		}
		c.JSON(status, gin.H{"status": "error", "message": err.Error()})
		return
	}
	if h.cache != nil {
		h.cache.FlushAll()
	}
	c.JSON(http.StatusCreated, gin.H{
		"status":  "success",
		"message": "Kategori destinasi berhasil ditambahkan.",
		"data":    created,
	})
}

// UpdateCategoryAdmin PUT /api/v1/admin/categories/:id
func (h *Handler) UpdateCategoryAdmin(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req UpdateCategoryRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Payload pembaruan kategori tidak valid."})
		return
	}
	updated, err := h.service.UpdateCategoryAdmin(id, req)
	if err != nil {
		status := http.StatusBadRequest
		low := strings.ToLower(err.Error())
		if strings.Contains(low, "tidak ditemukan") {
			status = http.StatusNotFound
		} else if strings.Contains(low, "sudah terdaftar") {
			status = http.StatusConflict
		}
		c.JSON(status, gin.H{"status": "error", "message": err.Error()})
		return
	}
	if h.cache != nil {
		h.cache.FlushAll()
	}
	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": "Kategori destinasi berhasil diperbarui.",
		"data":    updated,
	})
}

// DeleteCategoryAdmin DELETE /api/v1/admin/categories/:id
func (h *Handler) DeleteCategoryAdmin(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	if err := h.service.DeleteCategoryAdmin(id); err != nil {
		status := http.StatusBadRequest
		if strings.Contains(strings.ToLower(err.Error()), "tidak ditemukan") {
			status = http.StatusNotFound
		}
		c.JSON(status, gin.H{"status": "error", "message": err.Error()})
		return
	}
	if h.cache != nil {
		h.cache.FlushAll()
	}
	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": "Kategori destinasi dinonaktifkan.",
	})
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

// RegisterPublicShareRoutes mendaftarkan halaman preview HTML publik (/share/:id & /share/explorer/:userId)
// yang langsung terbuka ketika QR Code di-scan memakai kamera HP biasa atau Google Lens.
func (h *Handler) RegisterPublicShareRoutes(r *gin.Engine) {
	r.GET("/share/explorer/:userId", h.GetExplorerSharePreviewHTML)
	r.GET("/share/:id", h.GetDestinationSharePreviewHTML)
}

func detectRequestBaseURL(c *gin.Context) string {
	host := strings.TrimSpace(c.Request.Host)
	if host == "" || strings.EqualFold(host, "example.com") {
		return ""
	}
	scheme := "http"
	if c.Request.TLS != nil || strings.EqualFold(c.GetHeader("X-Forwarded-Proto"), "https") {
		scheme = "https"
	}
	return scheme + "://" + host
}

func parseOptionalBoolQuery(raw string) *bool {
	lower := strings.ToLower(strings.TrimSpace(raw))
	if lower == "" {
		return nil
	}
	switch lower {
	case "true", "1", "yes", "aktif", "on":
		v := true
		return &v
	case "false", "0", "no", "mati", "off":
		v := false
		return &v
	default:
		return nil
	}
}

func buildShareCardReqFromQuery(c *gin.Context, defaultSave bool) DestinationShareCardRequest {
	saveVal := defaultSave
	if parsedSave := parseOptionalBoolQuery(c.Query("save_to_cloud")); parsedSave != nil {
		saveVal = *parsedSave
	}
	var facilities []string
	if rawFac := strings.TrimSpace(c.Query("facilities")); rawFac != "" {
		for _, part := range strings.Split(rawFac, ",") {
			if p := strings.TrimSpace(part); p != "" {
				facilities = append(facilities, p)
			}
		}
	}
	return DestinationShareCardRequest{
		UserID:         strings.TrimSpace(c.Query("user_id")),
		TripID:         strings.TrimSpace(c.Query("trip_id")),
		Mode:           strings.TrimSpace(c.Query("mode")),
		ShowQRCode:     parseOptionalBoolQuery(c.Query("show_qr_code")),
		ProposerName:   strings.TrimSpace(c.Query("proposer_name")),
		CustomPhotoURL: strings.TrimSpace(c.Query("custom_photo_url")),
		CategoryLabel:  strings.TrimSpace(c.Query("category_label")),
		Caption:        strings.TrimSpace(c.Query("caption")),
		Tagline:        strings.TrimSpace(c.Query("tagline")),
		Facilities:     facilities,
		QRPayload:      strings.TrimSpace(c.Query("qr_payload")),
		RequestBaseURL: detectRequestBaseURL(c),
		SaveToCloud:    &saveVal,
	}
}

// GetShareCardPhotoPresets GET /api/v1/destinations/share-card/photo-presets?destination_id=...
func (h *Handler) GetShareCardPhotoPresets(c *gin.Context) {
	destID := strings.TrimSpace(c.Query("destination_id"))
	presets := h.service.GetShareCardPhotoPresets(destID)
	c.JSON(http.StatusOK, gin.H{
		"status":         "success",
		"destination_id": destID,
		"total":          len(presets),
		"presets":        presets,
	})
}

// UploadDestinationPhoto menangani POST /api/v1/destinations/upload-photo (multipart/form-data)
// Menyimpan file foto destinasi ke storage publik (Supabase Storage / ./uploads/destinations)
// dan mengembalikan URL pendek untuk disimpan di kolom cover_image DB.
func (h *Handler) UploadDestinationPhoto(c *gin.Context) {
	fileHeader, err := c.FormFile("file")
	if err != nil {
		fileHeader, err = c.FormFile("photo")
	}
	if err != nil || fileHeader == nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Sertakan file foto pada field multipart 'file' atau 'photo'.",
		})
		return
	}
	f, err := fileHeader.Open()
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Gagal membuka file foto destinasi.",
		})
		return
	}
	defer f.Close()

	kind := strings.ToLower(strings.TrimSpace(c.DefaultQuery("kind", c.PostForm("kind"))))
	isPanorama360 := kind == "360" || kind == "panorama" || kind == "panorama_360"

	maxLimit := int64(common.MaxPublicPhotoBytes + 1)
	if isPanorama360 {
		maxLimit = int64(common.MaxPanorama360Bytes + 1)
	}
	rawBytes, err := io.ReadAll(io.LimitReader(f, maxLimit))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Gagal membaca isi file foto destinasi.",
		})
		return
	}

	var (
		photoURL string
		storage  string
	)
	if isPanorama360 {
		photoURL, storage, err = common.StorePanorama360Photo("scenes-360", rawBytes)
	} else {
		photoURL, storage, err = common.StorePublicPhoto("destinations", rawBytes)
	}
	if err != nil {
		status := http.StatusInternalServerError
		if errors.Is(err, common.ErrPhotoEmpty) ||
			errors.Is(err, common.ErrPhotoInvalidFormat) ||
			errors.Is(err, common.ErrPhotoTooLarge) ||
			errors.Is(err, common.ErrPanoramaTooLarge) {
			status = http.StatusBadRequest
		} else if errors.Is(err, common.ErrMediaScannerUnavailable) {
			status = http.StatusServiceUnavailable
		}
		c.JSON(status, gin.H{
			"status":  "error",
			"message": err.Error(),
		})
		return
	}

	successMsg := "Foto destinasi berhasil diunggah."
	if isPanorama360 {
		successMsg = "Foto panorama 360° berhasil diunggah."
	}
	c.JSON(http.StatusCreated, gin.H{
		"status":  "success",
		"message": successMsg,
		"data": gin.H{
			"url":         photoURL,
			"storage":     storage,
			"kind":        kind,
			"size_bytes":  len(rawBytes),
			"uploaded_at": time.Now().UTC().Format(time.RFC3339),
		},
	})
}

// UploadDestinationPanorama360 menangani POST /api/v1/destinations/upload-panorama-360 (multipart/form-data)
// Menyimpan file foto panorama 360° (maks 15 MB, <=4096px) ke Supabase Storage / ./uploads/scenes-360
// untuk dilampirkan wisatawan pada pengajuan destinasi baru (hidden gem).
func (h *Handler) UploadDestinationPanorama360(c *gin.Context) {
	fileHeader, err := c.FormFile("file")
	if err != nil {
		fileHeader, err = c.FormFile("photo")
	}
	if err != nil || fileHeader == nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Sertakan file foto panorama 360° pada field multipart 'file' atau 'photo'.",
		})
		return
	}
	f, err := fileHeader.Open()
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Gagal membuka file foto panorama 360°.",
		})
		return
	}
	defer f.Close()

	rawBytes, err := io.ReadAll(io.LimitReader(f, common.MaxPanorama360Bytes+1))
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Gagal membaca isi file foto panorama 360°.",
		})
		return
	}

	panoramaURL, storage, err := common.StorePanorama360Photo("scenes-360", rawBytes)
	if err != nil {
		status := http.StatusInternalServerError
		if errors.Is(err, common.ErrPhotoEmpty) ||
			errors.Is(err, common.ErrPhotoInvalidFormat) ||
			errors.Is(err, common.ErrPhotoTooLarge) ||
			errors.Is(err, common.ErrPanoramaTooLarge) {
			status = http.StatusBadRequest
		} else if errors.Is(err, common.ErrMediaScannerUnavailable) {
			status = http.StatusServiceUnavailable
		}
		c.JSON(status, gin.H{
			"status":  "error",
			"message": err.Error(),
		})
		return
	}

	c.JSON(http.StatusCreated, gin.H{
		"status":  "success",
		"message": "Foto panorama 360° berhasil diunggah.",
		"data": gin.H{
			"url":         panoramaURL,
			"storage":     storage,
			"size_bytes":  len(rawBytes),
			"uploaded_at": time.Now().UTC().Format(time.RFC3339),
		},
	})
}

// UploadShareCardPhoto POST /api/v1/destinations/share-card/upload-photo
// Mendukung 3 skema sekaligus: multipart/form-data (field photo/file), JSON photo_base64, dan JSON photo_url
func (h *Handler) UploadShareCardPhoto(c *gin.Context) {
	contentType := strings.ToLower(c.GetHeader("Content-Type"))

	// 1. Upload Multipart File (Kamera / Galeri HP)
	if strings.HasPrefix(contentType, "multipart/form-data") {
		fileHeader, err := c.FormFile("photo")
		if err != nil {
			fileHeader, err = c.FormFile("file")
		}
		if err != nil || fileHeader == nil {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "MISSING_PHOTO_FILE",
				"message": "Sertakan file foto pada field multipart 'photo' atau 'file'.",
			})
			return
		}
		f, err := fileHeader.Open()
		if err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Gagal membaca file foto yang diunggah."})
			return
		}
		defer f.Close()

		rawBytes, err := io.ReadAll(io.LimitReader(f, common.MaxPublicPhotoBytes+1))
		if err != nil {
			c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Gagal membaca isi file foto."})
			return
		}
		res, err := h.service.SaveUploadedSharePhoto(rawBytes, fileHeader.Filename, fileHeader.Header.Get("Content-Type"), "multipart")
		if err != nil {
			status := http.StatusBadRequest
			if errors.Is(err, common.ErrMediaScannerUnavailable) {
				status = http.StatusServiceUnavailable
			}
			c.JSON(status, gin.H{"status": "error", "message": err.Error()})
			return
		}
		c.JSON(http.StatusCreated, gin.H{
			"status":  "success",
			"message": "Foto pribadi berhasil diunggah untuk Stiker & Kartu Jejak WISGO.",
			"data":    res,
		})
		return
	}

	// 2. Upload JSON (photo_base64 atau photo_url)
	var body struct {
		PhotoBase64 string `json:"photo_base64"`
		PhotoURL    string `json:"photo_url"`
		FileName    string `json:"file_name"`
	}
	if err := c.ShouldBindJSON(&body); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_PHOTO_PAYLOAD",
			"message": "Kirim multipart 'photo', atau JSON {'photo_base64': '...'} / {'photo_url': 'https://...'}.",
		})
		return
	}

	if strings.TrimSpace(body.PhotoBase64) != "" {
		raw := strings.TrimSpace(body.PhotoBase64)
		// Delegate melalui helper service (via generate / base64 decode)
		if impl, ok := h.service.(*service); ok {
			res, err := impl.saveBase64SharePhoto(raw)
			if err != nil {
				c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
				return
			}
			c.JSON(http.StatusCreated, gin.H{
				"status":  "success",
				"message": "Foto base64 berhasil disimpan ke server WISGO.",
				"data":    res,
			})
			return
		}
	}

	photoURL := strings.TrimSpace(body.PhotoURL)
	if photoURL != "" && (strings.HasPrefix(photoURL, "http://") || strings.HasPrefix(photoURL, "https://") || strings.HasPrefix(photoURL, "/uploads/")) {
		res := &UploadedSharePhotoResponse{
			PhotoID:      fmt.Sprintf("scurl-%d", time.Now().UnixNano()%1000000),
			PhotoURL:     photoURL,
			UploadFormat: "url",
			MimeType:     "image/jpeg",
			SizeBytes:    0,
			UploadedAt:   time.Now().Format(time.RFC3339),
		}
		c.JSON(http.StatusCreated, gin.H{
			"status":  "success",
			"message": "URL foto custom berhasil divalidasi untuk Jejak WISGO.",
			"data":    res,
		})
		return
	}

	c.JSON(http.StatusBadRequest, gin.H{
		"status":  "error",
		"code":    "INVALID_PHOTO_SOURCE",
		"message": "Sumber foto tidak valid. Gunakan file multipart, photo_base64, atau photo_url http(s)://.",
	})
}

// GetShareCardHistory GET /api/v1/destinations/share-cards/history?user_id=...&destination_id=...&mode=...
func (h *Handler) GetShareCardHistory(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	destID := strings.TrimSpace(c.Query("destination_id"))
	mode := strings.TrimSpace(c.Query("mode"))

	records := h.service.ListSavedShareCards(userID, destID, mode)
	c.JSON(http.StatusOK, gin.H{
		"status": "success",
		"table":  "user_share_cards",
		"total":  len(records),
		"cards":  records,
	})
}

// DeleteShareCardHistory DELETE /api/v1/destinations/share-cards/:cardId?user_id=...
func (h *Handler) DeleteShareCardHistory(c *gin.Context) {
	cardID := strings.TrimSpace(c.Param("cardId"))
	userID := strings.TrimSpace(c.Query("user_id"))

	if err := h.service.DeleteSavedShareCard(cardID, userID); err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status":  "deleted",
		"card_id": cardID,
		"message": fmt.Sprintf("Kartu Jejak WISGO '%s' berhasil dihapus dari arsip cloud.", cardID),
	})
}

// GetDestinationShareCard GET /api/v1/destinations/:id/share-card
func (h *Handler) GetDestinationShareCard(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	req := buildShareCardReqFromQuery(c, false)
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
		"message": fmt.Sprintf("Kartu/Stiker Jejak WISGO '%s' (mode: %s) siap dibagikan tanpa link URL", card.LocationName, card.Mode),
		"data":    card,
	})
}

// PostDestinationShareCard POST /api/v1/destinations/:id/share-card
// Mendukung JSON body maupun multipart/form-data (upload foto pribadi langsung saat buat kartu/stiker)
func (h *Handler) PostDestinationShareCard(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	var req DestinationShareCardRequest
	contentType := strings.ToLower(c.GetHeader("Content-Type"))

	if strings.HasPrefix(contentType, "multipart/form-data") {
		req.UserID = strings.TrimSpace(c.PostForm("user_id"))
		req.TripID = strings.TrimSpace(c.PostForm("trip_id"))
		req.Mode = strings.TrimSpace(c.PostForm("mode"))
		req.ShowQRCode = parseOptionalBoolQuery(c.PostForm("show_qr_code"))
		req.ProposerName = strings.TrimSpace(c.PostForm("proposer_name"))
		req.CustomPhotoURL = strings.TrimSpace(c.PostForm("custom_photo_url"))
		req.CategoryLabel = strings.TrimSpace(c.PostForm("category_label"))
		req.Caption = strings.TrimSpace(c.PostForm("caption"))
		req.Tagline = strings.TrimSpace(c.PostForm("tagline"))
		if rawFac := strings.TrimSpace(c.PostForm("facilities")); rawFac != "" {
			for _, part := range strings.Split(rawFac, ",") {
				if p := strings.TrimSpace(part); p != "" {
					req.Facilities = append(req.Facilities, p)
				}
			}
		}
		if fileHeader, err := c.FormFile("photo"); err == nil && fileHeader != nil {
			if f, openErr := fileHeader.Open(); openErr == nil {
				rawBytes, readErr := io.ReadAll(io.LimitReader(f, common.DefaultMaxPhotoBytes+1))
				_ = f.Close()
				if readErr == nil && len(rawBytes) > 0 {
					uploaded, upErr := h.service.SaveUploadedSharePhoto(rawBytes, fileHeader.Filename, fileHeader.Header.Get("Content-Type"), "multipart")
					if upErr != nil {
						status := http.StatusBadRequest
						if errors.Is(upErr, common.ErrMediaScannerUnavailable) {
							status = http.StatusServiceUnavailable
						}
						c.JSON(status, gin.H{"status": "error", "message": upErr.Error()})
						return
					}
					if uploaded != nil {
						req.CustomPhotoURL = uploaded.PhotoURL
					}
				}
			}
		}
	} else {
		_ = c.ShouldBindJSON(&req)
	}

	if req.SaveToCloud == nil {
		saveTrue := true
		req.SaveToCloud = &saveTrue
	}
	if req.RequestBaseURL == "" {
		req.RequestBaseURL = detectRequestBaseURL(c)
	}
	if req.QRPayload == "" {
		req.QRPayload = strings.TrimSpace(c.Query("qr_payload"))
	}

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
		"message": fmt.Sprintf("Kartu/Stiker Jejak WISGO '%s' (mode: %s) berhasil dibuat & disimpan ke cloud", card.LocationName, card.Mode),
		"data":    card,
	})
}

// GetDestinationShareCardSVG GET /api/v1/destinations/:id/share-card.svg?mode=...&show_qr_code=...
func (h *Handler) GetDestinationShareCardSVG(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	req := buildShareCardReqFromQuery(c, false)
	_, svgBytes, _, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
}

// GetDestinationShareCardPNG GET /api/v1/destinations/:id/share-card.png?mode=...&show_qr_code=...
func (h *Handler) GetDestinationShareCardPNG(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	req := buildShareCardReqFromQuery(c, false)
	_, _, pngBytes, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": err.Error()})
		return
	}
	c.Data(http.StatusOK, "image/png", pngBytes)
}

// GetDestinationQRPNG GET /api/v1/destinations/:id/qr.png?size=320&qr_payload=...
// Menghasilkan gambar PNG QR Code ISO/IEC 18004 asli yang 100% bisa di-scan kamera HP & Google Lens.
func (h *Handler) GetDestinationQRPNG(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	dest, err := h.service.FindByID(id, false, 0, 0)
	if err != nil || dest == nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": fmt.Sprintf("destinasi '%s' tidak ditemukan", id)})
		return
	}
	size, _ := strconv.Atoi(strings.TrimSpace(c.Query("size")))
	payload := BuildShareDestinationQRPayload(detectRequestBaseURL(c), dest.ID, c.Query("qr_payload"))
	pngBytes, err := RenderRealQRPNG(payload, size)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"status": "error", "message": "Gagal merender QR Code PNG"})
		return
	}
	c.Header("X-WISGO-QR-Payload", payload)
	c.Data(http.StatusOK, "image/png", pngBytes)
}

// GetDestinationQRSVG GET /api/v1/destinations/:id/qr.svg?size=320&qr_payload=...
func (h *Handler) GetDestinationQRSVG(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	dest, err := h.service.FindByID(id, false, 0, 0)
	if err != nil || dest == nil {
		c.JSON(http.StatusNotFound, gin.H{"status": "error", "message": fmt.Sprintf("destinasi '%s' tidak ditemukan", id)})
		return
	}
	size, _ := strconv.Atoi(strings.TrimSpace(c.Query("size")))
	payload := BuildShareDestinationQRPayload(detectRequestBaseURL(c), dest.ID, c.Query("qr_payload"))
	svgBytes, err := RenderRealQRSVGStandalone(payload, size)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"status": "error", "message": "Gagal merender QR Code SVG"})
		return
	}
	c.Header("X-WISGO-QR-Payload", payload)
	c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
}

// GetExplorerQRPNG GET /api/v1/gamification/qr.png?user_id=...&size=320&qr_payload=...
func (h *Handler) GetExplorerQRPNG(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	size, _ := strconv.Atoi(strings.TrimSpace(c.Query("size")))
	payload := BuildShareExplorerQRPayload(detectRequestBaseURL(c), userID, c.Query("qr_payload"))
	pngBytes, err := RenderRealQRPNG(payload, size)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"status": "error", "message": "Gagal merender QR Code PNG"})
		return
	}
	c.Header("X-WISGO-QR-Payload", payload)
	c.Data(http.StatusOK, "image/png", pngBytes)
}

// GetExplorerQRSVG GET /api/v1/gamification/qr.svg?user_id=...&size=320&qr_payload=...
func (h *Handler) GetExplorerQRSVG(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	size, _ := strconv.Atoi(strings.TrimSpace(c.Query("size")))
	payload := BuildShareExplorerQRPayload(detectRequestBaseURL(c), userID, c.Query("qr_payload"))
	svgBytes, err := RenderRealQRSVGStandalone(payload, size)
	if err != nil {
		c.JSON(http.StatusInternalServerError, gin.H{"status": "error", "message": "Gagal merender QR Code SVG"})
		return
	}
	c.Header("X-WISGO-QR-Payload", payload)
	c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
}

// GetDestinationSharePreviewHTML GET /share/:id — Halaman preview web mobile-first saat QR di-scan kamera HP
func (h *Handler) GetDestinationSharePreviewHTML(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))
	saveFalse := false
	req := DestinationShareCardRequest{
		ProposerName:   strings.TrimSpace(c.Query("proposer_name")),
		RequestBaseURL: detectRequestBaseURL(c),
		SaveToCloud:    &saveFalse,
	}
	card, _, _, err := h.service.GenerateDestinationShareCard(id, req)
	if err != nil {
		c.Data(http.StatusNotFound, "text/html; charset=utf-8", []byte("<h1>Destinasi WISGO tidak ditemukan</h1>"))
		return
	}
	c.Data(http.StatusOK, "text/html; charset=utf-8", RenderDestinationPreviewHTML(card))
}

// GetExplorerSharePreviewHTML GET /share/explorer/:userId — Halaman preview Jejak Petualanganku saat QR di-scan kamera HP
func (h *Handler) GetExplorerSharePreviewHTML(c *gin.Context) {
	userID := strings.TrimSpace(c.Param("userId"))
	req := ExplorerFootprintShareRequest{
		UserID:         userID,
		FullName:       strings.TrimSpace(c.Query("full_name")),
		RequestBaseURL: detectRequestBaseURL(c),
	}
	card, _, _ := h.service.GenerateExplorerFootprintShareCard(req)
	c.Data(http.StatusOK, "text/html; charset=utf-8", RenderExplorerPreviewHTML(card))
}

// GetExplorerFootprintShareCard GET /api/v1/gamification/share-card & GET /api/v1/destinations/share-card/footprint
func (h *Handler) GetExplorerFootprintShareCard(c *gin.Context) {
	req := ExplorerFootprintShareRequest{
		UserID:           strings.TrimSpace(c.Query("user_id")),
		FullName:         strings.TrimSpace(c.Query("full_name")),
		FavoriteCategory: strings.TrimSpace(c.Query("favorite_category")),
		QRPayload:        strings.TrimSpace(c.Query("qr_payload")),
		RequestBaseURL:   detectRequestBaseURL(c),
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
	if req.RequestBaseURL == "" {
		req.RequestBaseURL = detectRequestBaseURL(c)
	}
	if req.QRPayload == "" {
		req.QRPayload = strings.TrimSpace(c.Query("qr_payload"))
	}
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
		UserID:         strings.TrimSpace(c.Query("user_id")),
		FullName:       strings.TrimSpace(c.Query("full_name")),
		QRPayload:      strings.TrimSpace(c.Query("qr_payload")),
		RequestBaseURL: detectRequestBaseURL(c),
	}
	_, svgBytes, _ := h.service.GenerateExplorerFootprintShareCard(req)
	c.Data(http.StatusOK, "image/svg+xml; charset=utf-8", svgBytes)
}

// GetExplorerFootprintShareCardPNG GET /api/v1/gamification/share-card.png
func (h *Handler) GetExplorerFootprintShareCardPNG(c *gin.Context) {
	req := ExplorerFootprintShareRequest{
		UserID:         strings.TrimSpace(c.Query("user_id")),
		FullName:       strings.TrimSpace(c.Query("full_name")),
		QRPayload:      strings.TrimSpace(c.Query("qr_payload")),
		RequestBaseURL: detectRequestBaseURL(c),
	}
	_, _, pngBytes := h.service.GenerateExplorerFootprintShareCard(req)
	c.Data(http.StatusOK, "image/png", pngBytes)
}

// PostSubmitClosureReport POST /api/v1/destinations/:id/report-closed & POST /api/v1/destinations/closure-reports
// Mendukung JSON maupun multipart/form-data (upload file foto & video bukti lapangan nyata dari Mobile)
func (h *Handler) PostSubmitClosureReport(c *gin.Context) {
	destID := strings.TrimSpace(c.Param("id"))
	var req CreateClosureReportRequest
	contentType := strings.ToLower(c.GetHeader("Content-Type"))

	if strings.HasPrefix(contentType, "multipart/form-data") {
		_ = c.Request.ParseMultipartForm(32 << 20)
		req.DestinationID = strings.TrimSpace(c.PostForm("destination_id"))
		req.DestinationName = strings.TrimSpace(c.PostForm("destination_name"))
		req.DestinationTitle = strings.TrimSpace(c.PostForm("destination_title"))
		req.CityRegency = strings.TrimSpace(c.PostForm("city_regency"))
		req.Region = strings.TrimSpace(c.PostForm("region"))
		req.UserID = strings.TrimSpace(c.PostForm("user_id"))
		req.ReporterName = strings.TrimSpace(c.PostForm("reporter_name"))
		req.ReporterPhone = strings.TrimSpace(c.PostForm("reporter_phone"))
		req.ReporterContact = strings.TrimSpace(c.PostForm("reporter_contact"))
		req.ClosureReason = strings.TrimSpace(c.PostForm("closure_reason"))
		req.Category = strings.TrimSpace(c.PostForm("category"))
		req.Description = strings.TrimSpace(c.PostForm("description"))
		req.PhotoEvidenceURL = strings.TrimSpace(c.PostForm("photo_evidence_url"))
		req.EvidencePhoto = strings.TrimSpace(c.PostForm("evidence_photo"))
		req.IncidentDate = strings.TrimSpace(c.PostForm("incident_date"))
		if v, err := strconv.ParseFloat(c.PostForm("latitude"), 64); err == nil {
			req.Latitude = v
		}
		if v, err := strconv.ParseFloat(c.PostForm("longitude"), 64); err == nil {
			req.Longitude = v
		}
		if p := parseOptionalBoolQuery(c.PostForm("is_permanent")); p != nil {
			req.IsPermanent = p
		}

		// Simpan file bukti foto asli bila dikirim lewat multipart 'photo' (khusus foto <= 5 MB)
		if photoHeader, err := c.FormFile("photo"); err == nil && photoHeader != nil {
			if f, openErr := photoHeader.Open(); openErr == nil {
				rawBytes, readErr := io.ReadAll(io.LimitReader(f, (5<<20)+1))
				_ = f.Close()
				if readErr == nil && len(rawBytes) > 0 {
					savedURL, saveErr := SaveClosureEvidenceFile(rawBytes, photoHeader.Filename, photoHeader.Header.Get("Content-Type"))
					if saveErr != nil {
						c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": saveErr.Error()})
						return
					}
					req.PhotoEvidenceURL = savedURL
				}
			}
		}
	} else {
		if err := c.ShouldBindJSON(&req); err != nil {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "INVALID_CLOSURE_REPORT_PAYLOAD",
				"message": "Payload laporan tidak valid: wajib menyertakan alasan penutupan (misal: GALODO / BANJIR) dan deskripsi kondisi lokasi.",
			})
			return
		}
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

	destName := id
	if dest != nil && strings.TrimSpace(dest.Name) != "" {
		destName = dest.Name
	} else if report != nil && strings.TrimSpace(report.DestinationName) != "" {
		destName = report.DestinationName
	}

	c.JSON(http.StatusOK, gin.H{
		"status":               "reopened",
		"message":              fmt.Sprintf("Lokasi '%s' telah dibuka kembali (REOPENED) dan tampil kembali di katalog publik WISGO.", destName),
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
