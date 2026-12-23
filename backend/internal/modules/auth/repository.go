package auth

import (
	"errors"
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

var (
	ErrUserNotFound       = errors.New("pengguna tidak ditemukan")
	ErrResetTokenInvalid  = errors.New("token reset kata sandi tidak valid atau telah kedaluwarsa")
	ErrSessionNotFound    = errors.New("sesi tidak ditemukan atau telah dicabut")
)

// OTPEntry menyimpan kode OTP beserta batas waktu kedaluwarsa (TTL)
type OTPEntry struct {
	Code      string
	ExpiresAt time.Time
}

// Repository antarmuka data access layer untuk modul Auth & Profil
type Repository interface {
	SaveOTP(phone string, code string, ttl time.Duration) error
	GetOTP(phone string) (string, bool)
	DeleteOTP(phone string) error
	FindUserByPhone(phone string) (*models.User, bool)
	FindUserByID(id string) (*models.User, bool)
	FindUserByGoogleSub(sub string) (*models.User, bool)
	FindUserCredentialsByEmail(email string) (*UserAuthCredentials, bool)
	CreateUser(user models.User) error
	UpdateUserProfile(userID string, req UpdateProfileRequest) (*models.User, error)
	SetUserPasswordHash(userID, passwordHash string) error
	RecordFailedLogin(userID string, maxAttempts int, lockDuration time.Duration) (int, *time.Time, error)
	ResetFailedLogins(userID string) error

	// Sesi & Revokasi Server-Side
	CreateSession(sess UserSessionRecord) error
	FindSessionByRefreshHash(refreshHash string) (*UserSessionRecord, bool)
	RevokeSessionByJTI(jti string) error
	RevokeSessionByRefreshHash(refreshHash string) error
	RevokeAllUserSessions(userID string) ([]string, error)
	IsSessionJTIRevoked(jti string) bool

	// Reset Password Satu Kali Pakai
	CreatePasswordResetToken(rec PasswordResetTokenRecord) error
	ConsumePasswordResetToken(tokenHash string) (*PasswordResetTokenRecord, error)

	GetSavedPlaces(userID string) ([]models.SavedPlace, error)
	ToggleSavedPlace(userID, destinationID string) (bool, int, error)

	// Penghapusan Akun (Grace Period 7 Hari + Soft-Delete & Anonimisasi PII)
	ScheduleAccountDeletion(userID string, scheduledAt time.Time) (*models.User, error)
	CancelAccountDeletion(userID string) (*models.User, error)
	HasActiveEscrowObligations(userID string) (bool, error)
	FinalizeAccountDeletion(userID string) error
	FinalizeExpiredAccountDeletions() int
}

type inMemoryRepository struct {
	mu                sync.RWMutex
	otpStore          map[string]OTPEntry                    // key: phone -> OTPEntry
	users             map[string]models.User                 // key: id -> User
	phoneToID         map[string]string                      // key: phone -> id
	emailToID         map[string]string                      // key: lower(email) -> id
	googleSubToID     map[string]string                      // key: google_sub -> id
	passwords         map[string]string                      // key: user_id -> bcrypt hash
	failedLogins      map[string]int                         // key: user_id -> count
	lockedUntil       map[string]time.Time                   // key: user_id -> time
	sessionsByID      map[string]*UserSessionRecord          // key: id -> session
	sessionsJTI       map[string]*UserSessionRecord          // key: jti -> session
	sessionsRef       map[string]*UserSessionRecord          // key: refresh_hash -> session
	resetTokens       map[string]*PasswordResetTokenRecord   // key: token_hash -> record
	savedPlaces       map[string][]models.SavedPlace         // key: user_id -> slice
	activeEscrowUsers map[string]bool                        // helper testing guard Escrow aktif
}

// NewRepository menginisialisasi repository baru dengan user seeder awal
func NewRepository() Repository {
	repo := &inMemoryRepository{
		otpStore:          make(map[string]OTPEntry),
		users:             make(map[string]models.User),
		phoneToID:         make(map[string]string),
		emailToID:         make(map[string]string),
		googleSubToID:     make(map[string]string),
		passwords:         make(map[string]string),
		failedLogins:      make(map[string]int),
		lockedUntil:       make(map[string]time.Time),
		sessionsByID:      make(map[string]*UserSessionRecord),
		sessionsJTI:       make(map[string]*UserSessionRecord),
		sessionsRef:       make(map[string]*UserSessionRecord),
		resetTokens:       make(map[string]*PasswordResetTokenRecord),
		savedPlaces:       make(map[string][]models.SavedPlace),
		activeEscrowUsers: make(map[string]bool),
	}

	// Rutinitas pembersihan otomatis setiap 5 menit untuk mencegah kebocoran memori
	go repo.startCleanupTicker(5 * time.Minute)

	// Seeder User Awal
	initialUser := models.User{
		ID:                "usr-001",
		PhoneNumber:       "6281211112222",
		FullName:          "Rahmat Hidayat (Wisatawan Mandiri)",
		Role:              "tourist",
		IsProfileComplete: true,
		CreatedAt:         time.Now(),
	}
	repo.users[initialUser.ID] = initialUser
	repo.phoneToID[initialUser.PhoneNumber] = initialUser.ID

	// Seeder Tempat Tersimpan Awal
	repo.savedPlaces[initialUser.ID] = []models.SavedPlace{
		{
			ID:            "sp-001",
			UserID:        initialUser.ID,
			DestinationID: "dest-01",
			CreatedAt:     time.Now().Add(-2 * time.Hour),
		},
	}

	return repo
}

func (r *inMemoryRepository) SaveOTP(phone string, code string, ttl time.Duration) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.otpStore[phone] = OTPEntry{
		Code:      code,
		ExpiresAt: time.Now().Add(ttl),
	}
	return nil
}

func (r *inMemoryRepository) GetOTP(phone string) (string, bool) {
	r.mu.Lock()
	defer r.mu.Unlock()
	entry, exists := r.otpStore[phone]
	if !exists {
		return "", false
	}
	if time.Now().After(entry.ExpiresAt) {
		delete(r.otpStore, phone)
		return "", false
	}
	return entry.Code, true
}

func (r *inMemoryRepository) DeleteOTP(phone string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	delete(r.otpStore, phone)
	return nil
}

func (r *inMemoryRepository) startCleanupTicker(interval time.Duration) {
	ticker := time.NewTicker(interval)
	defer ticker.Stop()
	for range ticker.C {
		r.mu.Lock()
		now := time.Now()
		for phone, entry := range r.otpStore {
			if now.After(entry.ExpiresAt) {
				delete(r.otpStore, phone)
			}
		}
		for hash, rec := range r.resetTokens {
			if now.After(rec.ExpiresAt) {
				delete(r.resetTokens, hash)
			}
		}
		r.mu.Unlock()
	}
}

func (r *inMemoryRepository) FindUserByPhone(phone string) (*models.User, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	id, ok := r.phoneToID[phone]
	if !ok {
		return nil, false
	}
	user, exists := r.users[id]
	if !exists {
		return nil, false
	}
	cp := user
	return &cp, true
}

func (r *inMemoryRepository) FindUserByID(id string) (*models.User, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	user, exists := r.users[id]
	if !exists {
		return nil, false
	}
	cp := user
	return &cp, true
}

func (r *inMemoryRepository) FindUserByGoogleSub(sub string) (*models.User, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	trimmed := strings.TrimSpace(sub)
	if trimmed == "" {
		return nil, false
	}
	id, ok := r.googleSubToID[trimmed]
	if !ok {
		return nil, false
	}
	user, exists := r.users[id]
	if !exists || user.DeletedAt != nil {
		return nil, false
	}
	cp := user
	return &cp, true
}

func (r *inMemoryRepository) FindUserCredentialsByEmail(email string) (*UserAuthCredentials, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	key := strings.ToLower(strings.TrimSpace(email))
	if key == "" {
		return nil, false
	}
	id, ok := r.emailToID[key]
	if !ok {
		return nil, false
	}
	user, exists := r.users[id]
	if !exists {
		return nil, false
	}
	var locked *time.Time
	if t, ok := r.lockedUntil[id]; ok && !t.IsZero() {
		cp := t
		locked = &cp
	}
	return &UserAuthCredentials{
		User:                user,
		PasswordHash:        r.passwords[id],
		FailedLoginAttempts: r.failedLogins[id],
		LockedUntil:         locked,
	}, true
}

func (r *inMemoryRepository) CreateUser(user models.User) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.users[user.ID] = user
	if user.PhoneNumber != "" {
		r.phoneToID[user.PhoneNumber] = user.ID
	}
	if email := strings.ToLower(strings.TrimSpace(user.Email)); email != "" {
		r.emailToID[email] = user.ID
	}
	if sub := strings.TrimSpace(user.GoogleSub); sub != "" {
		r.googleSubToID[sub] = user.ID
	}
	return nil
}

func (r *inMemoryRepository) UpdateUserProfile(userID string, req UpdateProfileRequest) (*models.User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	user, exists := r.users[userID]
	if !exists {
		return nil, ErrUserNotFound
	}
	if name := strings.TrimSpace(req.FullName); name != "" {
		user.FullName = name
	}
	if req.Origin != nil {
		user.Origin = strings.TrimSpace(*req.Origin)
	}
	if req.OriginProvinceID != nil {
		user.OriginProvinceID = strings.TrimSpace(*req.OriginProvinceID)
	}
	if req.OriginProvinceName != nil {
		user.OriginProvinceName = strings.TrimSpace(*req.OriginProvinceName)
	}
	if req.OriginCityID != nil {
		user.OriginCityID = strings.TrimSpace(*req.OriginCityID)
	}
	if req.OriginCityName != nil {
		user.OriginCityName = strings.TrimSpace(*req.OriginCityName)
	}
	if req.Email != nil {
		oldEmail := strings.ToLower(strings.TrimSpace(user.Email))
		newEmail := strings.TrimSpace(*req.Email)
		if oldEmail != "" {
			delete(r.emailToID, oldEmail)
		}
		user.Email = newEmail
		if newEmail != "" {
			r.emailToID[strings.ToLower(newEmail)] = userID
		}
	}
	if req.PhoneNumber != nil {
		oldPhone := strings.TrimSpace(user.PhoneNumber)
		newPhone := strings.TrimSpace(*req.PhoneNumber)
		if oldPhone != "" && oldPhone != newPhone {
			delete(r.phoneToID, oldPhone)
		}
		user.PhoneNumber = newPhone
		if newPhone != "" {
			r.phoneToID[newPhone] = userID
		}
	}
	if req.EmergencyContactName != nil {
		user.EmergencyContactName = strings.TrimSpace(*req.EmergencyContactName)
	}
	if req.EmergencyContactPhone != nil {
		user.EmergencyContactPhone = strings.TrimSpace(*req.EmergencyContactPhone)
	}
	if req.AvatarURL != nil {
		user.AvatarURL = strings.TrimSpace(*req.AvatarURL)
	}
	if req.IsProfileComplete != nil {
		user.IsProfileComplete = *req.IsProfileComplete
	} else if strings.TrimSpace(req.FullName) != "" {
		user.IsProfileComplete = true
	}

	r.users[userID] = user
	cp := user
	return &cp, nil
}

func (r *inMemoryRepository) SetUserPasswordHash(userID, passwordHash string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, exists := r.users[userID]; !exists {
		return ErrUserNotFound
	}
	r.passwords[userID] = passwordHash
	r.failedLogins[userID] = 0
	delete(r.lockedUntil, userID)
	return nil
}

func (r *inMemoryRepository) RecordFailedLogin(userID string, maxAttempts int, lockDuration time.Duration) (int, *time.Time, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, exists := r.users[userID]; !exists {
		return 0, nil, ErrUserNotFound
	}
	attempts := r.failedLogins[userID] + 1
	r.failedLogins[userID] = attempts
	var locked *time.Time
	if attempts >= maxAttempts {
		t := time.Now().Add(lockDuration)
		r.lockedUntil[userID] = t
		locked = &t
	}
	return attempts, locked, nil
}

func (r *inMemoryRepository) ResetFailedLogins(userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.failedLogins[userID] = 0
	delete(r.lockedUntil, userID)
	return nil
}

func (r *inMemoryRepository) CreateSession(sess UserSessionRecord) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if sess.CreatedAt.IsZero() {
		sess.CreatedAt = time.Now()
	}
	cp := sess
	r.sessionsByID[cp.ID] = &cp
	if cp.TokenJTI != "" {
		r.sessionsJTI[cp.TokenJTI] = &cp
	}
	if cp.RefreshTokenHash != "" {
		r.sessionsRef[cp.RefreshTokenHash] = &cp
	}
	return nil
}

func (r *inMemoryRepository) FindSessionByRefreshHash(refreshHash string) (*UserSessionRecord, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	s, ok := r.sessionsRef[refreshHash]
	if !ok || s == nil {
		return nil, false
	}
	cp := *s
	return &cp, true
}

func (r *inMemoryRepository) RevokeSessionByJTI(jti string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if s, ok := r.sessionsJTI[jti]; ok && s != nil && s.RevokedAt == nil {
		now := time.Now()
		s.RevokedAt = &now
	}
	return nil
}

func (r *inMemoryRepository) RevokeSessionByRefreshHash(refreshHash string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if s, ok := r.sessionsRef[refreshHash]; ok && s != nil && s.RevokedAt == nil {
		now := time.Now()
		s.RevokedAt = &now
	}
	return nil
}

func (r *inMemoryRepository) RevokeAllUserSessions(userID string) ([]string, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	now := time.Now()
	revokedJTIs := make([]string, 0)
	for _, s := range r.sessionsByID {
		if s.UserID == userID && s.RevokedAt == nil {
			s.RevokedAt = &now
			if s.TokenJTI != "" {
				revokedJTIs = append(revokedJTIs, s.TokenJTI)
			}
		}
	}
	return revokedJTIs, nil
}

func (r *inMemoryRepository) IsSessionJTIRevoked(jti string) bool {
	r.mu.RLock()
	defer r.mu.RUnlock()
	s, ok := r.sessionsJTI[jti]
	if !ok || s == nil {
		return false
	}
	return s.RevokedAt != nil
}

func (r *inMemoryRepository) CreatePasswordResetToken(rec PasswordResetTokenRecord) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	if rec.CreatedAt.IsZero() {
		rec.CreatedAt = time.Now()
	}
	cp := rec
	r.resetTokens[cp.TokenHash] = &cp
	return nil
}

func (r *inMemoryRepository) ConsumePasswordResetToken(tokenHash string) (*PasswordResetTokenRecord, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	rec, ok := r.resetTokens[tokenHash]
	if !ok || rec == nil {
		return nil, ErrResetTokenInvalid
	}
	if rec.UsedAt != nil || time.Now().After(rec.ExpiresAt) {
		return nil, ErrResetTokenInvalid
	}
	now := time.Now()
	rec.UsedAt = &now
	cp := *rec
	return &cp, nil
}

func (r *inMemoryRepository) GetSavedPlaces(userID string) ([]models.SavedPlace, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	list, exists := r.savedPlaces[userID]
	if !exists {
		return []models.SavedPlace{}, nil
	}
	return list, nil
}

func (r *inMemoryRepository) ToggleSavedPlace(userID, destinationID string) (bool, int, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	current := r.savedPlaces[userID]
	idx := -1
	for i, sp := range current {
		if sp.DestinationID == destinationID {
			idx = i
			break
		}
	}

	if idx >= 0 {
		r.savedPlaces[userID] = append(current[:idx], current[idx+1:]...)
		return false, len(r.savedPlaces[userID]), nil
	}

	newSaved := models.SavedPlace{
		ID:            fmt.Sprintf("sp-%d", time.Now().UnixNano()%1000000),
		UserID:        userID,
		DestinationID: destinationID,
		CreatedAt:     time.Now(),
	}
	r.savedPlaces[userID] = append(r.savedPlaces[userID], newSaved)
	return true, len(r.savedPlaces[userID]), nil
}

func (r *inMemoryRepository) ScheduleAccountDeletion(userID string, scheduledAt time.Time) (*models.User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	u, exists := r.users[userID]
	if !exists {
		return nil, ErrUserNotFound
	}
	ts := scheduledAt.UTC()
	u.DeletionScheduledAt = &ts
	r.users[userID] = u
	cp := u
	return &cp, nil
}

func (r *inMemoryRepository) CancelAccountDeletion(userID string) (*models.User, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	u, exists := r.users[userID]
	if !exists {
		return nil, ErrUserNotFound
	}
	u.DeletionScheduledAt = nil
	r.users[userID] = u
	cp := u
	return &cp, nil
}

func (r *inMemoryRepository) HasActiveEscrowObligations(userID string) (bool, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()
	return r.activeEscrowUsers[userID], nil
}

func (r *inMemoryRepository) FinalizeAccountDeletion(userID string) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	u, exists := r.users[userID]
	if !exists {
		return ErrUserNotFound
	}
	if u.DeletedAt != nil {
		return nil
	}
	if u.PhoneNumber != "" {
		delete(r.phoneToID, u.PhoneNumber)
	}
	if oldEmail := strings.ToLower(strings.TrimSpace(u.Email)); oldEmail != "" {
		delete(r.emailToID, oldEmail)
	}
	if oldSub := strings.TrimSpace(u.GoogleSub); oldSub != "" {
		delete(r.googleSubToID, oldSub)
	}
	now := time.Now().UTC()
	u.PhoneNumber = "deleted_" + u.ID
	u.FullName = "Pengguna Dihapus"
	u.Email = ""
	u.GoogleSub = ""
	u.Origin = ""
	u.OriginProvinceID = ""
	u.OriginProvinceName = ""
	u.OriginCityID = ""
	u.OriginCityName = ""
	u.EmergencyContactName = ""
	u.EmergencyContactPhone = ""
	u.AvatarURL = ""
	u.IsProfileComplete = false
	u.DeletionScheduledAt = nil
	u.DeletedAt = &now
	r.users[userID] = u
	delete(r.savedPlaces, userID)
	delete(r.passwords, userID)
	return nil
}

func (r *inMemoryRepository) FinalizeExpiredAccountDeletions() int {
	r.mu.RLock()
	now := time.Now().UTC()
	var expired []string
	for id, u := range r.users {
		if u.DeletedAt == nil && u.DeletionScheduledAt != nil && !now.Before(*u.DeletionScheduledAt) {
			expired = append(expired, id)
		}
	}
	r.mu.RUnlock()

	count := 0
	for _, id := range expired {
		if err := r.FinalizeAccountDeletion(id); err == nil {
			count++
		}
	}
	return count
}
