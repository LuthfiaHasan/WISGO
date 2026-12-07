package auth

import (
	"errors"
	"io"
	"log"
	"net/http"
	"strconv"
	"strings"
	"time"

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
	rg.PUT("/auth/profile", h.UpdateProfile)
	rg.PATCH("/auth/me", h.UpdateProfile)
	rg.POST("/auth/profile/avatar", h.UploadProfileAvatar)
	rg.GET("/regions/provinces", h.GetRegionProvinces)
	rg.GET("/regions/cities", h.GetRegionCities)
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

	user, fallbackToken, isNewUser, err := h.service.VerifyOTPSession(req.PhoneNumber, req.OTPCode, choice, req.FullName)
	if err != nil {
		common.Error(c, http.StatusUnauthorized, err.Error())
		return
	}

	token := fallbackToken
	now := time.Now()
	if signed, signErr := middleware.SignHMACToken(map[string]interface{}{
		"sub":  user.ID,
		"name": user.FullName,
		"role": user.Role,
		"iat":  now.Unix(),
		"exp":  now.Add(30 * 24 * time.Hour).Unix(),
	}, ""); signErr == nil && signed != "" {
		token = signed
	}

	common.Success(c, http.StatusOK, "Verifikasi OTP berhasil, selamat datang di Rancak.in!", AuthResponse{
		Token:             token,
		User:              *user,
		LoginChoice:       choice,
		IsNewUser:         isNewUser,
		IsProfileComplete: user.IsProfileComplete,
	})
}

func stripDynamicTokenTimestamp(userID string) (string, bool) {
	lastDash := strings.LastIndex(userID, "-")
	if lastDash <= 0 || lastDash >= len(userID)-1 {
		return "", false
	}
	if _, err := strconv.ParseInt(userID[lastDash+1:], 10, 64); err != nil {
		return "", false
	}
	return userID[:lastDash], true
}

func resolveBearerUserID(authHeader string, mapTouristPreset bool) (string, string, bool) {
	header := strings.TrimSpace(authHeader)
	if !strings.HasPrefix(header, "Bearer ") {
		return "", "", false
	}
	token := strings.TrimSpace(strings.TrimPrefix(header, "Bearer "))
	if mapTouristPreset && token == middleware.TokenTourist {
		return "usr-001", token, true
	}
	_, rawUserID, valid := middleware.ResolveTokenRole(token)
	rawUserID = strings.TrimSpace(rawUserID)
	if !valid || rawUserID == "" {
		return "", token, false
	}
	return rawUserID, token, true
}

// GetCurrentUser menangani GET /api/v1/auth/me untuk memvalidasi token dan mengembalikan profil terbaru
func (h *Handler) GetCurrentUser(c *gin.Context) {
	rawUserID, token, ok := resolveBearerUserID(c.GetHeader("Authorization"), false)
	if !ok {
		authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
		if !strings.HasPrefix(authHeader, "Bearer ") {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid atau telah kedaluwarsa.")
		return
	}

	user, err := h.service.GetCurrentUser(rawUserID)
	if err != nil && strings.HasPrefix(token, "jwt-wisgo-") {
		// Token sesi dinamis memakai suffix timestamp: jwt-wisgo-[role-]<userID>-<unix>
		if stripped, ok := stripDynamicTokenTimestamp(rawUserID); ok {
			user, err = h.service.GetCurrentUser(stripped)
		}
	}
	if err != nil {
		common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
		return
	}

	common.Success(c, http.StatusOK, "Profil pengguna berhasil dimuat", *user)
}

// UpdateProfile menangani PUT /api/v1/auth/profile dan PATCH /api/v1/auth/me untuk menyimpan profil wisatawan ke database
func (h *Handler) UpdateProfile(c *gin.Context) {
	rawUserID, token, ok := resolveBearerUserID(c.GetHeader("Authorization"), false)
	if !ok {
		authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
		if !strings.HasPrefix(authHeader, "Bearer ") {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid atau telah kedaluwarsa.")
		return
	}

	var req UpdateProfileRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembaruan profil tidak valid.")
		return
	}

	user, err := h.service.UpdateProfile(rawUserID, req)
	if errors.Is(err, ErrUserNotFound) && strings.HasPrefix(token, "jwt-wisgo-") {
		if stripped, ok := stripDynamicTokenTimestamp(rawUserID); ok {
			user, err = h.service.UpdateProfile(stripped, req)
		}
	}
	if err != nil {
		switch {
		case errors.Is(err, ErrProfileNameRequired), errors.Is(err, ErrProfileInvalidEmail), errors.Is(err, ErrProfileUserIDMissing):
			common.Error(c, http.StatusBadRequest, err.Error())
		case errors.Is(err, ErrUserNotFound):
			common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
		default:
			log.Printf("[Auth ERROR] UpdateProfile(user_id=%s): %v", rawUserID, err)
			common.Error(c, http.StatusInternalServerError, "Gagal memperbarui profil pengguna.")
		}
		return
	}

	common.Success(c, http.StatusOK, "Profil pengguna berhasil diperbarui", *user)
}

// UploadProfileAvatar menangani POST /api/v1/auth/profile/avatar (multipart field "avatar")
// untuk mengunggah foto profil wisatawan dan menyimpannya ke kolom users.avatar_url.
func (h *Handler) UploadProfileAvatar(c *gin.Context) {
	rawUserID, token, ok := resolveBearerUserID(c.GetHeader("Authorization"), false)
	if !ok {
		authHeader := strings.TrimSpace(c.GetHeader("Authorization"))
		if !strings.HasPrefix(authHeader, "Bearer ") {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid atau telah kedaluwarsa.")
		return
	}

	fileHeader, err := c.FormFile("avatar")
	if err != nil {
		fileHeader, err = c.FormFile("file")
		if err != nil {
			common.Error(c, http.StatusBadRequest, "File foto profil (field 'avatar') wajib disertakan.")
			return
		}
	}

	f, err := fileHeader.Open()
	if err != nil {
		common.Error(c, http.StatusBadRequest, "Gagal membaca file foto profil.")
		return
	}
	defer f.Close()

	data, err := io.ReadAll(io.LimitReader(f, maxAvatarUploadBytes+1))
	if err != nil {
		common.Error(c, http.StatusBadRequest, "Gagal membaca isi file foto profil.")
		return
	}

	avatarURL, err := storeProfileAvatar(rawUserID, data)
	if err != nil {
		switch {
		case errors.Is(err, ErrAvatarFileTooLarge), errors.Is(err, ErrAvatarInvalidImage):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			log.Printf("[Auth ERROR] UploadProfileAvatar(user_id=%s): %v", rawUserID, err)
			common.Error(c, http.StatusInternalServerError, "Gagal menyimpan foto profil.")
		}
		return
	}

	req := UpdateProfileRequest{AvatarURL: &avatarURL}
	user, err := h.service.UpdateProfile(rawUserID, req)
	if errors.Is(err, ErrUserNotFound) && strings.HasPrefix(token, "jwt-wisgo-") {
		if stripped, ok := stripDynamicTokenTimestamp(rawUserID); ok {
			user, err = h.service.UpdateProfile(stripped, req)
		}
	}
	if err != nil {
		if errors.Is(err, ErrUserNotFound) {
			common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
			return
		}
		log.Printf("[Auth ERROR] UploadProfileAvatar UpdateProfile(user_id=%s): %v", rawUserID, err)
		common.Error(c, http.StatusInternalServerError, "Foto tersimpan, namun gagal memperbarui profil pengguna.")
		return
	}

	common.Success(c, http.StatusOK, "Foto profil berhasil diunggah", map[string]interface{}{
		"avatar_url": avatarURL,
		"user":       *user,
	})
}

// GetSavedPlaces menangani GET /api/v1/users/saved
func (h *Handler) GetSavedPlaces(c *gin.Context) {
	userID := strings.TrimSpace(c.Query("user_id"))
	if userID == "" {
		if resolved, token, ok := resolveBearerUserID(c.GetHeader("Authorization"), true); ok {
			if strings.HasPrefix(token, "jwt-wisgo-") {
				if stripped, ok := stripDynamicTokenTimestamp(resolved); ok {
					resolved = stripped
				}
			}
			userID = resolved
		}
	}
	if userID == "" {
		userID = "usr-001"
	}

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
	if strings.TrimSpace(req.UserID) == "" {
		if resolved, token, ok := resolveBearerUserID(c.GetHeader("Authorization"), true); ok {
			if strings.HasPrefix(token, "jwt-wisgo-") {
				if stripped, ok := stripDynamicTokenTimestamp(resolved); ok {
					resolved = stripped
				}
			}
			req.UserID = resolved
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
