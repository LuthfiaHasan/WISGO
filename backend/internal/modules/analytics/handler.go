package analytics

import (
	"net/http"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

// Handler menangani request HTTP untuk domain Analitik Eksekutif Dispar Sumbar (Gin Framework)
type Handler struct {
	service Service
}

// NewHandler membuat instance handler analitik baru
func NewHandler(service Service) *Handler {
	return &Handler{service: service}
}

// RegisterRoutes mendaftarkan rute analitik ke Gin RouterGroup
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.GET("/analytics/dispar/summary", middleware.RequireRoles("admin_dispar", "pokdarwis"), h.GetDisparAnalyticsSummary)
	rg.GET("/analytics/dispar/visitor-origins", middleware.RequireRoles("admin_dispar", "pokdarwis"), h.GetVisitorOrigins)
}

// GetDisparAnalyticsSummary menangani GET /api/v1/analytics/dispar/summary
func (h *Handler) GetDisparAnalyticsSummary(c *gin.Context) {
	summary, err := h.service.GetDisparAnalyticsSummary()
	if err != nil {
		common.LogAndRespondInternalError(c, "Gagal memuat ringkasan analitik eksekutif.", err)
		return
	}

	common.Success(c, http.StatusOK, "Ringkasan analitik eksekutif Dispar Sumbar berhasil dimuat", summary)
}

// GetVisitorOrigins menangani GET /api/v1/analytics/dispar/visitor-origins
func (h *Handler) GetVisitorOrigins(c *gin.Context) {
	origins, err := h.service.GetVisitorOrigins()
	if err != nil {
		common.LogAndRespondInternalError(c, "Gagal memuat distribusi asal wisatawan.", err)
		return
	}

	common.Success(c, http.StatusOK, "Distribusi asal wisatawan Dispar Sumbar berhasil dimuat", origins)
}

