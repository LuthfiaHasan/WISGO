package auth

import (
	"crypto/rand"
	"errors"
	"fmt"
	"log"
	"math/big"
	"net/mail"
	"strings"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

var (
	ErrProfileNameRequired  = errors.New("nama lengkap wajib diisi")
	ErrProfileInvalidEmail  = errors.New("format email tidak valid")
	ErrProfileUserIDMissing = errors.New("user_id wajib diisi")
)

// Service antarmuka logika bisnis murni untuk Autentikasi & Profil (tanpa Gin Context)
type Service interface {
	RequestOTP(phone string) (string, error)
	VerifyOTP(phone, code string, options ...string) (*models.User, string, error)
	VerifyOTPSession(phone, code string, options ...string) (*models.User, string, bool, error)
	GetCurrentUser(userID string) (*models.User, error)
	UpdateProfile(userID string, req UpdateProfileRequest) (*models.User, error)
	GetSavedPlaces(userID string) ([]models.SavedPlace, error)
	ToggleSavedPlace(userID, destinationID string) (*ToggleSavedResponse, error)
}

type authService struct {
	repo           Repository
	allowDevBypass bool
	whitelistedDev map[string]struct{}
}

// NewService membuat instance baru dari AuthService dengan opsi pembatasan bypass dev
func NewService(repo Repository, allowDevBypass ...bool) Service {
	bypass := true
	if len(allowDevBypass) > 0 {
		bypass = allowDevBypass[0]
	}

	whitelist := map[string]struct{}{
		"628127578953":    {}, // Nomor demo resmi rancak.in
		"6281211112222":   {}, // Nomor demo pengujian otomatis
		"628123456789":    {}, // Nomor demo tambahan
		"6281275789530":   {},
	}

	return &authService{
		repo:           repo,
		allowDevBypass: bypass,
		whitelistedDev: whitelist,
	}
}

func generateSecureOTP() string {
	n, err := rand.Int(rand.Reader, big.NewInt(9000))
	if err != nil {
		return "1234" // Fallback aman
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

	// Buat kode OTP 4 digit aman
	otpCode := generateSecureOTP()

	// Cetak banner visual ke konsol terminal backend
	log.Printf("\n" +
		"======================================================================\n" +
		"[AUTH OTP] KODE VERIFIKASI WHATSAPP RESMI RANCAK.IN\n" +
		"  Target Nomor : %s\n" +
		"  KODE OTP     : >>> %s <<<\n" +
		"  Masa Berlaku : 300 Detik (5 Menit)\n" +
		"  Bypass QA    : 1234 / 2486 (Toleransi Khusus Whitelist Development)\n" +
		"======================================================================\n",
		normalizedPhone, otpCode,
	)

	// Simpan OTP dengan batas kedaluwarsa 300 detik (5 menit)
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
		// Bypass QA development hanya berlaku untuk nomor whitelist resmi
	} else {
		storedCode, exists := s.repo.GetOTP(normalizedPhone)
		if !exists || storedCode != code {
			if isBypassCode && !s.allowDevBypass {
				return nil, "", false, errors.New("kode bypass pengujian dinonaktifkan di lingkungan produksi")
			}
			return nil, "", false, errors.New("Kode OTP salah atau telah kadaluarsa")
		}
		// Invalidate OTP seketika setelah verifikasi berhasil untuk mencegah Replay Attack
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

	// Cari atau buat pengguna baru otomatis jika belum terdaftar
	user, userExists := s.repo.FindUserByPhone(normalizedPhone)
	isNewUser := !userExists
	if !userExists {
		newUser := models.User{
			ID:                fmt.Sprintf("usr-%d", time.Now().UnixNano()%100000),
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
		if (choice == "event" || choice == "vendor") && user.Role != "vendor" {
			user.Role = "vendor"
			updated = true
		}
		if updated {
			_ = s.repo.CreateUser(*user)
		}
	}

	// Generate fallback token internal (lapisan HTTP handler akan menandatangani HS256 JWT penuh)
	var token string
	if user.Role == "vendor" {
		token = fmt.Sprintf("jwt-wisgo-vendor-%s-%d", user.ID, time.Now().Unix())
	} else {
		token = fmt.Sprintf("jwt-wisgo-%s-%d", user.ID, time.Now().Unix())
	}

	return user, token, isNewUser, nil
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
	return user, nil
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
		}
	}

	normalizeOriginFields(&req)
	return s.repo.UpdateUserProfile(id, req)
}

func (s *authService) GetSavedPlaces(userID string) ([]models.SavedPlace, error) {
	if userID == "" {
		userID = "usr-001" // fallback default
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
