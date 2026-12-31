package auth

import (
	"errors"
	"io"
	"net/http"
	"os"
	"strings"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/gin-gonic/gin"
)

// Handler menangani request HTTP untuk domain Autentikasi, Sesi, & Profil (Gin Framework)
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
	rg.POST("/auth/google", h.GoogleLogin)
	rg.POST("/auth/admin/login", h.AdminLogin)
	rg.POST("/auth/refresh", h.RefreshToken)
	rg.POST("/auth/logout", h.Logout)
	rg.POST("/auth/logout-all", middleware.RequireAuth(), h.LogoutAll)
	rg.POST("/auth/forgot-password", h.ForgotPassword)
	rg.POST("/auth/reset-password", h.ResetPassword)

	rg.GET("/auth/me", h.GetCurrentUser)
	rg.PUT("/auth/profile", h.UpdateProfile)
	rg.PATCH("/auth/me", h.UpdateProfile)
	rg.POST("/auth/profile/avatar", h.UploadProfileAvatar)
	rg.POST("/auth/delete-account", h.RequestAccountDeletion)
	rg.POST("/auth/cancel-delete-account", h.CancelAccountDeletion)
	rg.GET("/regions/provinces", h.GetRegionProvinces)
	rg.GET("/regions/cities", h.GetRegionCities)
	rg.GET("/users/saved", h.GetSavedPlaces)
	rg.POST("/users/saved", h.ToggleSavedPlace)
	rg.POST("/users/saved/:destination_id", h.ToggleSavedPlace)
}

func isProductionEnv() bool {
	return strings.EqualFold(strings.TrimSpace(os.Getenv("APP_ENV")), "production")
}

func resolveSessionCookiePolicy(c *gin.Context) (http.SameSite, bool) {
	var sameSite http.SameSite
	switch strings.ToLower(strings.TrimSpace(os.Getenv("COOKIE_SAMESITE"))) {
	case "lax":
		sameSite = http.SameSiteLaxMode
	case "none":
		sameSite = http.SameSiteNoneMode
	default:
		sameSite = http.SameSiteStrictMode
	}

	isHTTPS := false
	if c != nil {
		if c.Request != nil && c.Request.TLS != nil {
			isHTTPS = true
		} else if strings.EqualFold(c.GetHeader("X-Forwarded-Proto"), "https") {
			isHTTPS = true
		}
	}
	// Browser modern menolak cookie SameSite=None jika atribut Secure=false.
	secureCookie := isProductionEnv() || isHTTPS || sameSite == http.SameSiteNoneMode
	return sameSite, secureCookie
}

func setSessionCookies(c *gin.Context, accessToken, refreshToken string, accessMaxAgeSec int) {
	sameSite, secureCookie := resolveSessionCookiePolicy(c)
	c.SetSameSite(sameSite)
	if accessToken != "" {
		c.SetCookie(middleware.AdminSessionCookieName, accessToken, accessMaxAgeSec, "/", "", secureCookie, true)
	}
	if refreshToken != "" {
		c.SetCookie(middleware.RefreshTokenCookieName, refreshToken, 7*24*3600, "/api/v1/auth", "", secureCookie, true)
	}
}

func clearSessionCookies(c *gin.Context) {
	sameSite, secureCookie := resolveSessionCookiePolicy(c)
	c.SetSameSite(sameSite)
	c.SetCookie(middleware.AdminSessionCookieName, "", -1, "/", "", secureCookie, true)
	c.SetCookie(middleware.RefreshTokenCookieName, "", -1, "/api/v1/auth", "", secureCookie, true)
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

	payload := map[string]interface{}{
		"phone_number": normPhone,
		"expires_in":   300,
	}
	// Jangan pernah bocorkan kode OTP dalam respons HTTP di environment production
	if !isProductionEnv() {
		payload["otp_code_dev"] = otpCode
	}

	common.Success(c, http.StatusOK, "Kode OTP 4 digit telah dikirimkan via WhatsApp/SMS", payload)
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

	user, _, isNewUser, err := h.service.VerifyOTPSession(req.PhoneNumber, req.OTPCode, choice, req.FullName)
	if err != nil {
		common.Error(c, http.StatusUnauthorized, err.Error())
		return
	}

	accessToken, refreshToken, expiresIn, err := h.service.IssueSessionTokens(user, c.GetHeader("User-Agent"), c.ClientIP())
	if err != nil {
		common.LogAndRespondInternalError(c, "Gagal menerbitkan sesi autentikasi.", err)
		return
	}

	common.Success(c, http.StatusOK, "Verifikasi OTP berhasil, selamat datang di Rancak.in!", AuthResponse{
		Token:             accessToken,
		RefreshToken:      refreshToken,
		ExpiresIn:         expiresIn,
		User:              *user,
		LoginChoice:       choice,
		IsNewUser:         isNewUser,
		IsProfileComplete: user.IsProfileComplete,
	})
}

// GoogleLogin menangani POST /api/v1/auth/google dengan verifikasi ID Token RS256 (Android/iOS) atau Access Token (Web).
func (h *Handler) GoogleLogin(c *gin.Context) {
	var req GoogleLoginRequest
	if err := c.ShouldBindJSON(&req); err != nil || (strings.TrimSpace(req.IDToken) == "" && strings.TrimSpace(req.AccessToken) == "") {
		common.Error(c, http.StatusBadRequest, "Token autentikasi Google (id_token atau access_token) wajib disertakan.")
		return
	}

	resp, err := h.service.LoginWithGoogle(c.Request.Context(), req.IDToken, req.AccessToken, c.GetHeader("User-Agent"), c.ClientIP())
	if err != nil {
		switch {
		case errors.Is(err, ErrGoogleAuthNotConfigured):
			common.Error(c, http.StatusServiceUnavailable, err.Error(), gin.H{"code": "GOOGLE_AUTH_NOT_CONFIGURED"})
		case errors.Is(err, ErrGoogleEmailUnverified):
			common.Error(c, http.StatusUnauthorized, err.Error(), gin.H{"code": "UNVERIFIED_GOOGLE_EMAIL"})
		case errors.Is(err, ErrGoogleTokenInvalid):
			common.Error(c, http.StatusUnauthorized, err.Error(), gin.H{"code": "INVALID_GOOGLE_TOKEN"})
		case errors.Is(err, ErrGoogleAdminForbidden):
			common.Error(c, http.StatusForbidden, err.Error(), gin.H{"code": "FORBIDDEN_ADMIN_GOOGLE_LOGIN"})
		case errors.Is(err, ErrGoogleEmailConflict):
			common.Error(c, http.StatusConflict, err.Error(), gin.H{"code": "GOOGLE_EMAIL_CONFLICT"})
		default:
			common.LogAndRespondInternalError(c, "Gagal memproses autentikasi Google.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Login Google berhasil, selamat datang di Rancak.in!", resp)
}

// AdminLogin menangani POST /api/v1/auth/admin/login dengan verifikasi bcrypt + proteksi brute-force + HttpOnly cookie.
func (h *Handler) AdminLogin(c *gin.Context) {
	var req AdminLoginRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Email dan kata sandi wajib diisi dengan format valid.")
		return
	}

	resp, err := h.service.AdminLogin(req.Email, req.Password, c.GetHeader("User-Agent"), c.ClientIP())
	if err != nil {
		switch {
		case errors.Is(err, ErrAccountLocked):
			common.Error(c, http.StatusTooManyRequests, err.Error(), gin.H{"code": "ACCOUNT_LOCKED"})
		case errors.Is(err, ErrAdminRoleRequired):
			common.Error(c, http.StatusForbidden, err.Error(), gin.H{"code": "FORBIDDEN_ADMIN_ONLY"})
		case errors.Is(err, ErrInvalidCredentials):
			common.Error(c, http.StatusUnauthorized, err.Error(), gin.H{"code": "INVALID_CREDENTIALS"})
		default:
			common.LogAndRespondInternalError(c, "Gagal memproses login admin.", err)
		}
		return
	}

	setSessionCookies(c, resp.Token, resp.RefreshToken, int(resp.ExpiresIn))
	common.Success(c, http.StatusOK, "Login Admin Dispar berhasil terverifikasi.", resp)
}

// RefreshToken menangani POST /api/v1/auth/refresh dengan rotasi refresh token & deteksi reuse.
func (h *Handler) RefreshToken(c *gin.Context) {
	var req RefreshTokenRequest
	_ = c.ShouldBindJSON(&req)

	refreshToken := strings.TrimSpace(req.RefreshToken)
	if refreshToken == "" {
		if cookieVal, err := c.Cookie(middleware.RefreshTokenCookieName); err == nil {
			refreshToken = strings.TrimSpace(cookieVal)
		}
	}
	if refreshToken == "" {
		common.Error(c, http.StatusUnauthorized, "Refresh token wajib disertakan.", gin.H{"code": "MISSING_REFRESH_TOKEN"})
		return
	}

	resp, err := h.service.RefreshSession(refreshToken, c.GetHeader("User-Agent"), c.ClientIP())
	if err != nil {
		clearSessionCookies(c)
		common.Error(c, http.StatusUnauthorized, "Sesi tidak valid atau telah kedaluwarsa. Silakan login kembali.", gin.H{"code": "INVALID_REFRESH_TOKEN"})
		return
	}

	setSessionCookies(c, resp.Token, resp.RefreshToken, int(resp.ExpiresIn))
	common.Success(c, http.StatusOK, "Sesi berhasil diperbarui.", resp)
}

// Logout menangani POST /api/v1/auth/logout (Server-Side Sign Out: cabut JTI & refresh token + hapus cookie).
func (h *Handler) Logout(c *gin.Context) {
	var req LogoutRequest
	_ = c.ShouldBindJSON(&req)

	token := middleware.ExtractBearerOrCookieToken(c)
	_, _, jti, expUnix, _ := middleware.ResolveTokenClaims(token)

	refreshToken := strings.TrimSpace(req.RefreshToken)
	if refreshToken == "" {
		if cookieVal, err := c.Cookie(middleware.RefreshTokenCookieName); err == nil {
			refreshToken = strings.TrimSpace(cookieVal)
		}
	}

	_ = h.service.Logout(jti, expUnix, refreshToken)
	clearSessionCookies(c)
	common.Success(c, http.StatusOK, "Logout berhasil. Sesi telah dicabut di server.", gin.H{
		"signed_out": true,
	})
}

// LogoutAll menangani POST /api/v1/auth/logout-all (cabut seluruh sesi aktif akun di semua perangkat).
func (h *Handler) LogoutAll(c *gin.Context) {
	userID := strings.TrimSpace(c.GetString("user_id"))
	if userID == "" {
		common.Error(c, http.StatusUnauthorized, "Autentikasi diperlukan.")
		return
	}

	if err := h.service.LogoutAll(userID); err != nil {
		common.LogAndRespondInternalError(c, "Gagal mencabut seluruh sesi pengguna.", err)
		return
	}
	if jti := strings.TrimSpace(c.GetString("token_jti")); jti != "" {
		expUnix, _ := c.Get("token_exp")
		expVal, _ := expUnix.(int64)
		middleware.RevokeTokenJTI(jti, expVal)
	}
	clearSessionCookies(c)
	common.Success(c, http.StatusOK, "Seluruh sesi aktif pada semua perangkat berhasil diakhiri.", gin.H{
		"signed_out_all": true,
	})
}

// ForgotPassword menangani POST /api/v1/auth/forgot-password (anti-enumeration, single-use SHA-256 token).
func (h *Handler) ForgotPassword(c *gin.Context) {
	var req ForgotPasswordRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Alamat email yang valid wajib diisi.")
		return
	}

	devToken, err := h.service.RequestPasswordReset(req.Email, c.ClientIP())
	if err != nil {
		if errors.Is(err, ErrProfileInvalidEmail) {
			common.Error(c, http.StatusBadRequest, err.Error())
			return
		}
		common.LogAndRespondInternalError(c, "Gagal memproses permintaan reset kata sandi.", err)
		return
	}

	payload := gin.H{
		"expires_in": 900,
	}
	if !isProductionEnv() && devToken != "" {
		payload["reset_token_dev"] = devToken
	}

	common.Success(c, http.StatusOK, "Jika email terdaftar, tautan reset kata sandi telah dikirimkan dan berlaku 15 menit.", payload)
}

// ResetPassword menangani POST /api/v1/auth/reset-password.
func (h *Handler) ResetPassword(c *gin.Context) {
	var req ResetPasswordRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Token reset dan kata sandi baru wajib diisi.")
		return
	}

	if err := h.service.ResetPassword(req.Token, req.NewPassword); err != nil {
		switch {
		case errors.Is(err, ErrWeakPassword), errors.Is(err, ErrResetTokenInvalid):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Gagal mengatur ulang kata sandi.", err)
		}
		return
	}

	clearSessionCookies(c)
	common.Success(c, http.StatusOK, "Kata sandi berhasil diperbarui dan seluruh sesi lama telah dicabut. Silakan login kembali.", gin.H{
		"password_reset": true,
	})
}

func resolveAuthenticatedUserID(c *gin.Context, mapTouristPreset bool) (string, bool) {
	token := middleware.ExtractBearerOrCookieToken(c)
	if token == "" {
		return "", false
	}
	_, rawUserID, _, _, valid := middleware.ResolveTokenClaims(token)
	rawUserID = strings.TrimSpace(rawUserID)
	if !valid || rawUserID == "" {
		return "", false
	}
	if mapTouristPreset && rawUserID == "user-tourist-01" {
		return "usr-001", true
	}
	return rawUserID, true
}

// GetCurrentUser menangani GET /api/v1/auth/me untuk memvalidasi token dan mengembalikan profil terbaru
func (h *Handler) GetCurrentUser(c *gin.Context) {
	rawUserID, ok := resolveAuthenticatedUserID(c, false)
	if !ok {
		if middleware.ExtractBearerOrCookieToken(c) == "" {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid, kedaluwarsa, atau telah logout.")
		return
	}

	user, err := h.service.GetCurrentUser(rawUserID)
	if err != nil {
		if errors.Is(err, ErrAccountDeleted) {
			clearSessionCookies(c)
			common.Error(c, http.StatusUnauthorized, err.Error())
			return
		}
		common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
		return
	}

	common.Success(c, http.StatusOK, "Profil pengguna berhasil dimuat", *user)
}

// RequestAccountDeletion menangani POST /api/v1/auth/delete-account (jadwalkan hapus akun dengan masa tenggang 7 hari)
func (h *Handler) RequestAccountDeletion(c *gin.Context) {
	rawUserID, ok := resolveAuthenticatedUserID(c, false)
	if !ok {
		if middleware.ExtractBearerOrCookieToken(c) == "" {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid, kedaluwarsa, atau telah logout.")
		return
	}

	user, err := h.service.RequestAccountDeletion(rawUserID)
	if err != nil {
		switch {
		case errors.Is(err, ErrUserNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrAccountDeleted):
			clearSessionCookies(c)
			common.Error(c, http.StatusUnauthorized, err.Error())
		case errors.Is(err, ErrAdminDeletionForbidden):
			common.Error(c, http.StatusForbidden, err.Error())
		case errors.Is(err, ErrAccountDeletionBlocked):
			common.Error(c, http.StatusConflict, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Gagal mengajukan penghapusan akun.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Penghapusan akun telah dijadwalkan dengan masa tenggang 7 hari.", gin.H{
		"deletion_scheduled_at": user.DeletionScheduledAt,
		"grace_period_days":     7,
		"user":                  *user,
	})
}

// CancelAccountDeletion menangani POST /api/v1/auth/cancel-delete-account (batalkan jadwal hapus akun selama masa tenggang 7 hari)
func (h *Handler) CancelAccountDeletion(c *gin.Context) {
	rawUserID, ok := resolveAuthenticatedUserID(c, false)
	if !ok {
		if middleware.ExtractBearerOrCookieToken(c) == "" {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid, kedaluwarsa, atau telah logout.")
		return
	}

	user, err := h.service.CancelAccountDeletion(rawUserID)
	if err != nil {
		switch {
		case errors.Is(err, ErrUserNotFound):
			common.Error(c, http.StatusNotFound, err.Error())
		case errors.Is(err, ErrAccountDeleted):
			clearSessionCookies(c)
			common.Error(c, http.StatusUnauthorized, err.Error())
		case errors.Is(err, ErrDeletionNotScheduled):
			common.Error(c, http.StatusBadRequest, err.Error())
		default:
			common.LogAndRespondInternalError(c, "Gagal membatalkan penghapusan akun.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Pengajuan penghapusan akun berhasil dibatalkan. Akun Anda tetap aktif.", gin.H{
		"deletion_scheduled_at": nil,
		"user":                  *user,
	})
}

// UpdateProfile menangani PUT /api/v1/auth/profile dan PATCH /api/v1/auth/me untuk menyimpan profil wisatawan ke database
func (h *Handler) UpdateProfile(c *gin.Context) {
	rawUserID, ok := resolveAuthenticatedUserID(c, false)
	if !ok {
		if middleware.ExtractBearerOrCookieToken(c) == "" {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid, kedaluwarsa, atau telah logout.")
		return
	}

	var req UpdateProfileRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembaruan profil tidak valid.")
		return
	}

	user, err := h.service.UpdateProfile(rawUserID, req)
	if err != nil {
		switch {
		case errors.Is(err, ErrProfileNameRequired), errors.Is(err, ErrProfileInvalidEmail), errors.Is(err, ErrProfileInvalidPhone), errors.Is(err, ErrProfileUserIDMissing):
			common.Error(c, http.StatusBadRequest, err.Error())
		case errors.Is(err, ErrProfilePhoneTaken), errors.Is(err, ErrProfileEmailTaken):
			common.Error(c, http.StatusConflict, err.Error())
		case errors.Is(err, ErrUserNotFound):
			common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
		default:
			common.LogAndRespondInternalError(c, "Gagal memperbarui profil pengguna.", err)
		}
		return
	}

	common.Success(c, http.StatusOK, "Profil pengguna berhasil diperbarui", *user)
}

// UploadProfileAvatar menangani POST /api/v1/auth/profile/avatar (multipart field "avatar")
// untuk mengunggah foto profil wisatawan dan menyimpannya ke kolom users.avatar_url.
func (h *Handler) UploadProfileAvatar(c *gin.Context) {
	rawUserID, ok := resolveAuthenticatedUserID(c, false)
	if !ok {
		if middleware.ExtractBearerOrCookieToken(c) == "" {
			common.Error(c, http.StatusUnauthorized, "Header Authorization Bearer token wajib disertakan.")
			return
		}
		common.Error(c, http.StatusUnauthorized, "Token tidak valid, kedaluwarsa, atau telah logout.")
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
			common.LogAndRespondInternalError(c, "Gagal menyimpan foto profil.", err)
		}
		return
	}

	req := UpdateProfileRequest{AvatarURL: &avatarURL}
	user, err := h.service.UpdateProfile(rawUserID, req)
	if err != nil {
		if errors.Is(err, ErrUserNotFound) {
			common.Error(c, http.StatusNotFound, "Profil pengguna tidak ditemukan.")
			return
		}
		common.LogAndRespondInternalError(c, "Foto tersimpan, namun gagal memperbarui profil pengguna.", err)
		return
	}

	common.Success(c, http.StatusOK, "Foto profil berhasil diunggah", map[string]interface{}{
		"avatar_url": avatarURL,
		"user":       *user,
	})
}

// GetSavedPlaces menangani GET /api/v1/users/saved dengan perlindungan Anti-IDOR
func (h *Handler) GetSavedPlaces(c *gin.Context) {
	queryUserID := strings.TrimSpace(c.Query("user_id"))
	token := middleware.ExtractBearerOrCookieToken(c)
	var userID string

	if token != "" {
		authUID, ok := resolveAuthenticatedUserID(c, true)
		if !ok {
			common.Error(c, http.StatusUnauthorized, "Token autentikasi tidak valid atau telah berakhir.")
			return
		}
		if queryUserID != "" && queryUserID != authUID {
			common.Error(c, http.StatusForbidden, "Akses ditolak: Anda tidak berhak melihat daftar simpan milik pengguna lain.", gin.H{
				"code": "USER_ID_MISMATCH",
			})
			return
		}
		userID = authUID
	} else {
		if isProductionEnv() {
			common.Error(c, http.StatusUnauthorized, "Autentikasi Bearer token wajib disertakan untuk mengakses tempat tersimpan.")
			return
		}
		userID = queryUserID
		if userID == "" {
			userID = "usr-001"
		}
	}

	list, err := h.service.GetSavedPlaces(userID)
	if err != nil {
		common.LogAndRespondInternalError(c, "Gagal memuat tempat tersimpan.", err)
		return
	}

	common.Success(c, http.StatusOK, "Daftar tempat tersimpan berhasil dimuat", list)
}

// ToggleSavedPlace menangani POST /api/v1/users/saved dan POST /api/v1/users/saved/:destination_id (Anti-IDOR)
func (h *Handler) ToggleSavedPlace(c *gin.Context) {
	var req ToggleSavedRequest
	_ = c.ShouldBindJSON(&req)

	if req.DestinationID == "" {
		req.DestinationID = c.Param("destination_id")
	}
	if req.UserID == "" {
		req.UserID = c.Query("user_id")
	}

	token := middleware.ExtractBearerOrCookieToken(c)
	if token != "" {
		authUID, ok := resolveAuthenticatedUserID(c, true)
		if !ok {
			common.Error(c, http.StatusUnauthorized, "Token autentikasi tidak valid atau telah berakhir.")
			return
		}
		if strings.TrimSpace(req.UserID) != "" && strings.TrimSpace(req.UserID) != authUID {
			common.Error(c, http.StatusForbidden, "Akses ditolak: Anda tidak berhak mengubah tempat favorit pengguna lain.", gin.H{
				"code": "USER_ID_MISMATCH",
			})
			return
		}
		req.UserID = authUID
	} else if isProductionEnv() {
		common.Error(c, http.StatusUnauthorized, "Autentikasi Bearer token wajib disertakan untuk mengubah tempat tersimpan.")
		return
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
		common.LogAndRespondInternalError(c, "Gagal mengubah status simpan tempat.", err)
		return
	}

	common.Success(c, http.StatusOK, "Status simpan tempat berhasil diperbarui", res)
}
