package auth

import (
	"crypto/rand"
	"crypto/sha256"
	"encoding/hex"
	"errors"
	"unicode"

	"golang.org/x/crypto/bcrypt"
)

const bcryptCost = 12

var (
	ErrWeakPassword = errors.New("kata sandi minimal 10 karakter dan wajib mengandung huruf besar, huruf kecil, serta angka")
)

// ValidatePasswordStrength memastikan kata sandi memenuhi kebijakan kekuatan minimum.
func ValidatePasswordStrength(password string) error {
	if len(password) < 10 || len(password) > 128 {
		return ErrWeakPassword
	}
	var hasUpper, hasLower, hasDigit bool
	for _, r := range password {
		switch {
		case unicode.IsUpper(r):
			hasUpper = true
		case unicode.IsLower(r):
			hasLower = true
		case unicode.IsDigit(r):
			hasDigit = true
		}
	}
	if !hasUpper || !hasLower || !hasDigit {
		return ErrWeakPassword
	}
	return nil
}

// HashPassword mengenkripsi kata sandi menggunakan bcrypt (cost 12) dengan salt acak unik per pengguna.
func HashPassword(plain string) (string, error) {
	if plain == "" {
		return "", errors.New("kata sandi tidak boleh kosong")
	}
	hashed, err := bcrypt.GenerateFromPassword([]byte(plain), bcryptCost)
	if err != nil {
		return "", err
	}
	return string(hashed), nil
}

// VerifyPassword membandingkan plain password terhadap bcrypt hash secara constant-time.
func VerifyPassword(hashed, plain string) bool {
	if hashed == "" || plain == "" {
		return false
	}
	return bcrypt.CompareHashAndPassword([]byte(hashed), []byte(plain)) == nil
}

// GenerateOpaqueToken membuat token kriptografi acak (hex) sepanjang numBytes byte.
func GenerateOpaqueToken(numBytes int) (string, error) {
	if numBytes < 16 {
		numBytes = 32
	}
	buf := make([]byte, numBytes)
	if _, err := rand.Read(buf); err != nil {
		return "", err
	}
	return hex.EncodeToString(buf), nil
}

// HashTokenSHA256 menghitung hash SHA-256 (hex 64 char) untuk disimpan di DB (refresh token / reset token).
func HashTokenSHA256(token string) string {
	sum := sha256.Sum256([]byte(token))
	return hex.EncodeToString(sum[:])
}
