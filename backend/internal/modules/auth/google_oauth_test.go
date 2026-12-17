package auth

import (
	"bytes"
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"encoding/base64"
	"encoding/json"
	"errors"
	"math/big"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/gin-gonic/gin"
)

func signTestRS256JWT(t *testing.T, priv *rsa.PrivateKey, header map[string]interface{}, claims map[string]interface{}) string {
	t.Helper()
	hdrBytes, err := json.Marshal(header)
	if err != nil {
		t.Fatalf("marshal header: %v", err)
	}
	payloadBytes, err := json.Marshal(claims)
	if err != nil {
		t.Fatalf("marshal claims: %v", err)
	}
	hdrSeg := base64.RawURLEncoding.EncodeToString(hdrBytes)
	paySeg := base64.RawURLEncoding.EncodeToString(payloadBytes)
	signingInput := hdrSeg + "." + paySeg
	digest := sha256.Sum256([]byte(signingInput))
	sig, err := rsa.SignPKCS1v15(rand.Reader, priv, crypto.SHA256, digest[:])
	if err != nil {
		t.Fatalf("sign rs256: %v", err)
	}
	return signingInput + "." + base64.RawURLEncoding.EncodeToString(sig)
}

func startTestGoogleJWKSServer(t *testing.T, kid string, pub *rsa.PublicKey) *httptest.Server {
	t.Helper()
	eBytes := big.NewInt(int64(pub.E)).Bytes()
	doc := map[string]interface{}{
		"keys": []map[string]interface{}{
			{
				"kty": "RSA",
				"alg": "RS256",
				"use": "sig",
				"kid": kid,
				"n":   base64.RawURLEncoding.EncodeToString(pub.N.Bytes()),
				"e":   base64.RawURLEncoding.EncodeToString(eBytes),
			},
		},
	}
	body, _ := json.Marshal(doc)
	return httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		w.Header().Set("Content-Type", "application/json")
		w.Header().Set("Cache-Control", "public, max-age=3600")
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write(body)
	}))
}

func TestGoogleJWKSVerifier_RS256Validation(t *testing.T) {
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	otherPriv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate second rsa key: %v", err)
	}

	jwksSrv := startTestGoogleJWKSServer(t, "kid-wisgo-1", &priv.PublicKey)
	defer jwksSrv.Close()

	const clientID = "wisgo-web-client.apps.googleusercontent.com"
	verifier := newGoogleTokenVerifierWithEndpoint([]string{clientID}, jwksSrv.URL, jwksSrv.Client())
	now := time.Now().Unix()

	// 1. Valid RS256 token
	validToken := signTestRS256JWT(t, priv,
		map[string]interface{}{"alg": "RS256", "kid": "kid-wisgo-1", "typ": "JWT"},
		map[string]interface{}{
			"iss":            "https://accounts.google.com",
			"aud":            clientID,
			"sub":            "google-sub-1001",
			"email":          "Budi.Minang@Gmail.com",
			"email_verified": true,
			"name":           "Budi Minang",
			"picture":        "https://lh3.googleusercontent.com/a/budi",
			"exp":            now + 600,
		},
	)
	identity, err := verifier.Verify(context.Background(), validToken)
	if err != nil {
		t.Fatalf("expected valid token to pass, got err: %v", err)
	}
	if identity.Sub != "google-sub-1001" || identity.Email != "budi.minang@gmail.com" || identity.Name != "Budi Minang" || !identity.EmailVerified {
		t.Fatalf("unexpected identity: %+v", identity)
	}

	// 2. Signature mismatch (signed by another private key)
	badSigToken := signTestRS256JWT(t, otherPriv,
		map[string]interface{}{"alg": "RS256", "kid": "kid-wisgo-1"},
		map[string]interface{}{
			"iss": "https://accounts.google.com", "aud": clientID, "sub": "google-sub-1001",
			"email": "budi@gmail.com", "email_verified": true, "exp": now + 600,
		},
	)
	if _, err := verifier.Verify(context.Background(), badSigToken); !errors.Is(err, ErrGoogleTokenInvalid) {
		t.Fatalf("expected ErrGoogleTokenInvalid for bad signature, got %v", err)
	}

	// 3. alg=none attack
	algNoneToken := signTestRS256JWT(t, priv,
		map[string]interface{}{"alg": "none", "kid": "kid-wisgo-1"},
		map[string]interface{}{
			"iss": "https://accounts.google.com", "aud": clientID, "sub": "google-sub-1001",
			"email": "budi@gmail.com", "email_verified": true, "exp": now + 600,
		},
	)
	if _, err := verifier.Verify(context.Background(), algNoneToken); !errors.Is(err, ErrGoogleTokenInvalid) {
		t.Fatalf("expected ErrGoogleTokenInvalid for alg=none, got %v", err)
	}

	// 4. Wrong audience
	wrongAudToken := signTestRS256JWT(t, priv,
		map[string]interface{}{"alg": "RS256", "kid": "kid-wisgo-1"},
		map[string]interface{}{
			"iss": "https://accounts.google.com", "aud": "other-app.apps.googleusercontent.com",
			"sub": "google-sub-1001", "email": "budi@gmail.com", "email_verified": true, "exp": now + 600,
		},
	)
	if _, err := verifier.Verify(context.Background(), wrongAudToken); !errors.Is(err, ErrGoogleTokenInvalid) {
		t.Fatalf("expected ErrGoogleTokenInvalid for wrong aud, got %v", err)
	}

	// 5. Wrong issuer
	wrongIssToken := signTestRS256JWT(t, priv,
		map[string]interface{}{"alg": "RS256", "kid": "kid-wisgo-1"},
		map[string]interface{}{
			"iss": "https://evil.example.com", "aud": clientID,
			"sub": "google-sub-1001", "email": "budi@gmail.com", "email_verified": true, "exp": now + 600,
		},
	)
	if _, err := verifier.Verify(context.Background(), wrongIssToken); !errors.Is(err, ErrGoogleTokenInvalid) {
		t.Fatalf("expected ErrGoogleTokenInvalid for wrong iss, got %v", err)
	}

	// 6. Expired token (beyond 30s clock skew)
	expiredToken := signTestRS256JWT(t, priv,
		map[string]interface{}{"alg": "RS256", "kid": "kid-wisgo-1"},
		map[string]interface{}{
			"iss": "https://accounts.google.com", "aud": clientID,
			"sub": "google-sub-1001", "email": "budi@gmail.com", "email_verified": true, "exp": now - 120,
		},
	)
	if _, err := verifier.Verify(context.Background(), expiredToken); !errors.Is(err, ErrGoogleTokenInvalid) {
		t.Fatalf("expected ErrGoogleTokenInvalid for expired token, got %v", err)
	}

	// 7. Unverified email
	unverifiedToken := signTestRS256JWT(t, priv,
		map[string]interface{}{"alg": "RS256", "kid": "kid-wisgo-1"},
		map[string]interface{}{
			"iss": "https://accounts.google.com", "aud": clientID,
			"sub": "google-sub-1001", "email": "budi@gmail.com", "email_verified": false, "exp": now + 600,
		},
	)
	if _, err := verifier.Verify(context.Background(), unverifiedToken); !errors.Is(err, ErrGoogleEmailUnverified) {
		t.Fatalf("expected ErrGoogleEmailUnverified, got %v", err)
	}
}

func TestGoogleLogin_EndToEndSecurityAndLifecycle(t *testing.T) {
	gin.SetMode(gin.TestMode)

	// 1. Unconfigured Google OAuth -> 503 Service Unavailable
	unconfiguredRouter, _ := setupTestRouter()
	w503 := httptest.NewRecorder()
	bodyUnconf, _ := json.Marshal(GoogleLoginRequest{IDToken: "any-token"})
	req503 := httptest.NewRequest(http.MethodPost, "/api/v1/auth/google", bytes.NewReader(bodyUnconf))
	req503.Header.Set("Content-Type", "application/json")
	unconfiguredRouter.ServeHTTP(w503, req503)
	if w503.Code != http.StatusServiceUnavailable {
		t.Fatalf("expected 503 when Google OAuth not configured, got %d: %s", w503.Code, w503.Body.String())
	}

	// Setup configured router with real RS256 JWKS server
	priv, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("generate rsa key: %v", err)
	}
	jwksSrv := startTestGoogleJWKSServer(t, "kid-e2e-1", &priv.PublicKey)
	defer jwksSrv.Close()

	const clientID = "wisgo-e2e.apps.googleusercontent.com"
	repo := NewRepository().(*inMemoryRepository)
	verifier := newGoogleTokenVerifierWithEndpoint([]string{clientID}, jwksSrv.URL, jwksSrv.Client())
	svc := NewServiceWithGoogle(repo, true, verifier)
	handler := NewHandler(svc)
	r := gin.New()
	handler.RegisterRoutes(r.Group("/api/v1"))

	makeToken := func(sub, email, name string) string {
		return signTestRS256JWT(t, priv,
			map[string]interface{}{"alg": "RS256", "kid": "kid-e2e-1"},
			map[string]interface{}{
				"iss":            "https://accounts.google.com",
				"aud":            clientID,
				"sub":            sub,
				"email":          email,
				"email_verified": true,
				"name":           name,
				"picture":        "https://lh3.googleusercontent.com/a/photo",
				"exp":            time.Now().Unix() + 600,
			},
		)
	}

	postGoogle := func(idToken string) *httptest.ResponseRecorder {
		b, _ := json.Marshal(GoogleLoginRequest{IDToken: idToken})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/google", bytes.NewReader(b))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		return w
	}

	// 2. Empty id_token -> 400
	if w400 := postGoogle("   "); w400.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for empty id_token, got %d", w400.Code)
	}

	// 3. New Google user #1 (phone_number == "")
	w1 := postGoogle(makeToken("sub-google-1", "rina.minang@gmail.com", "Rina Minang"))
	if w1.Code != http.StatusOK {
		t.Fatalf("expected 200 for new Google user, got %d: %s", w1.Code, w1.Body.String())
	}
	if strings.Contains(w1.Body.String(), "google_sub") || strings.Contains(w1.Body.String(), "sub-google-1") {
		t.Fatalf("response must never expose google_sub: %s", w1.Body.String())
	}
	var resp1 struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
	if !resp1.Data.IsNewUser || resp1.Data.IsProfileComplete || resp1.Data.Token == "" || resp1.Data.RefreshToken == "" {
		t.Fatalf("unexpected resp1: %+v", resp1.Data)
	}
	if resp1.Data.User.PhoneNumber != "" || resp1.Data.User.Email != "rina.minang@gmail.com" {
		t.Fatalf("unexpected user1: %+v", resp1.Data.User)
	}

	// 4. Second new Google user (also phone_number == "" -> no collision)
	w2 := postGoogle(makeToken("sub-google-2", "agus.padang@gmail.com", "Agus Padang"))
	if w2.Code != http.StatusOK {
		t.Fatalf("expected 200 for second Google user, got %d: %s", w2.Code, w2.Body.String())
	}
	var resp2 struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
	if resp2.Data.User.ID == resp1.Data.User.ID {
		t.Fatalf("expected distinct user IDs for two Google accounts")
	}

	// 5. Returning login for user #1 via google_sub -> is_new_user == false & same user ID
	w1Again := postGoogle(makeToken("sub-google-1", "rina.minang@gmail.com", "Rina Minang"))
	if w1Again.Code != http.StatusOK {
		t.Fatalf("expected 200 on returning Google login, got %d: %s", w1Again.Code, w1Again.Body.String())
	}
	var resp1Again struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(w1Again.Body.Bytes(), &resp1Again)
	if resp1Again.Data.IsNewUser || resp1Again.Data.User.ID != resp1.Data.User.ID {
		t.Fatalf("expected returning user %s, got isNew=%v id=%s", resp1.Data.User.ID, resp1Again.Data.IsNewUser, resp1Again.Data.User.ID)
	}

	// 6. User #1 adds WhatsApp phone via PUT /auth/profile, then User #2 tries duplicate phone -> 409 Conflict
	phoneVal := "0812-8888-9999"
	upd1, _ := json.Marshal(UpdateProfileRequest{FullName: "Rina Minang", PhoneNumber: &phoneVal})
	reqUpd1 := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(upd1))
	reqUpd1.Header.Set("Content-Type", "application/json")
	reqUpd1.Header.Set("Authorization", "Bearer "+resp1.Data.Token)
	wUpd1 := httptest.NewRecorder()
	r.ServeHTTP(wUpd1, reqUpd1)
	if wUpd1.Code != http.StatusOK || !strings.Contains(wUpd1.Body.String(), "6281288889999") {
		t.Fatalf("expected 200 and normalized phone 6281288889999, got %d: %s", wUpd1.Code, wUpd1.Body.String())
	}

	reqUpd2 := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(upd1))
	reqUpd2.Header.Set("Content-Type", "application/json")
	reqUpd2.Header.Set("Authorization", "Bearer "+resp2.Data.Token)
	wUpd2 := httptest.NewRecorder()
	r.ServeHTTP(wUpd2, reqUpd2)
	if wUpd2.Code != http.StatusConflict {
		t.Fatalf("expected 409 Conflict for duplicate phone_number, got %d: %s", wUpd2.Code, wUpd2.Body.String())
	}

	// 6b. User #2 tries to change email to User #1's email -> 409 Conflict (not 500)
	dupEmail := "RINA.MINANG@GMAIL.COM"
	updEmailBody, _ := json.Marshal(UpdateProfileRequest{FullName: "Agus Padang", Email: &dupEmail})
	reqUpdEmail := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(updEmailBody))
	reqUpdEmail.Header.Set("Content-Type", "application/json")
	reqUpdEmail.Header.Set("Authorization", "Bearer "+resp2.Data.Token)
	wUpdEmail := httptest.NewRecorder()
	r.ServeHTTP(wUpdEmail, reqUpdEmail)
	if wUpdEmail.Code != http.StatusConflict {
		t.Fatalf("expected 409 Conflict for duplicate email, got %d: %s", wUpdEmail.Code, wUpdEmail.Body.String())
	}

	// 7. Admin account email -> 403 Forbidden
	_ = repo.CreateUser(models.User{
		ID:          "usr-admin-test",
		PhoneNumber: "628110009999",
		FullName:    "Admin Dispar",
		Role:        "admin_dispar",
		Email:       "admin.dispar@gmail.com",
		CreatedAt:   time.Now(),
	})
	if w403 := postGoogle(makeToken("sub-admin-try", "admin.dispar@gmail.com", "Admin")); w403.Code != http.StatusForbidden {
		t.Fatalf("expected 403 Forbidden for admin email Google login, got %d: %s", w403.Code, w403.Body.String())
	}

	// 8. Existing OTP tourist with same email (unlinked google_sub) -> 409 Conflict (anti pre-hijacking)
	_ = repo.CreateUser(models.User{
		ID:          "usr-otp-existing",
		PhoneNumber: "628129990001",
		FullName:    "User OTP Eksisting",
		Role:        "tourist",
		Email:       "otp.owned@gmail.com",
		CreatedAt:   time.Now(),
	})
	if w409 := postGoogle(makeToken("sub-attacker", "otp.owned@gmail.com", "Attacker")); w409.Code != http.StatusConflict {
		t.Fatalf("expected 409 Conflict for OTP-owned email, got %d: %s", w409.Code, w409.Body.String())
	}

	// 9. Deleted Google account past 7-day grace period -> lazy finalization & clean re-registration
	past := time.Now().UTC().Add(-2 * time.Hour)
	_, _ = repo.ScheduleAccountDeletion(resp2.Data.User.ID, past)
	wReReg := postGoogle(makeToken("sub-google-2", "agus.padang@gmail.com", "Agus Baru"))
	if wReReg.Code != http.StatusOK {
		t.Fatalf("expected 200 on re-registering deleted Google account, got %d: %s", wReReg.Code, wReReg.Body.String())
	}
	var respReReg struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wReReg.Body.Bytes(), &respReReg)
	if !respReReg.Data.IsNewUser || respReReg.Data.User.ID == resp2.Data.User.ID {
		t.Fatalf("expected brand-new user after expired deletion grace period, got isNew=%v id=%s", respReReg.Data.IsNewUser, respReReg.Data.User.ID)
	}
}

func TestGoogleVerifier_AccessTokenWebValidation(t *testing.T) {
	const clientID = "wisgo-web-only.apps.googleusercontent.com"

	tokenInfoSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		tok := r.URL.Query().Get("access_token")
		w.Header().Set("Content-Type", "application/json")
		switch tok {
		case "valid-web-access-token":
			_, _ = w.Write([]byte(`{"aud":"` + clientID + `","expires_in":"3599"}`))
		case "wrong-aud-access-token":
			_, _ = w.Write([]byte(`{"aud":"other-app.apps.googleusercontent.com","expires_in":"3599"}`))
		case "unverified-email-token":
			_, _ = w.Write([]byte(`{"aud":"` + clientID + `","expires_in":"3599"}`))
		default:
			w.WriteHeader(http.StatusBadRequest)
		}
	}))
	defer tokenInfoSrv.Close()

	userInfoSrv := httptest.NewServer(http.HandlerFunc(func(w http.ResponseWriter, r *http.Request) {
		authHdr := r.Header.Get("Authorization")
		w.Header().Set("Content-Type", "application/json")
		switch authHdr {
		case "Bearer valid-web-access-token":
			_, _ = w.Write([]byte(`{"sub":"web-sub-1","email":"Web.User@Gmail.com","email_verified":true,"name":"Web User","picture":"https://lh3.googleusercontent.com/a/web"}`))
		case "Bearer unverified-email-token":
			_, _ = w.Write([]byte(`{"sub":"web-sub-2","email":"unverified@gmail.com","email_verified":false,"name":"No Verify"}`))
		default:
			w.WriteHeader(http.StatusUnauthorized)
		}
	}))
	defer userInfoSrv.Close()

	verifier := newGoogleTokenVerifierWithEndpoints([]string{clientID}, "", tokenInfoSrv.URL, userInfoSrv.URL, tokenInfoSrv.Client())

	// 1. Valid Web access token -> passes
	id, err := verifier.VerifyAccessToken(context.Background(), "valid-web-access-token")
	if err != nil {
		t.Fatalf("expected valid web access token to pass, got %v", err)
	}
	if id.Sub != "web-sub-1" || id.Email != "web.user@gmail.com" || id.Name != "Web User" {
		t.Fatalf("unexpected web identity: %+v", id)
	}

	// 2. Wrong audience (confused deputy attack) -> rejected
	if _, err := verifier.VerifyAccessToken(context.Background(), "wrong-aud-access-token"); !errors.Is(err, ErrGoogleTokenInvalid) {
		t.Fatalf("expected ErrGoogleTokenInvalid for wrong aud, got %v", err)
	}

	// 3. Unverified email -> rejected
	if _, err := verifier.VerifyAccessToken(context.Background(), "unverified-email-token"); !errors.Is(err, ErrGoogleEmailUnverified) {
		t.Fatalf("expected ErrGoogleEmailUnverified, got %v", err)
	}
}
