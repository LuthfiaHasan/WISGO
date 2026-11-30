package auth

import (
	"log"
	"net/http"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

// Handler menangani request HTTP untuk domain Autentikasi & Profil (Gin Framework)
type Handler struct {
	service Service
}

// NewHandler membuat instance handler baru
func NewHandler(service Service) *Handler {
	return &Handler{service: service}
}

// RegisterRoutes mendaftarkan rute-rute auth ke Gin RouterGroup
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	rg.POST("/auth/request-otp", h.RequestOTP)
	rg.POST("/auth/verify-otp", h.VerifyOTP)
	rg.GET("/auth/me", h.GetCurrentUser)
	rg.GET("/users/saved", h.GetSavedPlaces)
	rg.POST("/users/saved", h.ToggleSavedPlace)
	rg.POST("/users/saved/:destination_id", h.ToggleSavedPlace)
}

// RequestOTP menangani POST /api/v1/auth/request-otp
func (h *Handler) RequestOTP(c *gin.Context) {
	var req OTPRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Nomor handphone wajib diisi dengan benar")
		return
	}

	otpCode, err := h.service.RequestOTP(req.PhoneNumber)
	if err != nil {
		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	normPhone, _ := NormalizePhoneNumber(req.PhoneNumber)
	if normPhone == "" {
		normPhone = req.PhoneNumber
	}

	common.Success(c, http.StatusOK, "Kode OTP 4 digit telah dikirimkan via WhatsApp/SMS", map[string]interface{}{
		"phone_number": normPhone,
		"otp_code_dev": otpCode,
		"expires_in":   300,
	})
}

// VerifyOTP menangani POST /api/v1/auth/verify-otp
func (h *Handler) VerifyOTP(c *gin.Context) {
	var req OTPVerifyRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Nomor handphone dan kode OTP wajib diisi")
		return
	}

	choice := req.LoginChoice
	if choice == "" && req.Role != "" {
		choice = req.Role
	}
	if choice == "" {
		choice = "wisata"
	}

	user, token, err := h.service.VerifyOTP(req.PhoneNumber, req.OTPCode, choice, req.FullName)
	if err != nil {
		common.Error(c, http.StatusUnauthorized, err.Error())
		return
	}

	common.Success(c, http.StatusOK, "Verifikasi OTP berhasil, selamat datang di Rancak.in!", AuthResponse{
		Token:       token,
		User:        *user,
		LoginChoice: choice,
	})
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

// GetCurrentUser menangani GET /api/v1/auth/me untuk memvalidasi token dan mengembalikan profil terbaru
func (h *Handler) GetCurrentUser(c *gin.Context) {
	authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
	if !strings.HasPrefix(authHeader, "Bearer ") {
		common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
		return
	}

	token := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer "))
	_, rawUserID, valid := middleware.ResolveTokenRole(token)
	rawUserID = strings.TrimSpace(rawUserID)
	if !valid || rawUserID == "" {
		common.Error(c, http.StatusUnauthorized, "Token tidak valid atau telah kedaluwarsa.")
		return
	}

	user, err := h.service.GetCurrentUser(rawUserID)
	if err != nil && strings.HasPrefix(token, "jwt-wisgo-") {
		// Token sesi dinamis memakai suffix timestamp: jwt-wisgo-[role-]<userID>-<unix>
		if lastDash := strings.LastIndex(rawUserID, "-"); lastDash > 0 && isAllDigits(rawUserID[lastDash+1:]) {
			user, err = h.service.GetCurrentUser(rawUserID[:lastDash])
		}
	}
	if err != nil {
		common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
		return
	}

	common.Success(c, http.StatusOK, "Profil pengguna berhasil dimuat", *user)
}

// GetSavedPlaces menangani GET /api/v1/users/saved
func (h *Handler) GetSavedPlaces(c *gin.Context) {
	userID := c.DefaultQuery("user_id", "usr-001")

	list, err := h.service.GetSavedPlaces(userID)
	if err != nil {
		log.Printf("[Auth ERROR] GetSavedPlaces(user_id=%s): %v", userID, err)
		common.Error(c, http.StatusInternalServerError, "Gagal memuat tempat tersimpan")
		return
	}

	common.Success(c, http.StatusOK, "Daftar tempat tersimpan berhasil dimuat", list)
}

// ToggleSavedPlace menangani POST /api/v1/users/saved dan POST /api/v1/users/saved/:destination_id
func (h *Handler) ToggleSavedPlace(c *gin.Context) {
	var req ToggleSavedRequest
	_ = c.ShouldBindJSON(&req)

	if req.DestinationID == "" {
		req.DestinationID = c.Param("destination_id")
	}
	if req.UserID == "" {
		req.UserID = c.Query("user_id")
	}

	// Resolve identity from Authorization Bearer token if user_id is still empty
	if req.UserID == "" {
		authHeader := c.GetHeader("Authorization")
		if authHeader != "" && strings.HasPrefix(authHeader, "Bearer ") {
			token := strings.TrimSpace(strings.TrimPrefix(authHeader, "Bearer "))
			if token == middleware.TokenTourist {
				req.UserID = "usr-001"
			}
		}
	}

	if strings.TrimSpace(req.UserID) == "" {
		common.Error(c, http.StatusBadRequest, "user_id wajib diisi untuk menyimpan atau menghapus tempat favorit", gin.H{
			"code": "MISSING_USER_ID",
		})
		return
	}

	if strings.TrimSpace(req.DestinationID) == "" {
		common.Error(c, http.StatusBadRequest, "destination_id wajib diisi", gin.H{
			"code": "MISSING_DESTINATION_ID",
		})
		return
	}

	res, err := h.service.ToggleSavedPlace(req.UserID, req.DestinationID)
	if err != nil {
		common.Error(c, http.StatusInternalServerError, "Gagal mengubah status simpan tempat")
		return
	}

	common.Success(c, http.StatusOK, "Status simpan tempat berhasil diperbarui", res)
}
