package system_core

import (
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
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
	// Publik: Katalog Kontrak 24 Endpoint, Telemetri SLA & Sistem Notifikasi In-App (Tabel notifikasi & api_telemetry_logs BE-1)
	rg.GET("/system/contracts", h.GetSystemContractsCatalog)
	rg.GET("/system/benchmark", h.GetSystemBenchmarkAdmin)
	rg.POST("/system/benchmark/run", h.GetSystemBenchmarkAdmin)
	rg.GET("/system/telemetry-logs", h.GetTelemetryLogs)
	rg.GET("/notifications", h.GetSystemNotifications)
	rg.POST("/notifications/broadcast", h.PostBroadcastNotification)

	// Grup Chat Trip Go (Tabel trip_chat_messages — Auto-Delete > 90 Hari, Sinkron Tabel notifikasi, & Proteksi Peserta Lunas)
	rg.GET("/trips/:tripId/chat", h.GetTripChatMessages)
	rg.POST("/trips/:tripId/chat", h.PostTripChatMessage)
	rg.GET("/trips/:tripId/access-status", h.GetTripChatAccessStatus)
	rg.POST("/trips/:tripId/pay-and-join", h.PostPayAndJoinTrip)
	rg.GET("/community/shared-trips/:id/chat", h.GetTripChatMessages)
	rg.POST("/community/shared-trips/:id/chat", h.PostTripChatMessage)
	rg.POST("/community/shared-trips/:id/pay-and-join", h.PostPayAndJoinTrip)
	rg.DELETE("/trips/chat/purge-expired", h.DeleteExpiredTripChats)

	// Admin: Proteksi RBAC JWT (admin_dispar, admin_utama & pokdarwis)
	admin := rg.Group("/admin")
	admin.Use(middleware.RequireRoles("admin_dispar", "pokdarwis"))
	{
		admin.GET("/system/benchmark", h.GetSystemBenchmarkAdmin)
		admin.POST("/system/benchmark/run", h.GetSystemBenchmarkAdmin)
		admin.GET("/system/telemetry-logs", h.GetTelemetryLogs)
		admin.POST("/cache/flush", h.PostFlushCacheAdmin)
		admin.POST("/notifications/broadcast", h.PostBroadcastNotification)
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

// GetSystemNotifications GET /api/v1/notifications
func (h *Handler) GetSystemNotifications(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	list := h.service.ListNotifications(userID)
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
		"status":             "ok",
		"table":              "trip_chat_messages",
		"trip_id":            tripID,
		"access_policy":      "PAID_PARTICIPANTS_AND_HOST_ONLY",
		"retention_days":     90,
		"retention_policy":   "Auto-Delete > 90 Hari (PostgreSQL Trigger + Go Runtime Purge)",
		"auto_purged_count":  purgedCount,
		"total_messages":     len(messages),
		"messages":           messages,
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

	if !h.service.IsUserAuthorizedForTripChat(tripID, req.UserID, req.SenderRole) {
		c.JSON(http.StatusForbidden, gin.H{
			"status":        "error",
			"code":          "CHAT_REQUIRES_PAID_REGISTRATION",
			"chat_unlocked": false,
			"message":       "Akses ditolak: Grup Chat hanya dapat diakses oleh peserta yang sudah mendaftar dan melunasi pembayaran Trip Go.",
		})
		return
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

// PostPayAndJoinTrip POST /api/v1/trips/:tripId/pay-and-join
func (h *Handler) PostPayAndJoinTrip(c *gin.Context) {
	tripID := strings.TrimSpace(c.Param("tripId"))
	if tripID == "" {
		tripID = strings.TrimSpace(c.Param("id"))
	}
	var req TripPaymentRegistrationRequest
	_ = c.ShouldBindJSON(&req)
	res := h.service.RegisterAndPayTrip(tripID, req)
	c.JSON(http.StatusCreated, gin.H{
		"status":  "paid",
		"message": "Pendaftaran & pembayaran Trip Go berhasil dilunasi. Akses Grup Chat telah dibuka.",
		"data":    res,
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

