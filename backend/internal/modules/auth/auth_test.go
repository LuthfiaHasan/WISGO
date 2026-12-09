package auth

import (
	"bytes"
	"encoding/json"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

func setupTestRouter() (*gin.Engine, *Handler) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	service := NewService(repo, true) // allow dev bypass in test
	handler := NewHandler(service)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)

	return r, handler
}

func TestNormalizePhoneNumber(t *testing.T) {
	cases := []struct {
		input    string
		expected string
		isErr    bool
	}{
		{"0812-7578-953", "628127578953", false},
		{"+62 812 7578 953", "628127578953", false},
		{"6208127578953", "628127578953", false},
		{"00628127578953", "628127578953", false},
		{"8127578953", "628127578953", false},
		{"12345", "", true},
		{"0711123456", "", true}, // bukan 08
	}

	for _, c := range cases {
		out, err := NormalizePhoneNumber(c.input)
		if c.isErr && err == nil {
			t.Errorf("Expected error for input %s, got %s", c.input, out)
		} else if !c.isErr && out != c.expected {
			t.Errorf("Expected %s for input %s, got %s (err: %v)", c.expected, c.input, out, err)
		}
	}
}

func TestRequestOTP_Success(t *testing.T) {
	r, _ := setupTestRouter()

	body, _ := json.Marshal(OTPRequest{PhoneNumber: "6281299998888"})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(w.Body.Bytes(), &resp)
	if resp.Status != "success" {
		t.Fatalf("Expected status success, got %s", resp.Status)
	}
}

func TestRequestOTP_InvalidPayload(t *testing.T) {
	r, _ := setupTestRouter()

	req := httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader([]byte("{}")))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request, got %d", w.Code)
	}
}

func TestVerifyOTP_SuccessAndWrongCode(t *testing.T) {
	r, _ := setupTestRouter()

	phone := "0812-7578-953"

	// 1. Minta OTP
	reqOTP, _ := json.Marshal(OTPRequest{PhoneNumber: phone})
	w1 := httptest.NewRecorder()
	r.ServeHTTP(w1, httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader(reqOTP)))

	// 2. Verifikasi dengan kode salah (Harus 401)
	wrongVerify, _ := json.Marshal(OTPVerifyRequest{PhoneNumber: phone, OTPCode: "9999"})
	wWrong := httptest.NewRecorder()
	r.ServeHTTP(wWrong, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(wrongVerify)))

	if wWrong.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 Unauthorized for wrong OTP, got %d", wWrong.Code)
	}

	// 3. Verifikasi dengan kode master "1234" (Harus 200 OK)
	validVerify, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: phone,
		OTPCode:     "1234",
		FullName:    "Ahmad Fauzi (Wisatawan)",
	})
	wValid := httptest.NewRecorder()
	r.ServeHTTP(wValid, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(validVerify)))

	if wValid.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for valid OTP, got %d. Body: %s", wValid.Code, wValid.Body.String())
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(wValid.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})
	if data["token"] == "" {
		t.Fatalf("Expected non-empty JWT token")
	}
	user := data["user"].(map[string]interface{})
	if user["full_name"] != "Ahmad Fauzi (Wisatawan)" {
		t.Fatalf("Expected full_name 'Ahmad Fauzi (Wisatawan)', got '%v'", user["full_name"])
	}

	// 4. Test code "2486" (FE prototype code)
	validVerify2, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: phone,
		OTPCode:     "2486",
	})
	wValid2 := httptest.NewRecorder()
	r.ServeHTTP(wValid2, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(validVerify2)))
	if wValid2.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for 2486 dev bypass, got %d", wValid2.Code)
	}
}

func TestOTP_ExpirationAndReplayProtection(t *testing.T) {
	repo := NewRepository()
	service := NewService(repo, true)

	phone := "628127578953"
	// Simpan OTP dengan TTL kedaluwarsa seketika
	_ = repo.SaveOTP(phone, "7777", -1*time.Second)

	_, _, err := service.VerifyOTP(phone, "7777")
	if err == nil {
		t.Fatalf("Expected error for expired OTP")
	}

	// Simpan OTP valid
	_ = repo.SaveOTP(phone, "8888", 300*time.Second)
	user, _, err := service.VerifyOTP(phone, "8888")
	if err != nil || user == nil {
		t.Fatalf("Expected successful verification, got err: %v", err)
	}

	// Verifikasi kedua dengan kode sama harus ditolak (Anti-Replay)
	_, _, err2 := service.VerifyOTP(phone, "8888")
	if err2 == nil {
		t.Fatalf("Expected error on second verification with same OTP (replay attack)")
	}
}

func TestVerifyOTP_WisatawanVsVendorChoices(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Wisatawan Login dengan opsi input wisata (pakai OTP asli dari request-otp)
	reqW, _ := json.Marshal(OTPRequest{PhoneNumber: "6281299990001"})
	wReqW := httptest.NewRecorder()
	r.ServeHTTP(wReqW, httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader(reqW)))
	var otpRespW common.ResponseStandar
	_ = json.Unmarshal(wReqW.Body.Bytes(), &otpRespW)
	otpCodeW := otpRespW.Data.(map[string]interface{})["otp_code_dev"].(string)

	verifyWisatawan, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281299990001",
		OTPCode:     otpCodeW,
		LoginChoice: "wisata",
	})
	wWisatawan := httptest.NewRecorder()
	r.ServeHTTP(wWisatawan, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyWisatawan)))

	if wWisatawan.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for Wisatawan OTP, got %d", wWisatawan.Code)
	}

	var resWisatawan struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wWisatawan.Body.Bytes(), &resWisatawan)
	if resWisatawan.Data.User.Role != "tourist" {
		t.Fatalf("Expected role tourist, got %s", resWisatawan.Data.User.Role)
	}
	if resWisatawan.Data.LoginChoice != "wisata" {
		t.Fatalf("Expected login_choice wisata, got %s", resWisatawan.Data.LoginChoice)
	}

	// 2. Vendor Login dengan opsi input event (pakai OTP asli dari request-otp)
	reqV, _ := json.Marshal(OTPRequest{PhoneNumber: "6281299990002"})
	wReqV := httptest.NewRecorder()
	r.ServeHTTP(wReqV, httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader(reqV)))
	var otpRespV common.ResponseStandar
	_ = json.Unmarshal(wReqV.Body.Bytes(), &otpRespV)
	otpCodeV := otpRespV.Data.(map[string]interface{})["otp_code_dev"].(string)

	verifyVendor, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281299990002",
		OTPCode:     otpCodeV,
		LoginChoice: "event",
	})
	wVendor := httptest.NewRecorder()
	r.ServeHTTP(wVendor, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyVendor)))

	if wVendor.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for Vendor OTP, got %d", wVendor.Code)
	}

	var resVendor struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wVendor.Body.Bytes(), &resVendor)
	if resVendor.Data.User.Role != "vendor" {
		t.Fatalf("Expected role vendor, got %s", resVendor.Data.User.Role)
	}
	if resVendor.Data.LoginChoice != "event" {
		t.Fatalf("Expected login_choice event, got %s", resVendor.Data.LoginChoice)
	}
}

func TestGetCurrentUserMeEndpoint(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Tanpa Authorization header -> 401
	wNoAuth := httptest.NewRecorder()
	r.ServeHTTP(wNoAuth, httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil))
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 for missing Authorization header, got %d", wNoAuth.Code)
	}

	// 2. Token tidak valid -> 401
	reqBad := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqBad.Header.Set("Authorization", "Bearer invalid-token-xyz")
	wBad := httptest.NewRecorder()
	r.ServeHTTP(wBad, reqBad)
	if wBad.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 for invalid token, got %d", wBad.Code)
	}

	// 3. Login OTP untuk mendapatkan token & user valid
	verifyBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "628127578953",
		OTPCode:     "1234",
		FullName:    "Siti Nurbaya",
	})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wLogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 for verify-otp, got %d: %s", wLogin.Code, wLogin.Body.String())
	}
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)

	// 4. GET /api/v1/auth/me dengan token hasil login -> 200 & profil cocok
	reqMe := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMe.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wMe := httptest.NewRecorder()
	r.ServeHTTP(wMe, reqMe)
	if wMe.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for GET /api/v1/auth/me, got %d. Body: %s", wMe.Code, wMe.Body.String())
	}

	var meResp struct {
		Status string                 `json:"status"`
		Data   map[string]interface{} `json:"data"`
	}
	_ = json.Unmarshal(wMe.Body.Bytes(), &meResp)
	if meResp.Status != "success" {
		t.Fatalf("Expected status success, got %s", meResp.Status)
	}
	if meResp.Data["id"] != loginResp.Data.User.ID {
		t.Fatalf("Expected id %s, got %v", loginResp.Data.User.ID, meResp.Data["id"])
	}
	if meResp.Data["full_name"] != "Siti Nurbaya" {
		t.Fatalf("Expected full_name 'Siti Nurbaya', got %v", meResp.Data["full_name"])
	}

	// 5. Token HS256 sah dengan user_id yang tidak ada di repository -> 404
	missingToken, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-tidak-ada",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	reqMissing := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMissing.Header.Set("Authorization", "Bearer "+missingToken)
	wMissing := httptest.NewRecorder()
	r.ServeHTTP(wMissing, reqMissing)
	if wMissing.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 for unknown user token, got %d. Body: %s", wMissing.Code, wMissing.Body.String())
	}
}

func TestVerifyOTPDevBypassRestrictedToWhitelist(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Nomor NON-whitelist memakai kode bypass 1234 -> wajib ditolak (401)
	nonWhitelistBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281999888777",
		OTPCode:     "1234",
	})
	wReject := httptest.NewRecorder()
	r.ServeHTTP(wReject, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(nonWhitelistBody)))
	if wReject.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 Unauthorized for non-whitelisted phone using dev bypass 1234, got %d", wReject.Code)
	}

	// 2. Nomor NON-whitelist memakai OTP asli dari request-otp -> wajib berhasil (200)
	reqOTP, _ := json.Marshal(OTPRequest{PhoneNumber: "6281999888777"})
	wReq := httptest.NewRecorder()
	r.ServeHTTP(wReq, httptest.NewRequest(http.MethodPost, "/api/v1/auth/request-otp", bytes.NewReader(reqOTP)))
	var otpResp common.ResponseStandar
	_ = json.Unmarshal(wReq.Body.Bytes(), &otpResp)
	realCode := otpResp.Data.(map[string]interface{})["otp_code_dev"].(string)

	validBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281999888777",
		OTPCode:     realCode,
	})
	wOk := httptest.NewRecorder()
	r.ServeHTTP(wOk, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(validBody)))
	if wOk.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for non-whitelisted phone with real OTP, got %d", wOk.Code)
	}

	// 3. Nomor whitelist resmi memakai kode bypass 1234 -> wajib berhasil (200)
	whitelistBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "628127578953",
		OTPCode:     "1234",
	})
	wWhitelist := httptest.NewRecorder()
	r.ServeHTTP(wWhitelist, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(whitelistBody)))
	if wWhitelist.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for whitelisted phone using dev bypass 1234, got %d", wWhitelist.Code)
	}
}

func TestSavedPlaces_GetAndToggle(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Ambil daftar tersimpan awal (harus dapat 1 dari seeder)
	wGet := httptest.NewRecorder()
	r.ServeHTTP(wGet, httptest.NewRequest(http.MethodGet, "/api/v1/users/saved?user_id=usr-001", nil))

	if wGet.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for GetSavedPlaces, got %d", wGet.Code)
	}

	// 2. Toggle simpan tempat baru "dest-02"
	toggleReq, _ := json.Marshal(ToggleSavedRequest{UserID: "usr-001", DestinationID: "dest-02"})
	wToggle := httptest.NewRecorder()
	r.ServeHTTP(wToggle, httptest.NewRequest(http.MethodPost, "/api/v1/users/saved", bytes.NewReader(toggleReq)))

	if wToggle.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for ToggleSavedPlace, got %d", wToggle.Code)
	}

	// 3. Toggle hapus kembali "dest-02"
	wToggle2 := httptest.NewRecorder()
	r.ServeHTTP(wToggle2, httptest.NewRequest(http.MethodPost, "/api/v1/users/saved/dest-02?user_id=usr-001", nil))

	if wToggle2.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for ToggleSavedPlace (Delete), got %d", wToggle2.Code)
	}
}

func TestSavedPlaces_RejectMissingUserId(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Post tanpa user_id di body maupun query
	reqNoUser, _ := json.Marshal(map[string]string{
		"destination_id": "dest-02",
	})
	wNoUser := httptest.NewRecorder()
	r.ServeHTTP(wNoUser, httptest.NewRequest(http.MethodPost, "/api/v1/users/saved", bytes.NewReader(reqNoUser)))

	if wNoUser.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request when user_id is missing, got %d. Body: %s", wNoUser.Code, wNoUser.Body.String())
	}

	// 2. Post dengan user_id kosong / spasi
	reqEmptyUser, _ := json.Marshal(map[string]string{
		"user_id":        "   ",
		"destination_id": "dest-02",
	})
	wEmptyUser := httptest.NewRecorder()
	r.ServeHTTP(wEmptyUser, httptest.NewRequest(http.MethodPost, "/api/v1/users/saved", bytes.NewReader(reqEmptyUser)))

	if wEmptyUser.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request when user_id is whitespace, got %d. Body: %s", wEmptyUser.Code, wEmptyUser.Body.String())
	}

	// 3. Post via URL param tanpa user_id
	wUrlParam := httptest.NewRecorder()
	r.ServeHTTP(wUrlParam, httptest.NewRequest(http.MethodPost, "/api/v1/users/saved/dest-02", nil))

	if wUrlParam.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request when user_id is omitted on URL param route, got %d. Body: %s", wUrlParam.Code, wUrlParam.Body.String())
	}
}

func TestProfilePersistenceAcrossRelogin(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. User baru login OTP tanpa full_name -> is_new_user=true, is_profile_complete=false, token JWT HS256
	verifyBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281275789530",
		OTPCode:     "1234",
	})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wLogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for first login, got %d: %s", wLogin.Code, wLogin.Body.String())
	}
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	if err := json.Unmarshal(wLogin.Body.Bytes(), &loginResp); err != nil {
		t.Fatalf("Failed to decode verify-otp response: %v", err)
	}
	if !loginResp.Data.IsNewUser || loginResp.Data.IsProfileComplete {
		t.Fatalf("Expected is_new_user=true & is_profile_complete=false, got new=%v complete=%v", loginResp.Data.IsNewUser, loginResp.Data.IsProfileComplete)
	}
	if strings.Count(loginResp.Data.Token, ".") != 2 {
		t.Fatalf("Expected 3-segment HS256 JWT token, got %q", loginResp.Data.Token)
	}

	// 2. Simpan data diri lewat PUT /api/v1/auth/profile
	updateBody, _ := json.Marshal(map[string]interface{}{
		"full_name":               "Uda Rancak",
		"origin":                  "Bukittinggi",
		"email":                   "uda@rancak.in",
		"emergency_contact_name":  "Uni Siti",
		"emergency_contact_phone": "081234567890",
	})
	reqPut := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(updateBody))
	reqPut.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wPut := httptest.NewRecorder()
	r.ServeHTTP(wPut, reqPut)
	if wPut.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for PUT /api/v1/auth/profile, got %d: %s", wPut.Code, wPut.Body.String())
	}

	// 3. Verifikasi GET /api/v1/auth/me mengembalikan seluruh field yang disimpan
	reqMe := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMe.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wMe := httptest.NewRecorder()
	r.ServeHTTP(wMe, reqMe)
	if wMe.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for GET /api/v1/auth/me, got %d: %s", wMe.Code, wMe.Body.String())
	}
	var meResp struct {
		Data struct {
			FullName              string `json:"full_name"`
			Origin                string `json:"origin"`
			Email                 string `json:"email"`
			EmergencyContactName  string `json:"emergency_contact_name"`
			EmergencyContactPhone string `json:"emergency_contact_phone"`
			IsProfileComplete     bool   `json:"is_profile_complete"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wMe.Body.Bytes(), &meResp)
	if meResp.Data.FullName != "Uda Rancak" || meResp.Data.Origin != "Bukittinggi" || meResp.Data.Email != "uda@rancak.in" ||
		meResp.Data.EmergencyContactName != "Uni Siti" || meResp.Data.EmergencyContactPhone != "081234567890" || !meResp.Data.IsProfileComplete {
		t.Fatalf("Unexpected GET /auth/me payload: %+v", meResp.Data)
	}

	// 4. Simulasikan logout & login kembali dengan nomor yang sama tanpa full_name
	wRelogin := httptest.NewRecorder()
	r.ServeHTTP(wRelogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wRelogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on relogin, got %d: %s", wRelogin.Code, wRelogin.Body.String())
	}
	var reloginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wRelogin.Body.Bytes(), &reloginResp)
	if reloginResp.Data.IsNewUser {
		t.Fatalf("Expected is_new_user=false on relogin")
	}
	if !reloginResp.Data.IsProfileComplete || !reloginResp.Data.User.IsProfileComplete {
		t.Fatalf("Expected is_profile_complete=true on relogin, got top=%v user=%v", reloginResp.Data.IsProfileComplete, reloginResp.Data.User.IsProfileComplete)
	}
	if reloginResp.Data.User.FullName != "Uda Rancak" || reloginResp.Data.User.Origin != "Bukittinggi" || reloginResp.Data.User.Email != "uda@rancak.in" {
		t.Fatalf("Persisted profile lost across relogin: %+v", reloginResp.Data.User)
	}

	// 5. Partial update lewat PATCH /api/v1/auth/me hanya mengubah field yang dikirim
	patchBody, _ := json.Marshal(map[string]interface{}{
		"origin": "Payakumbuh",
	})
	reqPatch := httptest.NewRequest(http.MethodPatch, "/api/v1/auth/me", bytes.NewReader(patchBody))
	reqPatch.Header.Set("Authorization", "Bearer "+reloginResp.Data.Token)
	wPatch := httptest.NewRecorder()
	r.ServeHTTP(wPatch, reqPatch)
	if wPatch.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for PATCH /api/v1/auth/me, got %d: %s", wPatch.Code, wPatch.Body.String())
	}
	var patchResp struct {
		Data struct {
			FullName string `json:"full_name"`
			Origin   string `json:"origin"`
			Email    string `json:"email"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wPatch.Body.Bytes(), &patchResp)
	if patchResp.Data.Origin != "Payakumbuh" || patchResp.Data.FullName != "Uda Rancak" || patchResp.Data.Email != "uda@rancak.in" {
		t.Fatalf("Partial PATCH overwrote existing fields: %+v", patchResp.Data)
	}
}

func TestUpdateProfileValidationAndAuth(t *testing.T) {
	r, _ := setupTestRouter()

	body, _ := json.Marshal(map[string]interface{}{"full_name": "Budi"})
	// 1. Tanpa Bearer token -> 401
	wNoAuth := httptest.NewRecorder()
	r.ServeHTTP(wNoAuth, httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(body)))
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 for missing token, got %d", wNoAuth.Code)
	}

	// 2. Token tidak valid -> 401
	reqBad := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(body))
	reqBad.Header.Set("Authorization", "Bearer token-palsu")
	wBad := httptest.NewRecorder()
	r.ServeHTTP(wBad, reqBad)
	if wBad.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 for invalid token, got %d", wBad.Code)
	}

	// Login user baru untuk uji validasi
	verifyBody, _ := json.Marshal(OTPVerifyRequest{PhoneNumber: "628123456789", OTPCode: "1234"})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)

	// 3. Kosongkan full_name saat ingin melengkapi profil (user masih bernama placeholder) -> 400
	emptyNameBody, _ := json.Marshal(map[string]interface{}{"origin": "Padang"})
	reqEmpty := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(emptyNameBody))
	reqEmpty.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wEmpty := httptest.NewRecorder()
	r.ServeHTTP(wEmpty, reqEmpty)
	if wEmpty.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 when completing profile without full_name, got %d: %s", wEmpty.Code, wEmpty.Body.String())
	}

	// 4. Format email tidak valid -> 400
	badEmailBody, _ := json.Marshal(map[string]interface{}{
		"full_name": "Rina Minang",
		"email":     "bukan-email",
	})
	reqEmail := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(badEmailBody))
	reqEmail.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wEmail := httptest.NewRecorder()
	r.ServeHTTP(wEmail, reqEmail)
	if wEmail.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for invalid email, got %d: %s", wEmail.Code, wEmail.Body.String())
	}

	// 5. Mode "Lewati dulu" (is_profile_complete: false tanpa full_name) -> 200 & tetap incomplete
	skipBody, _ := json.Marshal(map[string]interface{}{
		"origin":              "Solok",
		"is_profile_complete": false,
	})
	reqSkip := httptest.NewRequest(http.MethodPatch, "/api/v1/auth/me", bytes.NewReader(skipBody))
	reqSkip.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wSkip := httptest.NewRecorder()
	r.ServeHTTP(wSkip, reqSkip)
	if wSkip.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for skipped profile update, got %d: %s", wSkip.Code, wSkip.Body.String())
	}
	var skipResp struct {
		Data struct {
			Origin            string `json:"origin"`
			IsProfileComplete bool   `json:"is_profile_complete"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wSkip.Body.Bytes(), &skipResp)
	if skipResp.Data.Origin != "Solok" || skipResp.Data.IsProfileComplete {
		t.Fatalf("Unexpected skip response: %+v", skipResp.Data)
	}
}

func TestSavedPlaces_ResolvesOTPBearerToken(t *testing.T) {
	r, _ := setupTestRouter()

	verifyBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281275789530",
		OTPCode:     "1234",
		FullName:    "Siti Bearer",
	})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wLogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on login, got %d", wLogin.Code)
	}
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)

	// Toggle saved tanpa user_id di body/query — cukup Authorization Bearer
	reqToggle := httptest.NewRequest(http.MethodPost, "/api/v1/users/saved/dest-09", nil)
	reqToggle.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wToggle := httptest.NewRecorder()
	r.ServeHTTP(wToggle, reqToggle)
	if wToggle.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for Bearer-authenticated saved toggle, got %d: %s", wToggle.Code, wToggle.Body.String())
	}

	reqList := httptest.NewRequest(http.MethodGet, "/api/v1/users/saved", nil)
	reqList.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wList := httptest.NewRecorder()
	r.ServeHTTP(wList, reqList)
	if wList.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for GET /api/v1/users/saved, got %d", wList.Code)
	}
	if !strings.Contains(wList.Body.String(), "dest-09") {
		t.Fatalf("Expected dest-09 in saved places list for bearer user, got: %s", wList.Body.String())
	}
}

func TestUploadProfileAvatar(t *testing.T) {
	origDir := avatarLocalDir
	avatarLocalDir = t.TempDir()
	defer func() { avatarLocalDir = origDir }()
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")

	r, _ := setupTestRouter()

	// 1. Tanpa Authorization -> 401
	wNoAuth := httptest.NewRecorder()
	r.ServeHTTP(wNoAuth, httptest.NewRequest(http.MethodPost, "/api/v1/auth/profile/avatar", nil))
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 without token, got %d", wNoAuth.Code)
	}

	// Login dulu (gunakan nomor whitelist QA dev bypass)
	verifyBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "628123456789",
		OTPCode:     "1234",
		FullName:    "Budi Avatar",
	})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wLogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on login, got %d: %s", wLogin.Code, wLogin.Body.String())
	}
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)

	// 2. Non-image payload -> 400
	var badBuf bytes.Buffer
	badWriter := multipart.NewWriter(&badBuf)
	badPart, _ := badWriter.CreateFormFile("avatar", "script.txt")
	_, _ = badPart.Write([]byte("not an image file"))
	_ = badWriter.Close()

	reqBad := httptest.NewRequest(http.MethodPost, "/api/v1/auth/profile/avatar", &badBuf)
	reqBad.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	reqBad.Header.Set("Content-Type", badWriter.FormDataContentType())
	wBad := httptest.NewRecorder()
	r.ServeHTTP(wBad, reqBad)
	if wBad.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for non-image upload, got %d: %s", wBad.Code, wBad.Body.String())
	}

	// 3. Valid PNG upload (1x1 transparent PNG lengkap agar lolos decode & kompresi) -> 200 & tersimpan di GET /auth/me
	validPNG := []byte{
		0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A,
		0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52,
		0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01,
		0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4,
		0x89, 0x00, 0x00, 0x00, 0x0D, 0x49, 0x44, 0x41,
		0x54, 0x78, 0xDA, 0x63, 0xFC, 0xCF, 0xC0, 0x50,
		0x0F, 0x00, 0x04, 0x85, 0x01, 0x80, 0x84, 0xA9,
		0x8C, 0x21, 0x00, 0x00, 0x00, 0x00, 0x49, 0x45,
		0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
	}
	var okBuf bytes.Buffer
	okWriter := multipart.NewWriter(&okBuf)
	okPart, _ := okWriter.CreateFormFile("avatar", "wisgo_avatar.png")
	_, _ = okPart.Write(validPNG)
	_ = okWriter.Close()

	reqOK := httptest.NewRequest(http.MethodPost, "/api/v1/auth/profile/avatar", &okBuf)
	reqOK.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	reqOK.Header.Set("Content-Type", okWriter.FormDataContentType())
	wOK := httptest.NewRecorder()
	r.ServeHTTP(wOK, reqOK)
	if wOK.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for valid avatar upload, got %d: %s", wOK.Code, wOK.Body.String())
	}

	var uploadResp struct {
		Data struct {
			AvatarURL string `json:"avatar_url"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wOK.Body.Bytes(), &uploadResp)
	if !strings.HasPrefix(uploadResp.Data.AvatarURL, "/uploads/avatars/") || !strings.HasSuffix(uploadResp.Data.AvatarURL, ".png") {
		t.Fatalf("Unexpected avatar_url: %q", uploadResp.Data.AvatarURL)
	}

	reqMe := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMe.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wMe := httptest.NewRecorder()
	r.ServeHTTP(wMe, reqMe)
	if wMe.Code != http.StatusOK || !strings.Contains(wMe.Body.String(), uploadResp.Data.AvatarURL) {
		t.Fatalf("Expected GET /auth/me to persist avatar_url %s, got %d: %s", uploadResp.Data.AvatarURL, wMe.Code, wMe.Body.String())
	}
}

func TestRegionsAndStructuredOriginProfile(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. GET /regions/provinces -> 38 provinsi, Sumbar (13) di posisi pertama
	wProv := httptest.NewRecorder()
	r.ServeHTTP(wProv, httptest.NewRequest(http.MethodGet, "/api/v1/regions/provinces", nil))
	if wProv.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for /regions/provinces, got %d: %s", wProv.Code, wProv.Body.String())
	}
	var provResp struct {
		Data []RegionProvince `json:"data"`
	}
	if err := json.Unmarshal(wProv.Body.Bytes(), &provResp); err != nil {
		t.Fatalf("Failed to parse provinces JSON: %v", err)
	}
	if len(provResp.Data) != 38 || provResp.Data[0].ID != "13" || provResp.Data[0].Name != "Sumatera Barat" {
		t.Fatalf("Unexpected provinces payload: len=%d first=%+v", len(provResp.Data), provResp.Data[0])
	}

	// 2. GET /regions/cities?province_id=13 -> 19 Kab/Kota Sumbar
	wCity := httptest.NewRecorder()
	r.ServeHTTP(wCity, httptest.NewRequest(http.MethodGet, "/api/v1/regions/cities?province_id=13", nil))
	if wCity.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for /regions/cities?province_id=13, got %d", wCity.Code)
	}
	var cityResp struct {
		Data []RegionCity `json:"data"`
	}
	_ = json.Unmarshal(wCity.Body.Bytes(), &cityResp)
	if len(cityResp.Data) != 19 {
		t.Fatalf("Expected 19 Sumbar cities, got %d", len(cityResp.Data))
	}

	// 3. Validasi query error -> 400 (kosong) & 404 (tidak ada)
	wNoParam := httptest.NewRecorder()
	r.ServeHTTP(wNoParam, httptest.NewRequest(http.MethodGet, "/api/v1/regions/cities", nil))
	if wNoParam.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 without province_id, got %d", wNoParam.Code)
	}
	wUnknown := httptest.NewRecorder()
	r.ServeHTTP(wUnknown, httptest.NewRequest(http.MethodGet, "/api/v1/regions/cities?province_id=99", nil))
	if wUnknown.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 for unknown province_id, got %d", wUnknown.Code)
	}

	// 4. Login & update profil dengan kode wilayah terstruktur (tanpa kirim string origin)
	verifyBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "628123456789",
		OTPCode:     "1234",
		FullName:    "Andi Wilayah",
	})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)

	structuredBody, _ := json.Marshal(map[string]interface{}{
		"full_name":          "Andi Wilayah",
		"origin_province_id": "32",
		"origin_city_id":     "3273",
	})
	reqStruct := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(structuredBody))
	reqStruct.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wStruct := httptest.NewRecorder()
	r.ServeHTTP(wStruct, reqStruct)
	if wStruct.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for structured origin update, got %d: %s", wStruct.Code, wStruct.Body.String())
	}
	var structResp struct {
		Data struct {
			Origin             string `json:"origin"`
			OriginProvinceID   string `json:"origin_province_id"`
			OriginProvinceName string `json:"origin_province_name"`
			OriginCityID       string `json:"origin_city_id"`
			OriginCityName     string `json:"origin_city_name"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wStruct.Body.Bytes(), &structResp)
	if structResp.Data.Origin != "Kota Bandung, Jawa Barat" ||
		structResp.Data.OriginProvinceName != "Jawa Barat" ||
		structResp.Data.OriginCityName != "Kota Bandung" {
		t.Fatalf("Unexpected structured origin resolution: %+v", structResp.Data)
	}

	// 5. Update profil legacy (hanya string origin) -> otomatis terpetakan ke kode Kemendagri
	legacyBody, _ := json.Marshal(map[string]interface{}{
		"full_name": "Andi Wilayah",
		"origin":    "Bukittinggi, Sumatera Barat",
	})
	reqLegacy := httptest.NewRequest(http.MethodPut, "/api/v1/auth/profile", bytes.NewReader(legacyBody))
	reqLegacy.Header.Set("Authorization", "Bearer "+loginResp.Data.Token)
	wLegacy := httptest.NewRecorder()
	r.ServeHTTP(wLegacy, reqLegacy)
	if wLegacy.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for legacy origin update, got %d: %s", wLegacy.Code, wLegacy.Body.String())
	}
	var legacyResp struct {
		Data struct {
			OriginProvinceID string `json:"origin_province_id"`
			OriginCityID     string `json:"origin_city_id"`
			OriginCityName   string `json:"origin_city_name"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wLegacy.Body.Bytes(), &legacyResp)
	if legacyResp.Data.OriginProvinceID != "13" || legacyResp.Data.OriginCityID != "1375" || legacyResp.Data.OriginCityName != "Kota Bukittinggi" {
		t.Fatalf("Expected legacy origin to resolve to Sumbar/Bukittinggi, got: %+v", legacyResp.Data)
	}
}

func TestAccountDeletion_GracePeriodEscrowGuardCancelAndFinalization(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := NewRepository().(*inMemoryRepository)
	svc := NewService(repo)
	handler := NewHandler(svc)
	r := gin.New()
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Tanpa Bearer -> 401
	wNoAuth := httptest.NewRecorder()
	r.ServeHTTP(wNoAuth, httptest.NewRequest(http.MethodPost, "/api/v1/auth/delete-account", nil))
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 without bearer token, got %d", wNoAuth.Code)
	}

	// 2. Login wisatawan via OTP
	verifyBody, _ := json.Marshal(OTPVerifyRequest{
		PhoneNumber: "6281275789530",
		OTPCode:     "1234",
		FullName:    "Budi Hapus Akun",
	})
	wLogin := httptest.NewRecorder()
	r.ServeHTTP(wLogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wLogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 on login, got %d: %s", wLogin.Code, wLogin.Body.String())
	}
	var loginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wLogin.Body.Bytes(), &loginResp)
	userID := loginResp.Data.User.ID
	token := loginResp.Data.Token

	// Tambah 1 saved place untuk verifikasi pembersihan saat finalisasi
	_, _, _ = repo.ToggleSavedPlace(userID, "dest-001")

	// 3. Guard Escrow aktif -> 409 Conflict
	repo.mu.Lock()
	repo.activeEscrowUsers[userID] = true
	repo.mu.Unlock()
	reqEscrow := httptest.NewRequest(http.MethodPost, "/api/v1/auth/delete-account", nil)
	reqEscrow.Header.Set("Authorization", "Bearer "+token)
	wEscrow := httptest.NewRecorder()
	r.ServeHTTP(wEscrow, reqEscrow)
	if wEscrow.Code != http.StatusConflict {
		t.Fatalf("Expected 409 when user has active escrow, got %d: %s", wEscrow.Code, wEscrow.Body.String())
	}
	repo.mu.Lock()
	delete(repo.activeEscrowUsers, userID)
	repo.mu.Unlock()

	// 4. Ajukan penghapusan akun -> 200 OK dengan masa tenggang 7 hari
	reqDel := httptest.NewRequest(http.MethodPost, "/api/v1/auth/delete-account", nil)
	reqDel.Header.Set("Authorization", "Bearer "+token)
	wDel := httptest.NewRecorder()
	r.ServeHTTP(wDel, reqDel)
	if wDel.Code != http.StatusOK {
		t.Fatalf("Expected 200 on delete-account, got %d: %s", wDel.Code, wDel.Body.String())
	}
	var delResp struct {
		Data struct {
			DeletionScheduledAt *time.Time `json:"deletion_scheduled_at"`
			GracePeriodDays     int        `json:"grace_period_days"`
		} `json:"data"`
	}
	_ = json.Unmarshal(wDel.Body.Bytes(), &delResp)
	if delResp.Data.DeletionScheduledAt == nil || delResp.Data.GracePeriodDays != 7 {
		t.Fatalf("Expected 7-day deletion_scheduled_at, got %+v", delResp.Data)
	}

	// 5. GET /auth/me mengembalikan deletion_scheduled_at yang sama
	reqMe := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMe.Header.Set("Authorization", "Bearer "+token)
	wMe := httptest.NewRecorder()
	r.ServeHTTP(wMe, reqMe)
	if wMe.Code != http.StatusOK || !bytes.Contains(wMe.Body.Bytes(), []byte("deletion_scheduled_at")) {
		t.Fatalf("Expected /auth/me to include deletion_scheduled_at, got %d: %s", wMe.Code, wMe.Body.String())
	}

	// 6. Batalkan penghapusan akun -> 200 OK, deletion_scheduled_at kembali null
	reqCancel := httptest.NewRequest(http.MethodPost, "/api/v1/auth/cancel-delete-account", nil)
	reqCancel.Header.Set("Authorization", "Bearer "+token)
	wCancel := httptest.NewRecorder()
	r.ServeHTTP(wCancel, reqCancel)
	if wCancel.Code != http.StatusOK {
		t.Fatalf("Expected 200 on cancel-delete-account, got %d: %s", wCancel.Code, wCancel.Body.String())
	}
	if u, ok := repo.FindUserByID(userID); !ok || u.DeletionScheduledAt != nil {
		t.Fatalf("Expected DeletionScheduledAt to be nil after cancel, got %+v", u)
	}

	// 7. Simulasi masa tenggang 7 hari sudah terlewati -> lazy finalization saat GET /auth/me
	past := time.Now().UTC().Add(-1 * time.Hour)
	_, _ = repo.ScheduleAccountDeletion(userID, past)
	reqMeExpired := httptest.NewRequest(http.MethodGet, "/api/v1/auth/me", nil)
	reqMeExpired.Header.Set("Authorization", "Bearer "+token)
	wMeExpired := httptest.NewRecorder()
	r.ServeHTTP(wMeExpired, reqMeExpired)
	if wMeExpired.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 after grace period expired, got %d: %s", wMeExpired.Code, wMeExpired.Body.String())
	}

	// Verifikasi PII ter-anonymize & saved_places dibersihkan
	uFinal, ok := repo.FindUserByID(userID)
	if !ok || uFinal.DeletedAt == nil || uFinal.FullName != "Pengguna Dihapus" || uFinal.PhoneNumber != "deleted_"+userID {
		t.Fatalf("Expected anonymized deleted user, got %+v", uFinal)
	}
	if saved, _ := repo.GetSavedPlaces(userID); len(saved) != 0 {
		t.Fatalf("Expected saved_places to be cleared on finalization, got %d", len(saved))
	}

	// 8. Nomor HP lama bisa mendaftar ulang sebagai akun baru yang bersih
	wRelogin := httptest.NewRecorder()
	r.ServeHTTP(wRelogin, httptest.NewRequest(http.MethodPost, "/api/v1/auth/verify-otp", bytes.NewReader(verifyBody)))
	if wRelogin.Code != http.StatusOK {
		t.Fatalf("Expected 200 when re-registering freed phone number, got %d: %s", wRelogin.Code, wRelogin.Body.String())
	}
	var reloginResp struct {
		Data AuthResponse `json:"data"`
	}
	_ = json.Unmarshal(wRelogin.Body.Bytes(), &reloginResp)
	if !reloginResp.Data.IsNewUser || reloginResp.Data.User.ID == userID {
		t.Fatalf("Expected brand-new user after previous account deleted, got isNew=%v id=%s", reloginResp.Data.IsNewUser, reloginResp.Data.User.ID)
	}
}
