package auth

import (
	"context"
	"crypto/rand"
	"errors"
	"fmt"
	"log"
	"math/big"
	"net/mail"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

var (
	ErrProfileNameRequired  = errors.New("nama lengkap wajib diisi")
	ErrProfileInvalidEmail  = errors.New("format email tidak valid")
	ErrProfileUserIDMissing = errors.New("user_id wajib diisi")
	ErrInvalidCredentials   = errors.New("email atau kata sandi salah")
	ErrAccountLocked        = errors.New("akun sementara dikunci karena terlalu banyak percobaan gagal. Coba lagi nanti")
	ErrAdminRoleRequired      = errors.New("akses ditolak: akun ini tidak memiliki hak akses panel admin")
	ErrRefreshTokenInvalid    = errors.New("refresh token tidak valid atau sesi telah berakhir")
	ErrAccountDeleted         = errors.New("akun Anda telah dihapus secara permanen")
	ErrAccountDeletionBlocked = errors.New("akun tidak dapat dihapus karena masih memiliki transaksi Escrow Open Trip yang aktif")
	ErrAdminDeletionForbidden = errors.New("akun administrator tidak dapat dihapus melalui aplikasi wisatawan")
	ErrDeletionNotScheduled   = errors.New("tidak ada pengajuan penghapusan akun yang aktif")
	ErrGoogleAuthNotConfigured = errors.New("login Google belum dikonfigurasi pada server")
	ErrGoogleTokenInvalid      = errors.New("token autentikasi Google tidak valid atau telah kedaluwarsa")
	ErrGoogleEmailUnverified   = errors.New("email pada akun Google Anda belum terverifikasi")
	ErrGoogleAdminForbidden    = errors.New("akun administrator wajib masuk melalui portal admin menggunakan kata sandi")
	ErrGoogleEmailConflict     = errors.New("email Google ini sudah terdaftar pada akun WhatsApp lain. Silakan masuk menggunakan nomor WhatsApp")
	ErrProfileInvalidPhone     = errors.New("format nomor WhatsApp tidak valid (gunakan awalan 08 atau 628)")
	ErrProfilePhoneTaken       = errors.New("nomor WhatsApp tersebut sudah digunakan oleh akun lain")
	ErrProfileEmailTaken       = errors.New("alamat email tersebut sudah digunakan oleh akun lain")
)

const (
	maxAdminFailedAttempts     = 5
	adminLockoutDuration       = 15 * time.Minute
	defaultAccessTokenTTL      = 30 * time.Minute
	defaultRefreshTokenTTL     = 7 * 24 * time.Hour
	passwordResetTokenTTL      = 15 * time.Minute
	accountDeletionGracePeriod = 7 * 24 * time.Hour
)

// Service antarmuka logika bisnis murni untuk Autentikasi, Sesi, & Profil
type Service interface {
	RequestOTP(phone string) (string, error)
	VerifyOTP(phone, code string, options ...string) (*models.User, string, error)
	VerifyOTPSession(phone, code string, options ...string) (*models.User, string, bool, error)
	IssueSessionTokens(user *models.User, userAgent, ipAddr string) (accessToken string, refreshToken string, expiresIn int64, err error)
	LoginWithGoogle(ctx context.Context, idToken, accessToken, userAgent, ipAddr string) (*AuthResponse, error)
	AdminLogin(email, password, userAgent, ipAddr string) (*AuthResponse, error)
	RefreshSession(refreshToken, userAgent, ipAddr string) (*AuthResponse, error)
	Logout(jti string, expUnix int64, refreshToken string) error
	LogoutAll(userID string) error
	RequestPasswordReset(email, ipAddr string) (devToken string, err error)
	ResetPassword(rawToken, newPassword string) error
	EnsureBootstrapAdmin(email, password string) error
	IsTokenJTIRevoked(jti string) bool

	GetCurrentUser(userID string) (*models.User, error)
	UpdateProfile(userID string, req UpdateProfileRequest) (*models.User, error)
	RequestAccountDeletion(userID string) (*models.User, error)
	CancelAccountDeletion(userID string) (*models.User, error)
	GetSavedPlaces(userID string) ([]models.SavedPlace, error)
	ToggleSavedPlace(userID, destinationID string) (*ToggleSavedResponse, error)
}

type authService struct {
	repo            Repository
	allowDevBypass  bool
	whitelistedDev  map[string]struct{}
	accessTokenTTL  time.Duration
	refreshTokenTTL time.Duration
	googleVerifier  GoogleTokenVerifier
}

// NewService membuat instance baru dari AuthService dengan opsi pembatasan bypass dev
func NewService(repo Repository, allowDevBypass ...bool) Service {
	bypass := true
	if len(allowDevBypass) > 0 {
		bypass = allowDevBypass[0]
	}
	return NewServiceWithGoogle(repo, bypass, nil)
}

// NewServiceWithGoogle membuat instance AuthService beserta verifier OIDC Google opsional.
func NewServiceWithGoogle(repo Repository, allowDevBypass bool, verifier GoogleTokenVerifier) Service {
	whitelist := map[string]struct{}{
		"628127578953":  {}, // Nomor demo resmi rancak.in
		"6281211112222": {}, // Nomor demo pengujian otomatis
		"628123456789":  {}, // Nomor demo tambahan
		"6281275789530": {},
	}

	return &authService{
		repo:            repo,
		allowDevBypass:  allowDevBypass,
		whitelistedDev:  whitelist,
		accessTokenTTL:  defaultAccessTokenTTL,
		refreshTokenTTL: defaultRefreshTokenTTL,
		googleVerifier:  verifier,
	}
}

func generateSecureOTP() string {
	n, err := rand.Int(rand.Reader, big.NewInt(9000))
	if err != nil {
		return "4829"
	}
	return fmt.Sprintf("%04d", n.Int64()+1000)
}

func (s *authService) RequestOTP(phone string) (string, error) {
	if phone == "" {
		return "", errors.New("Nomor handphone wajib diisi")
	}

	normalizedPhone, err := NormalizePhoneNumber(phone)
	if err != nil {
		return "", err
	}

	otpCode := generateSecureOTP()

	// Hanya cetak banner OTP di mode development; di produksi tidak boleh membocorkan OTP ke log konsol
	if s.allowDevBypass {
		log.Printf("\n"+
			"======================================================================\n"+
			"[AUTH OTP DEV] KODE VERIFIKASI WHATSAPP RANCAK.IN\n"+
			"  Target Nomor : %s\n"+
			"  KODE OTP     : >>> %s <<<\n"+
			"  Masa Berlaku : 300 Detik (5 Menit)\n"+
			"======================================================================\n",
			common.RedactSensitive(normalizedPhone), otpCode,
		)
	}

	if err := s.repo.SaveOTP(normalizedPhone, otpCode, 300*time.Second); err != nil {
		return "", err
	}

	return otpCode, nil
}

func isPlaceholderName(name string) bool {
	switch strings.ToLower(strings.TrimSpace(name)) {
	case "", "wisatawan", "wisatawan wisgo", "wisatawan ranah minang", "vendor event ranah minang":
		return true
	default:
		return false
	}
}

func (s *authService) VerifyOTP(phone, code string, options ...string) (*models.User, string, error) {
	user, token, _, err := s.VerifyOTPSession(phone, code, options...)
	return user, token, err
}

func (s *authService) IssueSessionTokens(user *models.User, userAgent, ipAddr string) (string, string, int64, error) {
	if user == nil || strings.TrimSpace(user.ID) == "" {
		return "", "", 0, ErrUserNotFound
	}
	now := time.Now()
	jti := middleware.GenerateTokenJTI()
	accessExp := now.Add(s.accessTokenTTL)
	refreshExp := now.Add(s.refreshTokenTTL)

	accessToken, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":  user.ID,
		"name": user.FullName,
		"role": user.Role,
		"jti":  jti,
		"iat":  now.Unix(),
		"exp":  accessExp.Unix(),
	}, "")
	if err != nil {
		return "", "", 0, err
	}

	refreshToken, err := GenerateOpaqueToken(32)
	if err != nil {
		return "", "", 0, err
	}

	sessID, _ := GenerateOpaqueToken(16)
	sess := UserSessionRecord{
		ID:               "sess-" + sessID[:24],
		UserID:           user.ID,
		TokenJTI:         jti,
		RefreshTokenHash: HashTokenSHA256(refreshToken),
		UserAgent:        strings.TrimSpace(userAgent),
		IPAddress:        strings.TrimSpace(ipAddr),
		ExpiresAt:        refreshExp,
		CreatedAt:        now,
	}
	if err := s.repo.CreateSession(sess); err != nil {
		return "", "", 0, err
	}

	return accessToken, refreshToken, int64(s.accessTokenTTL.Seconds()), nil
}

func (s *authService) VerifyOTPSession(phone, code string, options ...string) (*models.User, string, bool, error) {
	if phone == "" || code == "" {
		return nil, "", false, errors.New("Nomor handphone dan kode OTP wajib diisi")
	}

	normalizedPhone, err := NormalizePhoneNumber(phone)
	if err != nil {
		return nil, "", false, err
	}

	isBypassCode := (code == "1234" || code == "2486")
	_, isWhitelisted := s.whitelistedDev[normalizedPhone]
	if isBypassCode && s.allowDevBypass && isWhitelisted {
		// Bypass QA development hanya berlaku untuk nomor whitelist resmi di luar production
	} else {
		storedCode, exists := s.repo.GetOTP(normalizedPhone)
		if !exists || storedCode != code {
			if isBypassCode && !s.allowDevBypass {
				return nil, "", false, errors.New("kode bypass pengujian dinonaktifkan di lingkungan produksi")
			}
			return nil, "", false, errors.New("Kode OTP salah atau telah kadaluarsa")
		}
		_ = s.repo.DeleteOTP(normalizedPhone)
	}

	choice := "wisata"
	customName := ""
	if len(options) > 0 && strings.TrimSpace(options[0]) != "" {
		choice = strings.ToLower(strings.TrimSpace(options[0]))
	}
	if len(options) > 1 && strings.TrimSpace(options[1]) != "" {
		customName = strings.TrimSpace(options[1])
	}

	role := "tourist"
	defaultName := "Wisatawan Ranah Minang"
	if choice == "event" || choice == "vendor" {
		role = "vendor"
		defaultName = "Vendor Event Ranah Minang"
	}
	finalName := defaultName
	if customName != "" {
		finalName = customName
	}

	user, userExists := s.repo.FindUserByPhone(normalizedPhone)
	// Lazy finalization: jika akun lama sudah melewati masa tenggang 7 hari,
	// finalisasi permanen lalu perlakukan nomor HP sebagai pendaftaran baru yang bersih.
	if userExists && user != nil && user.DeletionScheduledAt != nil && !time.Now().UTC().Before(*user.DeletionScheduledAt) {
		_ = s.finalizeAndRevokeUser(user.ID)
		user = nil
		userExists = false
	}
	isNewUser := !userExists
	if !userExists {
		idBuf := make([]byte, 6)
		_, _ = rand.Read(idBuf)
		newUser := models.User{
			ID:                fmt.Sprintf("usr-%x", idBuf),
			PhoneNumber:       normalizedPhone,
			FullName:          finalName,
			Role:              role,
			IsProfileComplete: customName != "" && !isPlaceholderName(customName),
			CreatedAt:         time.Now(),
		}
		if err := s.repo.CreateUser(newUser); err != nil {
			return nil, "", false, err
		}
		user = &newUser
	} else {
		updated := false
		if !user.IsProfileComplete && !isPlaceholderName(user.FullName) {
			user.IsProfileComplete = true
			updated = true
		}
		if customName != "" && user.FullName != customName {
			user.FullName = customName
			if !isPlaceholderName(customName) {
				user.IsProfileComplete = true
			}
			updated = true
		}
		if (choice == "event" || choice == "vendor") && user.Role != "vendor" && user.Role != "admin_dispar" {
			user.Role = "vendor"
			updated = true
		}
		if updated {
			_ = s.repo.CreateUser(*user)
		}
	}

	accessToken, _, _, err := s.IssueSessionTokens(user, "wisgo-mobile", "")
	if err != nil {
		return nil, "", false, err
	}
	return user, accessToken, isNewUser, nil
}

func (s *authService) LoginWithGoogle(ctx context.Context, idToken, accessToken, userAgent, ipAddr string) (*AuthResponse, error) {
	if s.googleVerifier == nil {
		return nil, ErrGoogleAuthNotConfigured
	}

	var (
		identity *GoogleIdentity
		err      error
	)
	if strings.TrimSpace(idToken) != "" {
		identity, err = s.googleVerifier.Verify(ctx, idToken)
	} else if strings.TrimSpace(accessToken) != "" {
		identity, err = s.googleVerifier.VerifyAccessToken(ctx, accessToken)
	} else {
		return nil, ErrGoogleTokenInvalid
	}
	if err != nil {
		return nil, err
	}
	if identity == nil || strings.TrimSpace(identity.Sub) == "" || strings.TrimSpace(identity.Email) == "" {
		return nil, ErrGoogleTokenInvalid
	}
	if !identity.EmailVerified {
		return nil, ErrGoogleEmailUnverified
	}

	sub := strings.TrimSpace(identity.Sub)
	email := strings.ToLower(strings.TrimSpace(identity.Email))

	// 1. Cari akun aktif berdasarkan Google OIDC Subject ID (stabil meski email berubah)
	user, found := s.repo.FindUserByGoogleSub(sub)
	if found && user != nil && user.DeletionScheduledAt != nil && !time.Now().UTC().Before(*user.DeletionScheduledAt) {
		_ = s.finalizeAndRevokeUser(user.ID)
		user = nil
		found = false
	}

	if found && user != nil {
		if isProtectedAdminRole(user.Role) {
			return nil, ErrGoogleAdminForbidden
		}
		updated := false
		if strings.TrimSpace(user.AvatarURL) == "" && strings.TrimSpace(identity.Picture) != "" {
			user.AvatarURL = strings.TrimSpace(identity.Picture)
			updated = true
		}
		if isPlaceholderName(user.FullName) && strings.TrimSpace(identity.Name) != "" {
			user.FullName = strings.TrimSpace(identity.Name)
			updated = true
		}
		if updated {
			_ = s.repo.CreateUser(*user)
		}

		accessToken, refreshToken, expiresIn, err := s.IssueSessionTokens(user, userAgent, ipAddr)
		if err != nil {
			return nil, err
		}
		return &AuthResponse{
			Token:             accessToken,
			RefreshToken:      refreshToken,
			ExpiresIn:         expiresIn,
			User:              *user,
			LoginChoice:       "wisata",
			IsNewUser:         false,
			IsProfileComplete: user.IsProfileComplete,
		}, nil
	}

	// 2. Cek apakah email sudah dimiliki akun lain (cegah login admin & cegah pre-hijacking akun OTP)
	if cred, emailExists := s.repo.FindUserCredentialsByEmail(email); emailExists && cred != nil {
		if cred.User.DeletionScheduledAt != nil && !time.Now().UTC().Before(*cred.User.DeletionScheduledAt) {
			_ = s.finalizeAndRevokeUser(cred.User.ID)
		} else if isProtectedAdminRole(cred.User.Role) {
			return nil, ErrGoogleAdminForbidden
		} else {
			return nil, ErrGoogleEmailConflict
		}
	}

	// 3. Buat akun wisatawan baru yang tertaut ke google_sub
	fullName := strings.TrimSpace(identity.Name)
	if fullName == "" {
		fullName = "Wisatawan Ranah Minang"
	}
	idBuf := make([]byte, 6)
	_, _ = rand.Read(idBuf)
	newUser := models.User{
		ID:                fmt.Sprintf("usr-%x", idBuf),
		PhoneNumber:       "",
		FullName:          fullName,
		Role:              "tourist",
		Email:             email,
		AvatarURL:         strings.TrimSpace(identity.Picture),
		GoogleSub:         sub,
		IsProfileComplete: false,
		CreatedAt:         time.Now(),
	}
	if err := s.repo.CreateUser(newUser); err != nil {
		return nil, err
	}

	accessToken, refreshToken, expiresIn, err := s.IssueSessionTokens(&newUser, userAgent, ipAddr)
	if err != nil {
		return nil, err
	}
	return &AuthResponse{
		Token:             accessToken,
		RefreshToken:      refreshToken,
		ExpiresIn:         expiresIn,
		User:              newUser,
		LoginChoice:       "wisata",
		IsNewUser:         true,
		IsProfileComplete: false,
	}, nil
}

func (s *authService) AdminLogin(email, password, userAgent, ipAddr string) (*AuthResponse, error) {
	trimmedEmail := strings.ToLower(strings.TrimSpace(email))
	if trimmedEmail == "" || password == "" {
		return nil, ErrInvalidCredentials
	}

	cred, found := s.repo.FindUserCredentialsByEmail(trimmedEmail)
	if !found || cred == nil {
		// Eksekusi verifikasi dummy singkat agar timing tidak terlalu jauh berbeda (anti timing enumeration)
		_ = VerifyPassword("$2a$12$invalidhashplaceholderpadding000000000000000000000000000", password)
		return nil, ErrInvalidCredentials
	}

	// Cek apakah akun sedang terkunci akibat brute-force
	if cred.LockedUntil != nil && time.Now().Before(*cred.LockedUntil) {
		return nil, ErrAccountLocked
	}

	// Pastikan role berhak mengakses panel admin
	role := strings.ToLower(strings.TrimSpace(cred.User.Role))
	if role != "admin_dispar" && role != "admin_utama" && role != "pokdarwis" {
		return nil, ErrAdminRoleRequired
	}

	if !VerifyPassword(cred.PasswordHash, password) {
		_, lockedUntil, _ := s.repo.RecordFailedLogin(cred.User.ID, maxAdminFailedAttempts, adminLockoutDuration)
		if lockedUntil != nil && time.Now().Before(*lockedUntil) {
			return nil, ErrAccountLocked
		}
		return nil, ErrInvalidCredentials
	}

	_ = s.repo.ResetFailedLogins(cred.User.ID)

	accessToken, refreshToken, expiresIn, err := s.IssueSessionTokens(&cred.User, userAgent, ipAddr)
	if err != nil {
		return nil, err
	}

	return &AuthResponse{
		Token:             accessToken,
		RefreshToken:      refreshToken,
		ExpiresIn:         expiresIn,
		User:              cred.User,
		IsNewUser:         false,
		IsProfileComplete: true,
	}, nil
}

func (s *authService) RefreshSession(refreshToken, userAgent, ipAddr string) (*AuthResponse, error) {
	raw := strings.TrimSpace(refreshToken)
	if raw == "" {
		return nil, ErrRefreshTokenInvalid
	}

	refHash := HashTokenSHA256(raw)
	sess, found := s.repo.FindSessionByRefreshHash(refHash)
	if !found || sess == nil {
		return nil, ErrRefreshTokenInvalid
	}

	// Reuse detection: jika refresh token yang sudah dicabut dipakai lagi, cabut SEMUA sesi user!
	if sess.RevokedAt != nil {
		_ = s.LogoutAll(sess.UserID)
		return nil, ErrRefreshTokenInvalid
	}

	if time.Now().After(sess.ExpiresAt) {
		_ = s.repo.RevokeSessionByRefreshHash(refHash)
		middleware.RevokeTokenJTI(sess.TokenJTI, sess.ExpiresAt.Unix())
		return nil, ErrRefreshTokenInvalid
	}

	// Rotasi: cabut sesi lama sebelum menerbitkan pasangan token baru
	_ = s.repo.RevokeSessionByRefreshHash(refHash)
	middleware.RevokeTokenJTI(sess.TokenJTI, sess.ExpiresAt.Unix())

	user, ok := s.repo.FindUserByID(sess.UserID)
	if !ok || user == nil {
		return nil, ErrUserNotFound
	}

	newAccess, newRefresh, expiresIn, err := s.IssueSessionTokens(user, userAgent, ipAddr)
	if err != nil {
		return nil, err
	}

	return &AuthResponse{
		Token:             newAccess,
		RefreshToken:      newRefresh,
		ExpiresIn:         expiresIn,
		User:              *user,
		IsNewUser:         false,
		IsProfileComplete: user.IsProfileComplete,
	}, nil
}

func (s *authService) Logout(jti string, expUnix int64, refreshToken string) error {
	if trimmedJTI := strings.TrimSpace(jti); trimmedJTI != "" {
		middleware.RevokeTokenJTI(trimmedJTI, expUnix)
		_ = s.repo.RevokeSessionByJTI(trimmedJTI)
	}
	if trimmedRefresh := strings.TrimSpace(refreshToken); trimmedRefresh != "" {
		_ = s.repo.RevokeSessionByRefreshHash(HashTokenSHA256(trimmedRefresh))
	}
	return nil
}

func (s *authService) LogoutAll(userID string) error {
	id := strings.TrimSpace(userID)
	if id == "" {
		return ErrProfileUserIDMissing
	}
	revokedJTIs, err := s.repo.RevokeAllUserSessions(id)
	if err != nil {
		return err
	}
	expFallback := time.Now().Add(s.refreshTokenTTL).Unix()
	for _, jti := range revokedJTIs {
		middleware.RevokeTokenJTI(jti, expFallback)
	}
	return nil
}

func (s *authService) RequestPasswordReset(email, ipAddr string) (string, error) {
	trimmedEmail := strings.ToLower(strings.TrimSpace(email))
	if trimmedEmail == "" {
		return "", ErrProfileInvalidEmail
	}
	if parsed, err := mail.ParseAddress(trimmedEmail); err != nil || !strings.EqualFold(parsed.Address, trimmedEmail) {
		return "", ErrProfileInvalidEmail
	}

	// Anti-enumeration: jika email tidak terdaftar, tetap kembalikan sukses kosong tanpa bocoran
	cred, found := s.repo.FindUserCredentialsByEmail(trimmedEmail)
	if !found || cred == nil {
		return "", nil
	}

	rawToken, err := GenerateOpaqueToken(32)
	if err != nil {
		return "", err
	}
	recID, _ := GenerateOpaqueToken(12)
	now := time.Now()
	rec := PasswordResetTokenRecord{
		ID:          "prt-" + recID,
		UserID:      cred.User.ID,
		TokenHash:   HashTokenSHA256(rawToken),
		ExpiresAt:   now.Add(passwordResetTokenTTL),
		RequestedIP: strings.TrimSpace(ipAddr),
		CreatedAt:   now,
	}
	if err := s.repo.CreatePasswordResetToken(rec); err != nil {
		return "", err
	}

	if s.allowDevBypass {
		return rawToken, nil
	}
	return "", nil
}

func (s *authService) ResetPassword(rawToken, newPassword string) error {
	trimmed := strings.TrimSpace(rawToken)
	if trimmed == "" {
		return ErrResetTokenInvalid
	}
	if err := ValidatePasswordStrength(newPassword); err != nil {
		return err
	}

	rec, err := s.repo.ConsumePasswordResetToken(HashTokenSHA256(trimmed))
	if err != nil || rec == nil {
		return ErrResetTokenInvalid
	}

	hashed, err := HashPassword(newPassword)
	if err != nil {
		return err
	}
	if err := s.repo.SetUserPasswordHash(rec.UserID, hashed); err != nil {
		return err
	}

	// Cabut seluruh sesi lama pengguna segera setelah password diubah
	_ = s.LogoutAll(rec.UserID)
	return nil
}

func (s *authService) EnsureBootstrapAdmin(email, password string) error {
	trimmedEmail := strings.ToLower(strings.TrimSpace(email))
	if trimmedEmail == "" || strings.TrimSpace(password) == "" {
		return nil
	}
	hashed, err := HashPassword(password)
	if err != nil {
		return err
	}
	if existing, found := s.repo.FindUserCredentialsByEmail(trimmedEmail); found && existing != nil {
		if existing.PasswordHash == "" {
			return s.repo.SetUserPasswordHash(existing.User.ID, hashed)
		}
		return nil
	}
	adminUser := models.User{
		ID:                "user-admin-dispar-01",
		PhoneNumber:       "628110000001",
		FullName:          "Admin Dispar Sumbar (Komando)",
		Role:              "admin_dispar",
		Email:             trimmedEmail,
		IsProfileComplete: true,
		CreatedAt:         time.Now(),
	}
	if err := s.repo.CreateUser(adminUser); err != nil {
		return err
	}
	return s.repo.SetUserPasswordHash(adminUser.ID, hashed)
}

func (s *authService) IsTokenJTIRevoked(jti string) bool {
	return s.repo.IsSessionJTIRevoked(jti)
}

func (s *authService) finalizeAndRevokeUser(userID string) error {
	if err := s.repo.FinalizeAccountDeletion(userID); err != nil {
		return err
	}
	_ = s.LogoutAll(userID)
	return nil
}

func isProtectedAdminRole(role string) bool {
	switch strings.ToLower(strings.TrimSpace(role)) {
	case "admin_dispar", "pokdarwis", "admin_utama", "super_admin", "satgas_pungli":
		return true
	default:
		return false
	}
}

func (s *authService) GetCurrentUser(userID string) (*models.User, error) {
	id := strings.TrimSpace(userID)
	if id == "" {
		return nil, ErrProfileUserIDMissing
	}
	user, ok := s.repo.FindUserByID(id)
	if !ok || user == nil {
		return nil, ErrUserNotFound
	}
	if user.DeletedAt != nil {
		return nil, ErrAccountDeleted
	}
	if user.DeletionScheduledAt != nil && !time.Now().UTC().Before(*user.DeletionScheduledAt) {
		_ = s.finalizeAndRevokeUser(user.ID)
		return nil, ErrAccountDeleted
	}
	return user, nil
}

func (s *authService) RequestAccountDeletion(userID string) (*models.User, error) {
	id := strings.TrimSpace(userID)
	if id == "" {
		return nil, ErrProfileUserIDMissing
	}
	user, ok := s.repo.FindUserByID(id)
	if !ok || user == nil {
		return nil, ErrUserNotFound
	}
	if user.DeletedAt != nil {
		return nil, ErrAccountDeleted
	}
	if isProtectedAdminRole(user.Role) {
		return nil, ErrAdminDeletionForbidden
	}
	hasEscrow, err := s.repo.HasActiveEscrowObligations(id)
	if err != nil {
		return nil, err
	}
	if hasEscrow {
		return nil, ErrAccountDeletionBlocked
	}
	// Idempotent jika pengajuan sudah aktif dan belum jatuh tempo
	if user.DeletionScheduledAt != nil && time.Now().UTC().Before(*user.DeletionScheduledAt) {
		return user, nil
	}
	scheduledAt := time.Now().UTC().Add(accountDeletionGracePeriod)
	return s.repo.ScheduleAccountDeletion(id, scheduledAt)
}

func (s *authService) CancelAccountDeletion(userID string) (*models.User, error) {
	id := strings.TrimSpace(userID)
	if id == "" {
		return nil, ErrProfileUserIDMissing
	}
	user, ok := s.repo.FindUserByID(id)
	if !ok || user == nil {
		return nil, ErrUserNotFound
	}
	if user.DeletedAt != nil {
		return nil, ErrAccountDeleted
	}
	if user.DeletionScheduledAt == nil {
		return nil, ErrDeletionNotScheduled
	}
	if !time.Now().UTC().Before(*user.DeletionScheduledAt) {
		_ = s.finalizeAndRevokeUser(user.ID)
		return nil, ErrAccountDeleted
	}
	return s.repo.CancelAccountDeletion(id)
}

func (s *authService) UpdateProfile(userID string, req UpdateProfileRequest) (*models.User, error) {
	id := strings.TrimSpace(userID)
	if id == "" {
		return nil, ErrProfileUserIDMissing
	}

	existing, ok := s.repo.FindUserByID(id)
	if !ok || existing == nil {
		return nil, ErrUserNotFound
	}

	trimmedName := strings.TrimSpace(req.FullName)
	wantComplete := req.IsProfileComplete == nil || *req.IsProfileComplete
	if wantComplete && trimmedName == "" && isPlaceholderName(existing.FullName) {
		return nil, ErrProfileNameRequired
	}
	if req.Email != nil {
		trimmedEmail := strings.TrimSpace(*req.Email)
		if trimmedEmail != "" {
			if parsed, err := mail.ParseAddress(trimmedEmail); err != nil || parsed.Address != trimmedEmail {
				return nil, ErrProfileInvalidEmail
			}
			lowerEmail := strings.ToLower(trimmedEmail)
			if cred, exists := s.repo.FindUserCredentialsByEmail(lowerEmail); exists && cred != nil && cred.User.ID != id {
				return nil, ErrProfileEmailTaken
			}
			req.Email = &lowerEmail
		}
	}
	if req.PhoneNumber != nil {
		trimmedPhone := strings.TrimSpace(*req.PhoneNumber)
		if trimmedPhone == "" {
			req.PhoneNumber = nil
		} else {
			normPhone, err := NormalizePhoneNumber(trimmedPhone)
			if err != nil {
				return nil, ErrProfileInvalidPhone
			}
			if other, exists := s.repo.FindUserByPhone(normPhone); exists && other != nil && other.ID != id {
				return nil, ErrProfilePhoneTaken
			}
			req.PhoneNumber = &normPhone
		}
	}

	normalizeOriginFields(&req)
	return s.repo.UpdateUserProfile(id, req)
}

func (s *authService) GetSavedPlaces(userID string) ([]models.SavedPlace, error) {
	if userID == "" {
		return nil, ErrProfileUserIDMissing
	}
	return s.repo.GetSavedPlaces(userID)
}

func (s *authService) ToggleSavedPlace(userID, destinationID string) (*ToggleSavedResponse, error) {
	if userID == "" || destinationID == "" {
		return nil, errors.New("user_id dan destination_id wajib diisi")
	}

	isSaved, total, err := s.repo.ToggleSavedPlace(userID, destinationID)
	if err != nil {
		return nil, err
	}

	return &ToggleSavedResponse{
		DestinationID: destinationID,
		IsSaved:       isSaved,
		TotalSaved:    total,
	}, nil
}
