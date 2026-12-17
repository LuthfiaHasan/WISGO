package auth

import (
	"context"
	"crypto"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"io"
	"math/big"
	"net/http"
	"net/url"
	"strconv"
	"strings"
	"sync"
	"time"
)

const (
	defaultGoogleJWKSURL      = "https://www.googleapis.com/oauth2/v3/certs"
	defaultGoogleTokenInfoURL = "https://oauth2.googleapis.com/tokeninfo"
	defaultGoogleUserInfoURL  = "https://www.googleapis.com/oauth2/v3/userinfo"
	googleTokenClockSkewSec   = 30
	googleJWKSMinTTL        = 60 * time.Second
	googleJWKSMaxTTL        = 24 * time.Hour
	googleJWKSDefaultTTL    = 1 * time.Hour
	googleJWKSForceCooldown = 60 * time.Second
)

// GoogleIdentity hasil verifikasi kriptografis Google OIDC ID Token.
type GoogleIdentity struct {
	Sub           string
	Email         string
	EmailVerified bool
	Name          string
	Picture       string
}

// GoogleTokenVerifier antarmuka verifikasi token Google (ID Token RS256 & Access Token Web).
type GoogleTokenVerifier interface {
	Verify(ctx context.Context, idToken string) (*GoogleIdentity, error)
	VerifyAccessToken(ctx context.Context, accessToken string) (*GoogleIdentity, error)
}

type googleJWKSVerifier struct {
	allowedClientIDs map[string]struct{}
	jwksURL          string
	tokenInfoURL     string
	userInfoURL      string
	httpClient       *http.Client

	mu          sync.RWMutex
	keys        map[string]*rsa.PublicKey
	expiresAt   time.Time
	lastRefresh time.Time
}

// NewGoogleTokenVerifier membuat verifier RS256 berbasis JWKS resmi Google menggunakan stdlib Go.
// Mengembalikan nil jika daftar allowedClientIDs kosong (fitur Google Sign-In belum dikonfigurasi).
func NewGoogleTokenVerifier(allowedClientIDs []string) GoogleTokenVerifier {
	return newGoogleTokenVerifierWithEndpoints(
		allowedClientIDs,
		defaultGoogleJWKSURL,
		defaultGoogleTokenInfoURL,
		defaultGoogleUserInfoURL,
		nil,
	)
}

func newGoogleTokenVerifierWithEndpoint(allowedClientIDs []string, jwksURL string, client *http.Client) GoogleTokenVerifier {
	return newGoogleTokenVerifierWithEndpoints(
		allowedClientIDs,
		jwksURL,
		defaultGoogleTokenInfoURL,
		defaultGoogleUserInfoURL,
		client,
	)
}

func newGoogleTokenVerifierWithEndpoints(allowedClientIDs []string, jwksURL, tokenInfoURL, userInfoURL string, client *http.Client) GoogleTokenVerifier {
	allowed := make(map[string]struct{})
	for _, cid := range allowedClientIDs {
		if trimmed := strings.TrimSpace(cid); trimmed != "" {
			allowed[trimmed] = struct{}{}
		}
	}
	if len(allowed) == 0 {
		return nil
	}
	if strings.TrimSpace(jwksURL) == "" {
		jwksURL = defaultGoogleJWKSURL
	}
	if strings.TrimSpace(tokenInfoURL) == "" {
		tokenInfoURL = defaultGoogleTokenInfoURL
	}
	if strings.TrimSpace(userInfoURL) == "" {
		userInfoURL = defaultGoogleUserInfoURL
	}
	if client == nil {
		client = &http.Client{Timeout: 8 * time.Second}
	}
	return &googleJWKSVerifier{
		allowedClientIDs: allowed,
		jwksURL:          jwksURL,
		tokenInfoURL:     tokenInfoURL,
		userInfoURL:      userInfoURL,
		httpClient:       client,
		keys:             make(map[string]*rsa.PublicKey),
	}
}

type googleJWTHeader struct {
	Alg string `json:"alg"`
	Kid string `json:"kid"`
	Typ string `json:"typ"`
}

type googleJWTClaims struct {
	Iss           string          `json:"iss"`
	Aud           string          `json:"aud"`
	Sub           string          `json:"sub"`
	Email         string          `json:"email"`
	EmailVerified json.RawMessage `json:"email_verified"`
	Name          string          `json:"name"`
	Picture       string          `json:"picture"`
	Exp           int64           `json:"exp"`
	Nbf           int64           `json:"nbf"`
}

type googleJWKSDocument struct {
	Keys []struct {
		Kty string `json:"kty"`
		Kid string `json:"kid"`
		Alg string `json:"alg"`
		Use string `json:"use"`
		N   string `json:"n"`
		E   string `json:"e"`
	} `json:"keys"`
}

func parseFlexibleBool(raw json.RawMessage) bool {
	if len(raw) == 0 {
		return false
	}
	var b bool
	if err := json.Unmarshal(raw, &b); err == nil {
		return b
	}
	var s string
	if err := json.Unmarshal(raw, &s); err == nil {
		return strings.EqualFold(strings.TrimSpace(s), "true")
	}
	return false
}

func (v *googleJWKSVerifier) Verify(ctx context.Context, idToken string) (*GoogleIdentity, error) {
	raw := strings.TrimSpace(idToken)
	if raw == "" {
		return nil, ErrGoogleTokenInvalid
	}

	parts := strings.Split(raw, ".")
	if len(parts) != 3 {
		return nil, ErrGoogleTokenInvalid
	}

	headerBytes, err := base64.RawURLEncoding.DecodeString(parts[0])
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	var hdr googleJWTHeader
	if err := json.Unmarshal(headerBytes, &hdr); err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	if hdr.Alg != "RS256" || strings.TrimSpace(hdr.Kid) == "" {
		return nil, ErrGoogleTokenInvalid
	}

	payloadBytes, err := base64.RawURLEncoding.DecodeString(parts[1])
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	sigBytes, err := base64.RawURLEncoding.DecodeString(parts[2])
	if err != nil || len(sigBytes) == 0 {
		return nil, ErrGoogleTokenInvalid
	}

	pubKey, err := v.resolvePublicKey(ctx, hdr.Kid)
	if err != nil || pubKey == nil {
		return nil, ErrGoogleTokenInvalid
	}

	signingInput := parts[0] + "." + parts[1]
	digest := sha256.Sum256([]byte(signingInput))
	if err := rsa.VerifyPKCS1v15(pubKey, crypto.SHA256, digest[:], sigBytes); err != nil {
		return nil, ErrGoogleTokenInvalid
	}

	var claims googleJWTClaims
	if err := json.Unmarshal(payloadBytes, &claims); err != nil {
		return nil, ErrGoogleTokenInvalid
	}

	iss := strings.TrimSpace(claims.Iss)
	if iss != "https://accounts.google.com" && iss != "accounts.google.com" {
		return nil, ErrGoogleTokenInvalid
	}
	if _, ok := v.allowedClientIDs[strings.TrimSpace(claims.Aud)]; !ok {
		return nil, ErrGoogleTokenInvalid
	}

	nowUnix := time.Now().Unix()
	if claims.Exp <= 0 || nowUnix > claims.Exp+googleTokenClockSkewSec {
		return nil, ErrGoogleTokenInvalid
	}
	if claims.Nbf > 0 && nowUnix+googleTokenClockSkewSec < claims.Nbf {
		return nil, ErrGoogleTokenInvalid
	}

	sub := strings.TrimSpace(claims.Sub)
	email := strings.ToLower(strings.TrimSpace(claims.Email))
	if sub == "" || email == "" {
		return nil, ErrGoogleTokenInvalid
	}

	emailVerified := parseFlexibleBool(claims.EmailVerified)
	if !emailVerified {
		return nil, ErrGoogleEmailUnverified
	}

	return &GoogleIdentity{
		Sub:           sub,
		Email:         email,
		EmailVerified: true,
		Name:          strings.TrimSpace(claims.Name),
		Picture:       strings.TrimSpace(claims.Picture),
	}, nil
}

// VerifyAccessToken memverifikasi OAuth2 access token (dari Flutter Web GIS) langsung ke Google:
// 1) cek audience (aud/azp) pada tokeninfo agar sesuai GOOGLE_OAUTH_CLIENT_IDS (anti confused-deputy)
// 2) ambil profil terverifikasi (sub, email, email_verified, name, picture) dari userinfo.
func (v *googleJWKSVerifier) VerifyAccessToken(ctx context.Context, accessToken string) (*GoogleIdentity, error) {
	raw := strings.TrimSpace(accessToken)
	if raw == "" {
		return nil, ErrGoogleTokenInvalid
	}

	tiURL := v.tokenInfoURL + "?access_token=" + url.QueryEscape(raw)
	tiReq, err := http.NewRequestWithContext(ctx, http.MethodGet, tiURL, nil)
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	tiResp, err := v.httpClient.Do(tiReq)
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	defer tiResp.Body.Close()
	if tiResp.StatusCode != http.StatusOK {
		return nil, ErrGoogleTokenInvalid
	}
	tiBody, err := io.ReadAll(io.LimitReader(tiResp.Body, 64*1024))
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}

	var tokenInfo struct {
		Aud       string `json:"aud"`
		Azp       string `json:"azp"`
		ExpiresIn string `json:"expires_in"`
	}
	if err := json.Unmarshal(tiBody, &tokenInfo); err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	aud := strings.TrimSpace(tokenInfo.Aud)
	if aud == "" {
		aud = strings.TrimSpace(tokenInfo.Azp)
	}
	if _, ok := v.allowedClientIDs[aud]; !ok {
		return nil, ErrGoogleTokenInvalid
	}
	if expSec, err := strconv.Atoi(strings.TrimSpace(tokenInfo.ExpiresIn)); err == nil && expSec <= 0 {
		return nil, ErrGoogleTokenInvalid
	}

	uiReq, err := http.NewRequestWithContext(ctx, http.MethodGet, v.userInfoURL, nil)
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	uiReq.Header.Set("Authorization", "Bearer "+raw)
	uiResp, err := v.httpClient.Do(uiReq)
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}
	defer uiResp.Body.Close()
	if uiResp.StatusCode != http.StatusOK {
		return nil, ErrGoogleTokenInvalid
	}
	uiBody, err := io.ReadAll(io.LimitReader(uiResp.Body, 64*1024))
	if err != nil {
		return nil, ErrGoogleTokenInvalid
	}

	var userInfo struct {
		Sub           string          `json:"sub"`
		Email         string          `json:"email"`
		EmailVerified json.RawMessage `json:"email_verified"`
		Name          string          `json:"name"`
		Picture       string          `json:"picture"`
	}
	if err := json.Unmarshal(uiBody, &userInfo); err != nil {
		return nil, ErrGoogleTokenInvalid
	}

	sub := strings.TrimSpace(userInfo.Sub)
	email := strings.ToLower(strings.TrimSpace(userInfo.Email))
	if sub == "" || email == "" {
		return nil, ErrGoogleTokenInvalid
	}
	if !parseFlexibleBool(userInfo.EmailVerified) {
		return nil, ErrGoogleEmailUnverified
	}

	return &GoogleIdentity{
		Sub:           sub,
		Email:         email,
		EmailVerified: true,
		Name:          strings.TrimSpace(userInfo.Name),
		Picture:       strings.TrimSpace(userInfo.Picture),
	}, nil
}

func (v *googleJWKSVerifier) resolvePublicKey(ctx context.Context, kid string) (*rsa.PublicKey, error) {
	now := time.Now()
	v.mu.RLock()
	if pub, ok := v.keys[kid]; ok && now.Before(v.expiresAt) {
		v.mu.RUnlock()
		return pub, nil
	}
	canForceRefresh := now.Sub(v.lastRefresh) >= googleJWKSForceCooldown || len(v.keys) == 0 || !now.Before(v.expiresAt)
	v.mu.RUnlock()

	if !canForceRefresh {
		return nil, errors.New("google jwks key not found")
	}
	if err := v.refreshKeys(ctx); err != nil {
		return nil, err
	}

	v.mu.RLock()
	defer v.mu.RUnlock()
	pub, ok := v.keys[kid]
	if !ok {
		return nil, errors.New("google jwks key not found after refresh")
	}
	return pub, nil
}

func (v *googleJWKSVerifier) refreshKeys(ctx context.Context) error {
	req, err := http.NewRequestWithContext(ctx, http.MethodGet, v.jwksURL, nil)
	if err != nil {
		return err
	}
	resp, err := v.httpClient.Do(req)
	if err != nil {
		return err
	}
	defer resp.Body.Close()

	if resp.StatusCode != http.StatusOK {
		return fmt.Errorf("google jwks status %d", resp.StatusCode)
	}
	body, err := io.ReadAll(io.LimitReader(resp.Body, 512*1024))
	if err != nil {
		return err
	}

	var doc googleJWKSDocument
	if err := json.Unmarshal(body, &doc); err != nil {
		return err
	}

	parsed := make(map[string]*rsa.PublicKey, len(doc.Keys))
	for _, k := range doc.Keys {
		if k.Kty != "RSA" || strings.TrimSpace(k.Kid) == "" || k.N == "" || k.E == "" {
			continue
		}
		pub, err := parseRSAPublicKeyFromJWK(k.N, k.E)
		if err != nil {
			continue
		}
		parsed[k.Kid] = pub
	}
	if len(parsed) == 0 {
		return errors.New("no valid RSA keys in google jwks")
	}

	ttl := parseCacheControlMaxAge(resp.Header.Get("Cache-Control"))
	now := time.Now()
	v.mu.Lock()
	v.keys = parsed
	v.lastRefresh = now
	v.expiresAt = now.Add(ttl)
	v.mu.Unlock()
	return nil
}

func parseRSAPublicKeyFromJWK(nB64, eB64 string) (*rsa.PublicKey, error) {
	nBytes, err := base64.RawURLEncoding.DecodeString(nB64)
	if err != nil || len(nBytes) == 0 {
		return nil, errors.New("invalid jwk modulus")
	}
	eBytes, err := base64.RawURLEncoding.DecodeString(eB64)
	if err != nil || len(eBytes) == 0 || len(eBytes) > 8 {
		return nil, errors.New("invalid jwk exponent")
	}
	var eVal int
	for _, b := range eBytes {
		eVal = (eVal << 8) | int(b)
	}
	if eVal < 3 {
		return nil, errors.New("invalid jwk exponent value")
	}
	return &rsa.PublicKey{
		N: new(big.Int).SetBytes(nBytes),
		E: eVal,
	}, nil
}

func parseCacheControlMaxAge(header string) time.Duration {
	for _, part := range strings.Split(header, ",") {
		trimmed := strings.ToLower(strings.TrimSpace(part))
		if strings.HasPrefix(trimmed, "max-age=") {
			val := strings.TrimPrefix(trimmed, "max-age=")
			if secs, err := strconv.Atoi(strings.TrimSpace(val)); err == nil && secs > 0 {
				d := time.Duration(secs) * time.Second
				if d < googleJWKSMinTTL {
					return googleJWKSMinTTL
				}
				if d > googleJWKSMaxTTL {
					return googleJWKSMaxTTL
				}
				return d
			}
		}
	}
	return googleJWKSDefaultTTL
}
