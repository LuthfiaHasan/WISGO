package system_core

import (
	"math"
	"net/http"
	"strconv"
	"strings"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/gin-gonic/gin"
)

// Handler menangani endpoint HTTP Gin untuk modul system_core
type Handler struct {
	service Service
}

// NewHandler membuat instance Handler baru
func NewHandler(service Service) *Handler {
	return &Handler{
		service: service,
	}
}

// RegisterRoutes mendaftarkan seluruh endpoint system_core ke router group
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	// Publik: Katalog Kontrak 24 Endpoint & Sistem Notifikasi In-App (Tabel notifikasi BE-1)
	rg.GET("/system/contracts", h.GetSystemContractsCatalog)
	rg.GET("/notifications", h.GetSystemNotifications)
	rg.POST("/notifications/broadcast", h.PostBroadcastNotification)
	rg.GET("/settings/discovery-radius", h.GetDiscoveryRadius)

	// Admin: Proteksi RBAC JWT (admin_dispar, admin_utama & pokdarwis)
	admin := rg.Group("/admin")
	admin.Use(middleware.RequireRoles("admin_dispar", "pokdarwis"))
	{
		admin.GET("/system/benchmark", h.GetSystemBenchmarkAdmin)
		admin.POST("/cache/flush", h.PostFlushCacheAdmin)
		admin.POST("/notifications/broadcast", h.PostBroadcastNotification)
		admin.PUT("/settings/discovery-radius", h.UpdateDiscoveryRadius)
	}
}

// GetSystemContractsCatalog GET /api/v1/system/contracts
func (h *Handler) GetSystemContractsCatalog(c *gin.Context) {
	sprintFilter := strings.TrimSpace(c.Query("sprint"))
	resp := h.service.GetContractsCatalog(sprintFilter)
	c.JSON(http.StatusOK, resp)
}

// GetSystemBenchmarkAdmin GET /api/v1/admin/system/benchmark
func (h *Handler) GetSystemBenchmarkAdmin(c *gin.Context) {
	resp := h.service.GetBenchmark()
	c.JSON(http.StatusOK, resp)
}

// PostFlushCacheAdmin POST /api/v1/admin/cache/flush
func (h *Handler) PostFlushCacheAdmin(c *gin.Context) {
	role := c.GetString("role")
	if role == "" {
		role = c.GetHeader("X-Authenticated-Role")
	}

	resp := h.service.FlushCache(role)
	c.JSON(http.StatusOK, resp)
}

func parseOptionalNotificationGPS(c *gin.Context) (bool, float64, float64) {
	latStr := strings.TrimSpace(c.Query("lat"))
	lngStr := strings.TrimSpace(c.Query("lng"))
	if latStr == "" || lngStr == "" {
		return false, 0, 0
	}
	lat, err1 := strconv.ParseFloat(latStr, 64)
	lng, err2 := strconv.ParseFloat(lngStr, 64)
	if err1 != nil || err2 != nil || !isValidNotificationGPS(lat, lng) {
		return false, 0, 0
	}
	return true, lat, lng
}

// GetSystemNotifications GET /api/v1/notifications
func (h *Handler) GetSystemNotifications(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	hasGPS, lat, lng := parseOptionalNotificationGPS(c)

	radiusKm := 0.0
	if rawRadius := strings.TrimSpace(c.Query("radius_km")); rawRadius != "" {
		if parsed, err := strconv.ParseFloat(rawRadius, 64); err == nil && !math.IsNaN(parsed) && !math.IsInf(parsed, 0) && parsed > 0 {
			radiusKm = parsed
		}
	}

	list := h.service.ListNotificationsWithLocation(userID, hasGPS, lat, lng, radiusKm)
	c.JSON(http.StatusOK, gin.H{
		"status":        "ok",
		"total":         len(list),
		"notifications": list,
	})
}

// PostBroadcastNotification POST /api/v1/notifications/broadcast
func (h *Handler) PostBroadcastNotification(c *gin.Context) {
	var req BroadcastNotificationRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Title) == "" {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": "Field 'title' dan 'message' wajib diisi."})
		return
	}
	created := h.service.BroadcastNotification(req)
	c.JSON(http.StatusCreated, gin.H{
		"status":       "broadcasted",
		"notification": created,
	})
}

// GetDiscoveryRadius GET /api/v1/settings/discovery-radius
func (h *Handler) GetDiscoveryRadius(c *gin.Context) {
	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": "Setelan radius notifikasi dan penemuan destinasi berhasil dimuat.",
		"data": gin.H{
			"discovery_radius_km": h.service.GetDiscoveryRadiusKm(),
		},
	})
}

// UpdateDiscoveryRadius PUT /api/v1/admin/settings/discovery-radius
func (h *Handler) UpdateDiscoveryRadius(c *gin.Context) {
	var req struct {
		DiscoveryRadiusKm float64 `json:"discovery_radius_km"`
	}
	if err := c.ShouldBindJSON(&req); err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": "Payload tidak valid; sertakan field numerik 'discovery_radius_km' (10–500 km).",
		})
		return
	}
	updated, err := h.service.UpdateDiscoveryRadiusKm(req.DiscoveryRadiusKm)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"message": err.Error(),
		})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status":  "success",
		"message": "Radius notifikasi dan penemuan global berhasil diperbarui.",
		"data": gin.H{
			"discovery_radius_km": updated,
		},
	})
}
