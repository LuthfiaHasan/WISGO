package push

import (
	"errors"
	"net/http"
	"strings"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/gin-gonic/gin"
)

// Handler menangani request HTTP modul push notifications (registrasi perangkat & broadcast)
type Handler struct {
	service Service
}

// NewHandler membuat instance Handler modul push
func NewHandler(svc Service) *Handler {
	return &Handler{service: svc}
}

// RegisterRoutes mendaftarkan rute modul push ke Gin RouterGroup (/api/v1)
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.POST("/devices/register", h.RegisterDevice)
}

func isAllDigits(s string) bool {
	if s == "" {
		return false
	}
	for i := 0; i < len(s); i++ {
		if s[i] < '0' || s[i] > '9' {
			return false
		}
	}
	return true
}

// extractOptionalUserID mengambil user_id dari Bearer token bila valid; mengembalikan "" untuk guest
func extractOptionalUserID(authHeader string) string {
	authHeader = strings.TrimSpace(authHeader)
	if !strings.HasPrefix(authHeader, "Bearer ") {
		return ""
	}
	token := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer "))
	_, rawUserID, valid := middleware.ResolveTokenRole(token)
	rawUserID = strings.TrimSpace(rawUserID)
	if !valid || rawUserID == "" {
		return ""
	}
	if strings.HasPrefix(token, "jwt-wisgo-") {
		if lastDash := strings.LastIndex(rawUserID, "-"); lastDash > 0 && isAllDigits(rawUserID[lastDash+1:]) {
			return rawUserID[:lastDash]
		}
	}
	return rawUserID
}

// RegisterDevice menangani POST /api/v1/devices/register untuk guest maupun pengguna login
func (h *Handler) RegisterDevice(c *gin.Context) {
	var req RegisterDeviceRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pendaftaran perangkat tidak valid")
		return
	}

	userID := extractOptionalUserID(c.GetHeader("Authorization"))
	device, err := h.service.RegisterDevice(req, userID)
	if err != nil {
		if errors.Is(err, ErrInvalidDevicePayload) {
			common.Error(c, http.StatusBadRequest, err.Error())
			return
		}
		common.Error(c, http.StatusInternalServerError, "Gagal menyimpan pendaftaran perangkat")
		return
	}

	common.Success(c, http.StatusOK, "Perangkat berhasil didaftarkan untuk notifikasi", device)
}
