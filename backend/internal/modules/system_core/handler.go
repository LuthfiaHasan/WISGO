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
	// Publik: Katalog Kontrak & Notifikasi Publik; Endpoint sensitif dilindungi RBAC Admin Dispar
	rg.GET("/system/contracts", h.GetSystemContractsCatalog)
	rg.GET("/system/benchmark", middleware.RequireRoles("admin_dispar", "pokdarwis"), h.GetSystemBenchmarkAdmin)
	rg.POST("/system/benchmark/run", middleware.RequireRoles("admin_dispar", "pokdarwis"), h.GetSystemBenchmarkAdmin)
	rg.GET("/system/telemetry-logs", middleware.RequireRoles("admin_dispar", "pokdarwis"), h.GetTelemetryLogs)
	rg.GET("/notifications", h.GetSystemNotifications)
	rg.POST("/notifications/broadcast", middleware.RequireRoles("admin_dispar", "pokdarwis"), h.PostBroadcastNotification)
	rg.GET("/settings/discovery-radius", h.GetDiscoveryRadius)

	// Grup Chat Trip Go (Tabel trip_chat_messages — Auto-Delete > 90 Hari, Sinkron Tabel notifikasi, & Proteksi Peserta Lunas)
	rg.GET("/trips/:tripId/chat", h.GetTripChatMessages)
	rg.POST("/trips/:tripId/chat", middleware.RequireAuth(), h.PostTripChatMessage)
	rg.GET("/trips/:tripId/access-status", h.GetTripChatAccessStatus)
	rg.GET("/community/shared-trips/:id/chat", h.GetTripChatMessages)
	rg.POST("/community/shared-trips/:id/chat", middleware.RequireAuth(), h.PostTripChatMessage)
	rg.DELETE("/trips/chat/purge-expired", middleware.RequireRoles("admin_dispar"), h.DeleteExpiredTripChats)

	// Admin: Proteksi RBAC JWT (admin_dispar, admin_utama & pokdarwis)
	admin := rg.Group("/admin")
	admin.Use(middleware.RequireRoles("admin_dispar", "pokdarwis"))
	{
		admin.GET("/system/benchmark", h.GetSystemBenchmarkAdmin)
		admin.POST("/system/benchmark/run", h.GetSystemBenchmarkAdmin)
		admin.GET("/system/telemetry-logs", h.GetTelemetryLogs)
		admin.POST("/cache/flush", h.PostFlushCacheAdmin)
		admin.POST("/notifications/broadcast", h.PostBroadcastNotification)
		admin.PUT("/settings/discovery-radius", h.UpdateDiscoveryRadius)
	}
}

// GetTelemetryLogs GET /api/v1/system/telemetry-logs & GET /api/v1/admin/system/telemetry-logs
func (h *Handler) GetTelemetryLogs(c *gin.Context) {
	logs := middleware.GetRecentTelemetryLogs(50)
	c.JSON(http.StatusOK, gin.H{
		"status":         "ok",
		"table":          "api_telemetry_logs",
		"total_recorded": len(logs),
		"logs":           logs,
	})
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

// GetTripChatMessages GET /api/v1/trips/:tripId/chat & GET /api/v1/community/shared-trips/:id/chat
func (h *Handler) GetTripChatMessages(c *gin.Context) {
	tripID := strings.TrimSpace(c.Param("tripId"))
	if tripID == "" {
		tripID = strings.TrimSpace(c.Param("id"))
	}

	userID := strings.TrimSpace(c.Query("user_id"))
	senderRole := strings.TrimSpace(c.Query("role"))
	requirePaid := strings.EqualFold(strings.TrimSpace(c.Query("require_paid")), "true")
	if requirePaid && !h.service.IsUserAuthorizedForTripChat(tripID, userID, senderRole) {
		c.JSON(http.StatusForbidden, gin.H{
			"status":        "error",
			"code":          "CHAT_REQUIRES_PAID_REGISTRATION",
			"chat_unlocked": false,
			"message":       "Akses ditolak: Grup Chat hanya dapat diakses oleh peserta yang sudah mendaftar dan melunasi pembayaran Trip Go.",
		})
		return
	}

	messages, purgedCount := h.service.ListTripChatMessages(tripID)
	c.JSON(http.StatusOK, gin.H{
		"status":            "ok",
		"table":             "trip_chat_messages",
		"trip_id":           tripID,
		"access_policy":     "PAID_PARTICIPANTS_AND_HOST_ONLY",
		"retention_days":    90,
		"retention_policy":  "Auto-Delete > 90 Hari (PostgreSQL Trigger + Go Runtime Purge)",
		"auto_purged_count": purgedCount,
		"total_messages":    len(messages),
		"messages":          messages,
	})
}

// PostTripChatMessage POST /api/v1/trips/:tripId/chat & POST /api/v1/community/shared-trips/:id/chat
func (h *Handler) PostTripChatMessage(c *gin.Context) {
	tripID := strings.TrimSpace(c.Param("tripId"))
	if tripID == "" {
		tripID = strings.TrimSpace(c.Param("id"))
	}
	var req CreateTripChatRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Message) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_CHAT_PAYLOAD",
			"message": "Field 'message' wajib diisi untuk mengirim pesan ke Grup Chat Trip Go.",
		})
		return
	}

	authUserID := strings.TrimSpace(c.GetString("user_id"))
	authRole := strings.TrimSpace(c.GetString("user_role"))
	if bodyUID := strings.TrimSpace(req.UserID); bodyUID != "" && !strings.EqualFold(bodyUID, authUserID) {
		c.JSON(http.StatusForbidden, gin.H{
			"status":  "error",
			"code":    "CHAT_USER_ID_MISMATCH",
			"message": "Akses ditolak: identitas pengirim tidak sesuai dengan sesi login Anda.",
		})
		return
	}
	req.UserID = authUserID

	isAdmin := authRole == "admin_dispar" || authRole == "pokdarwis"
	isHost := h.service.IsTripHost(tripID, authUserID)
	if !isAdmin && !isHost && !h.service.IsUserAuthorizedForTripChat(tripID, authUserID, "") {
		c.JSON(http.StatusForbidden, gin.H{
			"status":        "error",
			"code":          "CHAT_REQUIRES_PAID_REGISTRATION",
			"chat_unlocked": false,
			"message":       "Akses ditolak: Grup Chat hanya dapat diakses oleh peserta yang sudah mendaftar dan melunasi pembayaran Trip Go.",
		})
		return
	}

	// Anti-spoofing peran: hanya Host terverifikasi atau Admin yang boleh memakai peran Host / pin pengumuman
	if isHost {
		req.SenderRole = "Host"
	} else if isAdmin {
		if strings.TrimSpace(req.SenderRole) == "" {
			req.SenderRole = "Admin"
		}
	} else {
		req.SenderRole = "Peserta"
		req.IsPinnedNotice = false
	}

	chatMsg, notifItem, purgedCount := h.service.CreateTripChatMessage(tripID, req)
	c.JSON(http.StatusCreated, gin.H{
		"status":            "sent",
		"table":             "trip_chat_messages",
		"retention_days":    90,
		"auto_purged_count": purgedCount,
		"chat_message":      chatMsg,
		"notification":      notifItem,
	})
}

// GetTripChatAccessStatus GET /api/v1/trips/:tripId/access-status?user_id=...
func (h *Handler) GetTripChatAccessStatus(c *gin.Context) {
	tripID := strings.TrimSpace(c.Param("tripId"))
	userID := strings.TrimSpace(c.Query("user_id"))
	role := strings.TrimSpace(c.Query("role"))
	unlocked := h.service.IsUserAuthorizedForTripChat(tripID, userID, role)
	c.JSON(http.StatusOK, gin.H{
		"status":        "ok",
		"trip_id":       tripID,
		"user_id":       userID,
		"chat_unlocked": unlocked,
	})
}

// DeleteExpiredTripChats DELETE /api/v1/trips/chat/purge-expired
func (h *Handler) DeleteExpiredTripChats(c *gin.Context) {
	purgedCount := h.service.PurgeExpiredTripChatMessages()
	c.JSON(http.StatusOK, gin.H{
		"status":            "purged",
		"retention_days":    90,
		"auto_purged_count": purgedCount,
		"message":           "Seluruh pesan chat & notifikasi chat yang berusia lebih dari 90 hari berhasil dihapus otomatis.",
	})
}
