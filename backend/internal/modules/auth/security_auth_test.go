package auth

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/gin-gonic/gin"
)

func setupSecurityAuthTestRouter(t *testing.T) (*gin.Engine, Service) {
	t.Helper()
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	svc := NewService(repo, true)
	middleware.SetTokenRevocationChecker(svc.IsTokenJTIRevoked)
	t.Cleanup(func() {
		middleware.SetTokenRevocationChecker(nil)
	})

	if err := svc.EnsureBootstrapAdmin("admin.sec@sumbarprov.go.id", "KomandoAman2026!"); err != nil {
		t.Fatalf("gagal bootstrap admin: %v", err)
	}

	h := NewHandler(svc)
	h.RegisterRoutes(r.Group("/api/v1"))
	return r, svc
}

func TestSecurityAuth_AdminBcryptLoginLockoutRefreshLogoutAndReset(t *testing.T) {
	r, _ := setupSecurityAuthTestRouter(t)

	// 1. Login admin dengan password valid -> 200 OK + signed HS256 JWT + HttpOnly cookies
	loginPayload, _ := json.Marshal(AdminLoginRequest{
		Email:    "admin.sec@sumbarprov.go.id",
		Password: "KomandoAman2026!",
	})
	wLogin := httptest.NewRecorder()
	reqLogin := httptest.NewRequest(http.MethodPost, "/api/v1/auth/admin/login", bytes.NewReader(loginPayload))
	reqLogin.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wLogin, reqLogin)
	if wLogin.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on valid admin login, got %d: %s", wLogin.Code, wLogin.Body.String())
	}

	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)
	if loginResp.Data.Token == "" || loginResp.Data.RefreshToken == "" {
		t.Fatalf("expected both access token and refresh token, got %+v", loginResp.Data)
	}
	// Pastikan cookie HttpOnly diset
	cookies := wLogin.Result().Cookies()
	foundSessionCookie := false
	for _, ck := range cookies {
		if ck.Name == middleware.AdminSessionCookieName && ck.HttpOnly {
			foundSessionCookie = true
		}
	}
	if !foundSessionCookie {
		t.Fatal("expected HttpOnly wisgo_admin_session cookie on admin login")
	}

	// 2. Akses /auth/me dengan access token valid -> 200 OK
	wMe1 := httptest.NewRecorder()
	reqMe1 := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMe1.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	r.ServeHTTP(wMe1, reqMe1)
	if wMe1.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on /auth/me with fresh token, got %d", wMe1.Code)
	}

	// 3. Server-side Sign Out (/auth/logout) -> token lama LANGSUNG ditolak 401!
	logoutBody, _ := json.Marshal(LogoutRequest{RefreshToken: loginResp.Data.RefreshToken})
	wOut := httptest.NewRecorder()
	reqOut := httptest.NewRequest(http.MethodPost, "/api/v1/auth/logout", bytes.NewReader(logoutBody))
	reqOut.Header.Set("Content-Type", "application/json")
	reqOut.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	r.ServeHTTP(wOut, reqOut)
	if wOut.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on logout, got %d", wOut.Code)
	}

	wMeAfterLogout := httptest.NewRecorder()
	reqMeAfterLogout := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMeAfterLogout.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	r.ServeHTTP(wMeAfterLogout, reqMeAfterLogout)
	if wMeAfterLogout.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 Unauthorized after server-side logout, got %d", wMeAfterLogout.Code)
	}

	// 4. Login ulang lalu uji Refresh Token Rotation + Reuse Detection
	wLogin2 := httptest.NewRecorder()
	reqLogin2 := httptest.NewRequest(http.MethodPost, "/api/v1/auth/admin/login", bytes.NewReader(loginPayload))
	reqLogin2.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wLogin2, reqLogin2)
	var loginResp2 struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin2.Body.Bytes(), &loginResp2)

	refBody, _ := json.Marshal(RefreshTokenRequest{RefreshToken: loginResp2.Data.RefreshToken})
	wRef := httptest.NewRecorder()
	reqRef := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", bytes.NewReader(refBody))
	reqRef.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wRef, reqRef)
	if wRef.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on refresh rotation, got %d: %s", wRef.Code, wRef.Body.String())
	}
	var refResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wRef.Body.Bytes(), &refResp)

	// Reuse refresh token lama -> ditolak 401 & mencabut seluruh sesi (termasuk token hasil rotasi!)
	wReuse := httptest.NewRecorder()
	reqReuse := httptest.NewRequest(http.MethodPost, "/api/v1/auth/refresh", bytes.NewReader(refBody))
	reqReuse.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wReuse, reqReuse)
	if wReuse.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 on reused refresh token, got %d", wReuse.Code)
	}
	wAfterReuse := httptest.NewRecorder()
	reqAfterReuse := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqAfterReuse.Header.Set("Authorization", "Bearer "+refResp.Data.Token)
	r.ServeHTTP(wAfterReuse, reqAfterReuse)
	if wAfterReuse.Code != http.StatusUnauthorized {
		t.Fatalf("expected rotated access token to be revoked on refresh reuse attack, got %d", wAfterReuse.Code)
	}

	// 5. Forgot Password (anti-enumeration) + Reset Password (single-use + strong policy)
	fpBody, _ := json.Marshal(ForgotPasswordRequest{Email: "admin.sec@sumbarprov.go.id"})
	wFP := httptest.NewRecorder()
	reqFP := httptest.NewRequest(http.MethodPost, "/api/v1/auth/forgot-password", bytes.NewReader(fpBody))
	reqFP.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wFP, reqFP)
	if wFP.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on forgot-password, got %d", wFP.Code)
	}
	var fpResp struct {
		Data map[string]interface{} `json:"data"`
	}
	_ = json.Unmarshal(wFP.Body.Bytes(), &fpResp)
	resetToken, _ := fpResp.Data["reset_token_dev"].(string)
	if len(resetToken) < 32 {
		t.Fatalf("expected secure dev reset token, got %q", resetToken)
	}

	// Password lemah harus ditolak
	weakReset, _ := json.Marshal(ResetPasswordRequest{Token: resetToken, NewPassword: "weak"})
	wWeak := httptest.NewRecorder()
	reqWeak := httptest.NewRequest(http.MethodPost, "/api/v1/auth/reset-password", bytes.NewReader(weakReset))
	reqWeak.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wWeak, reqWeak)
	if wWeak.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on weak password reset, got %d", wWeak.Code)
	}

	// Password kuat berhasil -> dan pemakaian ulang token reset harus ditolak!
	goodReset, _ := json.Marshal(ResetPasswordRequest{Token: resetToken, NewPassword: "SandiBaruSuper2026"})
	wReset := httptest.NewRecorder()
	reqReset := httptest.NewRequest(http.MethodPost, "/api/v1/auth/reset-password", bytes.NewReader(goodReset))
	reqReset.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wReset, reqReset)
	if wReset.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on valid reset-password, got %d: %s", wReset.Code, wReset.Body.String())
	}

	wResetReplay := httptest.NewRecorder()
	reqResetReplay := httptest.NewRequest(http.MethodPost, "/api/v1/auth/reset-password", bytes.NewReader(goodReset))
	reqResetReplay.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wResetReplay, reqResetReplay)
	if wResetReplay.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 on replayed single-use reset token, got %d", wResetReplay.Code)
	}

	// 6. Brute-force lockout (5 kali salah password -> 429 Too Many Requests)
	wrongBody, _ := json.Marshal(AdminLoginRequest{
		Email:    "admin.sec@sumbarprov.go.id",
		Password: "PasswordSalah999",
	})
	lastStatus := 0
	for i := 0; i < 5; i++ {
		wWrong := httptest.NewRecorder()
		reqWrong := httptest.NewRequest(http.MethodPost, "/api/v1/auth/admin/login", bytes.NewReader(wrongBody))
		reqWrong.Header.Set("Content-Type", "application/json")
		r.ServeHTTP(wWrong, reqWrong)
		lastStatus = wWrong.Code
	}
	if lastStatus != http.StatusTooManyRequests {
		t.Fatalf("expected 429 ACCOUNT_LOCKED on 5th failed login attempt, got %d", lastStatus)
	}
}

func TestSecurityAuth_RejectForgedLegacyAndAlgNoneTokens(t *testing.T) {
	r, _ := setupSecurityAuthTestRouter(t)

	algNone := base64.RawURLEncoding.EncodeToString([]byte(`{"alg":"none","typ":"JWT"}`)) + "." +
		base64.RawURLEncoding.EncodeToString([]byte(`{"sub":"user-admin-dispar-01","role":"admin_dispar","exp":9999999999}`)) + "."
	fakeWisgo := "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9." +
		base64.RawURLEncoding.EncodeToString([]byte(`{"sub":"user-admin-dispar-01","role":"admin_dispar","exp":9999999999}`)) +
		".wisgo_sig_admin_dispar"

	for _, forged := range []string{
		"jwt-wisgo-admin-user-admin-dispar-01-1700000000",
		fakeWisgo,
		algNone,
	} {
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
		req.Header.Set("Authorization", "Bearer "+forged)
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Fatalf("forged token %q should be rejected 401, got %d", forged, w.Code)
		}
	}
}

func TestSecurityAuth_ProductionHidesDevOTP(t *testing.T) {
	t.Setenv("APP_ENV", "production")
	r, _ := setupSecurityAuthTestRouter(t)

	body, _ := json.Marshal(OTPRequest{PhoneNumber: "08127578953"})
	w := httptest.NewRecorder()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(w, req)
	if w.Code != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d", w.Code)
	}
	var resp struct {
		Data map[string]interface{} `json:"data"`
	}
	_ = json.Unmarshal(w.Body.Bytes(), &resp)
	if _, leaked := resp.Data["otp_code_dev"]; leaked {
		t.Fatal("otp_code_dev MUST NOT be returned when APP_ENV=production")
	}
}

func TestSessionCookieSameSitePolicy(t *testing.T) {
	cases := []struct {
		name         string
		appEnv       string
		cookieEnv    string
		wantSameSite http.SameSite
		wantSecure   bool
	}{
		{
			name:         "default empty uses Strict",
			appEnv:       "development",
			cookieEnv:    "",
			wantSameSite: http.SameSiteStrictMode,
			wantSecure:   false,
		},
		{
			name:         "lax sets SameSite=Lax",
			appEnv:       "development",
			cookieEnv:    "lax",
			wantSameSite: http.SameSiteLaxMode,
			wantSecure:   false,
		},
		{
			name:         "none forces Secure=true even in non-prod HTTP",
			appEnv:       "development",
			cookieEnv:    "NONE",
			wantSameSite: http.SameSiteNoneMode,
			wantSecure:   true,
		},
		{
			name:         "unknown value fails closed to Strict",
			appEnv:       "production",
			cookieEnv:    "invalid",
			wantSameSite: http.SameSiteStrictMode,
			wantSecure:   true,
		},
	}

	for _, tc := range cases {
		tc := tc
		t.Run(tc.name, func(t *testing.T) {
			t.Setenv("APP_ENV", tc.appEnv)
			t.Setenv("COOKIE_SAMESITE", tc.cookieEnv)

			gin.SetMode(gin.TestMode)
			r := gin.New()
			r.POST("/login", func(c *gin.Context) {
				setSessionCookies(c, "access-tok", "refresh-tok", 1800)
				c.Status(http.StatusOK)
			})
			r.POST("/logout", func(c *gin.Context) {
				clearSessionCookies(c)
				c.Status(http.StatusOK)
			})

			wLogin := httptest.NewRecorder()
			r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/login", nil))
			loginCookies := wLogin.Result().Cookies()
			if len(loginCookies) != 2 {
				t.Fatalf("expected 2 login cookies, got %d", len(loginCookies))
			}
			for _, ck := range loginCookies {
				if ck.SameSite != tc.wantSameSite || ck.Secure != tc.wantSecure || !ck.HttpOnly {
					t.Fatalf("login cookie %s got SameSite=%v Secure=%v HttpOnly=%v; want SameSite=%v Secure=%v HttpOnly=true",
						ck.Name, ck.SameSite, ck.Secure, ck.HttpOnly, tc.wantSameSite, tc.wantSecure)
				}
			}

			wLogout := httptest.NewRecorder()
			r.ServeHTTP(wLogout, httptest.NewRequest(http.MethodPost, "/logout", nil))
			logoutCookies := wLogout.Result().Cookies()
			if len(logoutCookies) != 2 {
				t.Fatalf("expected 2 logout cookies, got %d", len(logoutCookies))
			}
			for _, ck := range logoutCookies {
				if ck.SameSite != tc.wantSameSite || ck.Secure != tc.wantSecure || !ck.HttpOnly || ck.MaxAge >= 0 {
					t.Fatalf("logout cookie %s got SameSite=%v Secure=%v HttpOnly=%v MaxAge=%d; want SameSite=%v Secure=%v HttpOnly=true MaxAge<0",
						ck.Name, ck.SameSite, ck.Secure, ck.HttpOnly, ck.MaxAge, tc.wantSameSite, tc.wantSecure)
				}
			}
		})
	}
}
