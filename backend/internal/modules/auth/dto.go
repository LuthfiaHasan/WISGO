package auth

import (
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// OTPRequest payload permintaan kirim kode OTP
type OTPRequest struct {
	PhoneNumber string `json:"phone_number" binding:"required"`
}

// OTPVerifyRequest payload verifikasi kode OTP
type OTPVerifyRequest struct {
	PhoneNumber string `json:"phone_number" binding:"required"`
	OTPCode     string `json:"otp_code" binding:"required"`
	FullName    string `json:"full_name,omitempty"`
	LoginChoice string `json:"login_choice,omitempty"` // "wisata" (Wisatawan: input wisata) atau "event" (Vendor: input event)
	Role        string `json:"role,omitempty"`         // "tourist" atau "vendor"
}

// AdminLoginRequest payload login kredensial email & password untuk Admin Dispar / Pokdarwis
type AdminLoginRequest struct {
	Email    string `json:"email" binding:"required,email"`
	Password string `json:"password" binding:"required"`
}

// GoogleLoginRequest payload autentikasi menggunakan Google OIDC ID Token (Android/iOS) atau Access Token (Web)
type GoogleLoginRequest struct {
	IDToken     string `json:"id_token,omitempty"`
	AccessToken string `json:"access_token,omitempty"`
}

// RefreshTokenRequest payload rotasi refresh token
type RefreshTokenRequest struct {
	RefreshToken string `json:"refresh_token"`
}

// LogoutRequest payload logout sesi (opsional menyertakan refresh_token)
type LogoutRequest struct {
	RefreshToken string `json:"refresh_token,omitempty"`
}

// ForgotPasswordRequest payload permintaan token reset kata sandi
type ForgotPasswordRequest struct {
	Email string `json:"email" binding:"required,email"`
}

// ResetPasswordRequest payload eksekusi reset kata sandi dengan token satu kali pakai
type ResetPasswordRequest struct {
	Token       string `json:"token" binding:"required"`
	NewPassword string `json:"new_password" binding:"required"`
}

// AuthResponse respon sukses login & token JWT
type AuthResponse struct {
	Token             string      `json:"token"`
	RefreshToken      string      `json:"refresh_token,omitempty"`
	ExpiresIn         int64       `json:"expires_in,omitempty"`
	User              models.User `json:"user"`
	LoginChoice       string      `json:"login_choice,omitempty"` // Opsi awal login terpilih: "wisata" atau "event"
	IsNewUser         bool        `json:"is_new_user"`
	IsProfileComplete bool        `json:"is_profile_complete"`
}

// UpdateProfileRequest payload untuk melengkapi/memperbarui data diri user yang sedang login
type UpdateProfileRequest struct {
	FullName              string  `json:"full_name"`
	Origin                *string `json:"origin,omitempty"`
	OriginProvinceID      *string `json:"origin_province_id,omitempty"`
	OriginProvinceName    *string `json:"origin_province_name,omitempty"`
	OriginCityID          *string `json:"origin_city_id,omitempty"`
	OriginCityName        *string `json:"origin_city_name,omitempty"`
	Email                 *string `json:"email,omitempty"`
	PhoneNumber           *string `json:"phone_number,omitempty"`
	EmergencyContactName  *string `json:"emergency_contact_name,omitempty"`
	EmergencyContactPhone *string `json:"emergency_contact_phone,omitempty"`
	AvatarURL             *string `json:"avatar_url,omitempty"`
	IsProfileComplete     *bool   `json:"is_profile_complete,omitempty"`
}

// ToggleSavedRequest payload simpan/hapus tempat favorit
type ToggleSavedRequest struct {
	UserID        string `json:"user_id" binding:"required"`
	DestinationID string `json:"destination_id" binding:"required"`
}

// ToggleSavedResponse respon status bookmark
type ToggleSavedResponse struct {
	DestinationID string `json:"destination_id"`
	IsSaved       bool   `json:"is_saved"`
	TotalSaved    int    `json:"total_saved"`
}

// UserAuthCredentials menyimpan data keamanan kredensial pengguna (tidak pernah di-serialize ke JSON)
type UserAuthCredentials struct {
	User                models.User
	PasswordHash        string
	FailedLoginAttempts int
	LockedUntil         *time.Time
}

// UserSessionRecord merepresentasikan sesi aktif pada tabel user_sessions
type UserSessionRecord struct {
	ID               string
	UserID           string
	TokenJTI         string
	RefreshTokenHash string
	UserAgent        string
	IPAddress        string
	ExpiresAt        time.Time
	RevokedAt        *time.Time
	CreatedAt        time.Time
}

// PasswordResetTokenRecord merepresentasikan token reset password satu kali pakai
type PasswordResetTokenRecord struct {
	ID          string
	UserID      string
	TokenHash   string
	ExpiresAt   time.Time
	UsedAt      *time.Time
	RequestedIP string
	CreatedAt   time.Time
}
