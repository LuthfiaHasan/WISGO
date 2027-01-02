package gamification

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/gin-gonic/gin"
)

func setupTestRouter() (*gin.Engine, *Handler) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	svc := NewService(repo).(*service)
	// Simulasi jeda perjalanan realistis antar-kota Sumbar (+2 jam per check-in) untuk test multi-spot eksisting.
	// Test khusus impossible-travel memakai clock deterministik sendiri.
	simNow := time.Now().Add(-48 * time.Hour)
	svc.setNowFunc(func() time.Time {
		simNow = simNow.Add(2 * time.Hour)
		return simNow
	})
	handler := NewHandler(svc)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)

	return r, handler
}

func touristAuthHeader(t *testing.T, userID string) string {
	t.Helper()
	tok, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":  userID,
		"role": "tourist",
		"exp":  time.Now().Add(time.Hour).Unix(),
	}, "")
	if err != nil {
		t.Fatalf("gagal sign test JWT untuk %s: %v", userID, err)
	}
	return "Bearer " + tok
}

func TestGPSCheckIn_AntiFakeGPS_ValidAndInvalid(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Valid Check-In: Wisatawan berada di Jam Gadang Bukittinggi (radius ~15 meter)
	// Jam Gadang resmi: -0.3051, 100.3695
	validBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-001",
		DestinationID: "spot-jam-gadang",
		Latitude:      -0.3052,
		Longitude:     100.3696,
	})
	reqValid := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(validBody))
	reqValid.Header.Set("Content-Type", "application/json")
	reqValid.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	wValid := httptest.NewRecorder()
	r.ServeHTTP(wValid, reqValid)

	if wValid.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for valid GPS check-in, got %d. Body: %s", wValid.Code, wValid.Body.String())
	}

	var respValid common.ResponseStandar
	_ = json.Unmarshal(wValid.Body.Bytes(), &respValid)
	checkInData := respValid.Data.(map[string]interface{})
	if checkInData["is_within_radius"].(bool) != true {
		t.Fatalf("Expected is_within_radius=true")
	}
	if checkInData["badge_earned"].(string) != "Lencana Penjaga Waktu Minang" {
		t.Fatalf("Expected badge 'Lencana Penjaga Waktu Minang', got %v", checkInData["badge_earned"])
	}

	// 2. Fake GPS Check-In: Lokasi di Padang (-0.9634, 100.3547) mencoba check-in di Jam Gadang (~70km)
	fakeBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-001",
		DestinationID: "spot-jam-gadang",
		Latitude:      -0.9634,
		Longitude:     100.3547,
	})
	reqFake := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(fakeBody))
	reqFake.Header.Set("Content-Type", "application/json")
	reqFake.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	wFake := httptest.NewRecorder()
	r.ServeHTTP(wFake, reqFake)

	if wFake.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for fake GPS check-in > 200m, got %d", wFake.Code)
	}

	var respFake common.ResponseStandar
	_ = json.Unmarshal(wFake.Body.Bytes(), &respFake)
	if !strings.Contains(respFake.Message, "Anti-Fake GPS") {
		t.Fatalf("Expected error message to mention Anti-Fake GPS, got: %s", respFake.Message)
	}
}

func TestDigitalPassport_ProgressAndSummary(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Check-in ke spot Jam Gadang
	c1, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-001",
		DestinationID: "spot-jam-gadang",
		Latitude:      -0.3051,
		Longitude:     100.3695,
	})
	req1 := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(c1))
	req1.Header.Set("Content-Type", "application/json")
	req1.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	r.ServeHTTP(httptest.NewRecorder(), req1)

	// 2. Ambil paspor digital
	getReq := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id=usr-001", nil)
	getW := httptest.NewRecorder()
	r.ServeHTTP(getW, getReq)

	if getW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GetDigitalPassport, got %d", getW.Code)
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(getW.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})

	if int(data["total_stamps"].(float64)) != 1 {
		t.Fatalf("Expected total_stamps=1, got %v", data["total_stamps"])
	}
	if int(data["required_stamps"].(float64)) != 10 {
		t.Fatalf("Expected required_stamps=10, got %v", data["required_stamps"])
	}
	if data["completion_percentage"].(float64) != 10.0 {
		t.Fatalf("Expected 10.0%% completion, got %v", data["completion_percentage"])
	}
}

func TestGovernorCertificate_RequirementAndIssuance(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Permintaan sertifikat sebelum 10 titik terpenuhi (harus ditolak 400 Bad Request)
	certReqPremature, _ := json.Marshal(CertificateRequest{
		UserID:   "usr-001",
		FullName: "Rahmat Hidayat",
	})
	reqPremature := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certReqPremature))
	reqPremature.Header.Set("Content-Type", "application/json")
	reqPremature.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	wPremature := httptest.NewRecorder()
	r.ServeHTTP(wPremature, reqPremature)

	if wPremature.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request when stamps < 10, got %d", wPremature.Code)
	}

	// 2. Check-in ke seluruh 10 titik ikonik Minangkabau (ID sinkron dengan tabel destinations)
	spots := []struct {
		id  string
		lat float64
		lon float64
	}{
		{"dest-001", -0.1023, 100.6728},
		{"dest-002", -0.30519, 100.36947},
		{"dest-003", -0.47126, 100.62142},
		{"dest-005", -1.2186, 100.4192},
		{"dest-006", -0.0681, 100.6978},
		{"dest-007", -0.2683, 100.2375},
		{"dest-009", -0.9897, 100.3592},
		{"dest-013", -0.4578, 100.4936},
		{"dest-018", -0.6175, 100.5367},
		{"dest-019", -0.4836, 100.3389},
	}

	for _, s := range spots {
		b, _ := json.Marshal(CheckInRequest{
			UserID:        "usr-001",
			DestinationID: s.id,
			Latitude:      s.lat,
			Longitude:     s.lon,
		})
		rCheck := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(b))
		rCheck.Header.Set("Content-Type", "application/json")
		rCheck.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
		w := httptest.NewRecorder()
		r.ServeHTTP(w, rCheck)
		if w.Code != http.StatusOK {
			t.Fatalf("Failed checkin for %s: %s", s.id, w.Body.String())
		}
	}

	// 3. Check-in 10 spot hanya menghasilkan 500 XP (< min_xp Level 5 = 2000), masih ditolak 400
	certReq, _ := json.Marshal(CertificateRequest{
		UserID:   "usr-001",
		FullName: "Rahmat Hidayat (Wisatawan Teladan)",
	})
	reqBelowTier5 := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certReq))
	reqBelowTier5.Header.Set("Content-Type", "application/json")
	reqBelowTier5.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	wBelowTier5 := httptest.NewRecorder()
	r.ServeHTTP(wBelowTier5, reqBelowTier5)
	if wBelowTier5.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request when XP (500) < Tier 5 min_xp (2000), got %d. Body: %s", wBelowTier5.Code, wBelowTier5.Body.String())
	}

	// 4. Capai ambang Tier 5 (2000 XP) via verifikasi XP -> sertifikat terbit otomatis; POST /certificate mengembalikan sertifikat yang sama (200 OK)
	xpBody, _ := json.Marshal(VerifyUserXPRequest{
		DestinationName: "Penjelajahan Ranah Minang",
		XPDelta:         1500,
	})
	reqXP := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/admin/profiles/usr-001/verify-xp", bytes.NewReader(xpBody))
	reqXP.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqXP.Header.Set("Content-Type", "application/json")
	wXP := httptest.NewRecorder()
	r.ServeHTTP(wXP, reqXP)
	if wXP.Code != http.StatusCreated && wXP.Code != http.StatusOK {
		t.Fatalf("Expected 200/201 verifying XP to reach Tier 5, got %d: %s", wXP.Code, wXP.Body.String())
	}

	reqCert := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certReq))
	reqCert.Header.Set("Content-Type", "application/json")
	reqCert.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	wCert := httptest.NewRecorder()
	r.ServeHTTP(wCert, reqCert)

	if wCert.Code != http.StatusOK && wCert.Code != http.StatusCreated {
		t.Fatalf("Expected 200/201 for Tier 5 certificate, got %d. Body: %s", wCert.Code, wCert.Body.String())
	}

	var respCert common.ResponseStandar
	_ = json.Unmarshal(wCert.Body.Bytes(), &respCert)
	certData := respCert.Data.(map[string]interface{})
	if !strings.HasPrefix(certData["certificate_id"].(string), "WISGO-GUB-SB") {
		t.Fatalf("Expected certificate_id to start with 'WISGO-GUB-SB', got %v", certData["certificate_id"])
	}
	if int(certData["total_spots_visited"].(float64)) != 10 {
		t.Fatalf("Expected total_spots_visited=10, got %v", certData["total_spots_visited"])
	}

	// 5. Klaim ulang sertifikat: harus mengembalikan sertifikat yang sama (200 OK)
	wCertRepeat := httptest.NewRecorder()
	reqCertRepeat := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certReq))
	reqCertRepeat.Header.Set("Content-Type", "application/json")
	reqCertRepeat.Header.Set("Authorization", touristAuthHeader(t, "usr-001"))
	r.ServeHTTP(wCertRepeat, reqCertRepeat)

	if wCertRepeat.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for repeated certificate request, got %d", wCertRepeat.Code)
	}
}

func TestValidateGPSCheckIn_RejectMissingOrEmptyUserId(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Missing user_id field
	noUserPayload := []byte(`{
		"destination_id": "spot-jam-gadang",
		"latitude": -0.3051,
		"longitude": 100.3695
	}`)
	reqNoUser := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(noUserPayload))
	reqNoUser.Header.Set("Content-Type", "application/json")
	wNoUser := httptest.NewRecorder()
	r.ServeHTTP(wNoUser, reqNoUser)

	if wNoUser.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 Unauthorized for check-in without Bearer token, got %d. Body: %s", wNoUser.Code, wNoUser.Body.String())
	}

	// 2. Whitespace user_id tanpa token -> 401 Unauthorized
	emptyUserPayload := []byte(`{
		"user_id": "   ",
		"destination_id": "spot-jam-gadang",
		"latitude": -0.3051,
		"longitude": 100.3695
	}`)
	reqEmptyUser := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(emptyUserPayload))
	reqEmptyUser.Header.Set("Content-Type", "application/json")
	wEmptyUser := httptest.NewRecorder()
	r.ServeHTTP(wEmptyUser, reqEmptyUser)

	if wEmptyUser.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 Unauthorized for check-in without token (whitespace user_id), got %d. Body: %s", wEmptyUser.Code, wEmptyUser.Body.String())
	}
}

func TestCheckIn_DuplicateIdempotentAndAdminIconicSpots(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Check-in pertama: already_checked_in=false, xp_earned=50
	body, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-dup-01",
		DestinationID: "dest-001",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	})
	w1 := httptest.NewRecorder()
	req1 := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(body))
	req1.Header.Set("Content-Type", "application/json")
	req1.Header.Set("Authorization", touristAuthHeader(t, "usr-dup-01"))
	r.ServeHTTP(w1, req1)
	if w1.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on first check-in, got %d: %s", w1.Code, w1.Body.String())
	}
	var resp1 common.ResponseStandar
	_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
	d1 := resp1.Data.(map[string]interface{})
	if d1["already_checked_in"].(bool) != false || int(d1["xp_earned"].(float64)) != 50 {
		t.Fatalf("Expected fresh check-in with 50 XP, got %+v", d1)
	}

	// 2. Check-in kedua di destinasi yang sama: already_checked_in=true, xp_earned=0, total_stamps tetap 1
	w2 := httptest.NewRecorder()
	req2 := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(body))
	req2.Header.Set("Content-Type", "application/json")
	req2.Header.Set("Authorization", touristAuthHeader(t, "usr-dup-01"))
	r.ServeHTTP(w2, req2)
	if w2.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on duplicate check-in, got %d: %s", w2.Code, w2.Body.String())
	}
	var resp2 common.ResponseStandar
	_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
	d2 := resp2.Data.(map[string]interface{})
	if d2["already_checked_in"].(bool) != true || int(d2["xp_earned"].(float64)) != 0 || int(d2["total_stamps"].(float64)) != 1 {
		t.Fatalf("Expected idempotent duplicate check-in with 0 XP and 1 stamp, got %+v", d2)
	}

	// 3. GET /passport tanpa user_id wajib 400 Bad Request
	wNoUID := httptest.NewRecorder()
	r.ServeHTTP(wNoUID, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport", nil))
	if wNoUID.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 when user_id is missing on /passport, got %d", wNoUID.Code)
	}

	// 4. GET /gamification/spots mengembalikan 10 spot
	wSpots := httptest.NewRecorder()
	r.ServeHTTP(wSpots, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/spots", nil))
	if wSpots.Code != http.StatusOK {
		t.Fatalf("Expected 200 on GET /gamification/spots, got %d", wSpots.Code)
	}

	// 5. PUT /gamification/admin/iconic-spots mengubah daftar spot aktif
	adminBody, _ := json.Marshal(UpdateIconicSpotsRequest{
		UpdatedBy: "admin-dispar",
		Spots: []AdminIconicSpotInput{
			{DestinationID: "dest-001", BadgeName: "Lencana Harau Baru", SortOrder: 1},
			{DestinationID: "dest-002", BadgeName: "Lencana Jam Gadang Baru", SortOrder: 2},
		},
	})
	wAdmin := httptest.NewRecorder()
	reqAdmin := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(adminBody))
	reqAdmin.Header.Set("Content-Type", "application/json")
	reqAdmin.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wAdmin, reqAdmin)
	if wAdmin.Code != http.StatusOK {
		t.Fatalf("Expected 200 on PUT /gamification/admin/iconic-spots, got %d: %s", wAdmin.Code, wAdmin.Body.String())
	}
	var respAdmin common.ResponseStandar
	_ = json.Unmarshal(wAdmin.Body.Bytes(), &respAdmin)
	adminData := respAdmin.Data.(map[string]interface{})
	if int(adminData["total"].(float64)) != 2 {
		t.Fatalf("Expected 2 active spots after admin update, got %v", adminData["total"])
	}
}

func TestGPSCheckIn_ByQRPlacardCode(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. GET /gamification/spots harus menyertakan qr_placard_code untuk dest-001
	wSpots := httptest.NewRecorder()
	r.ServeHTTP(wSpots, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/spots", nil))
	if wSpots.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on /spots, got %d", wSpots.Code)
	}
	var respSpots common.ResponseStandar
	_ = json.Unmarshal(wSpots.Body.Bytes(), &respSpots)
	spotsList := respSpots.Data.(map[string]interface{})["spots"].([]interface{})
	firstSpot := spotsList[0].(map[string]interface{})
	if firstSpot["qr_placard_code"] != "QR-SMBR-LPK-001" {
		t.Fatalf("Expected qr_placard_code=QR-SMBR-LPK-001 on dest-001, got %v", firstSpot["qr_placard_code"])
	}

	// 2. Check-in menggunakan qr_placard_code (case-insensitive) tanpa destination_id
	qrPayload := []byte(`{
		"user_id": "usr-qr-01",
		"qr_placard_code": "qr-smbr-lpk-001",
		"latitude": -0.1023,
		"longitude": 100.6728
	}`)
	wQR := httptest.NewRecorder()
	reqQR := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(qrPayload))
	reqQR.Header.Set("Content-Type", "application/json")
	reqQR.Header.Set("Authorization", touristAuthHeader(t, "usr-qr-01"))
	r.ServeHTTP(wQR, reqQR)
	if wQR.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for check-in by qr_placard_code, got %d. Body: %s", wQR.Code, wQR.Body.String())
	}
	var respQR common.ResponseStandar
	_ = json.Unmarshal(wQR.Body.Bytes(), &respQR)
	qrData := respQR.Data.(map[string]interface{})
	if qrData["destination_id"] != "dest-001" || int(qrData["total_stamps"].(float64)) != 1 {
		t.Fatalf("Expected destination_id=dest-001 and total_stamps=1, got %+v", qrData)
	}

	// 3. Kode plakat tidak dikenal -> 404 Not Found
	invalidPayload := []byte(`{
		"user_id": "usr-qr-01",
		"qr_placard_code": "QR-INVALID-999",
		"latitude": -0.1023,
		"longitude": 100.6728
	}`)
	wInvalid := httptest.NewRecorder()
	reqInvalid := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(invalidPayload))
	reqInvalid.Header.Set("Content-Type", "application/json")
	reqInvalid.Header.Set("Authorization", touristAuthHeader(t, "usr-qr-01"))
	r.ServeHTTP(wInvalid, reqInvalid)
	if wInvalid.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 Not Found for unknown qr_placard_code, got %d. Body: %s", wInvalid.Code, wInvalid.Body.String())
	}
}

func TestGamificationSecurity_AdminRBACAndUserTokenMismatch(t *testing.T) {
	r, _ := setupTestRouter()

	adminBody, _ := json.Marshal(UpdateIconicSpotsRequest{
		UpdatedBy: "attacker",
		Spots: []AdminIconicSpotInput{
			{DestinationID: "dest-001", BadgeName: "Hack", SortOrder: 1},
		},
	})

	// 1. PUT /admin/iconic-spots tanpa token -> 401 Unauthorized
	wNoToken := httptest.NewRecorder()
	reqNoToken := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(adminBody))
	reqNoToken.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wNoToken, reqNoToken)
	if wNoToken.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 without Authorization header, got %d", wNoToken.Code)
	}

	// 2. PUT /admin/iconic-spots dengan token tourist -> 403 Forbidden
	wTourist := httptest.NewRecorder()
	reqTourist := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(adminBody))
	reqTourist.Header.Set("Content-Type", "application/json")
	reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	r.ServeHTTP(wTourist, reqTourist)
	if wTourist.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for tourist calling admin endpoint, got %d", wTourist.Code)
	}

	// 3. POST /checkin dengan Bearer token usr-A tetapi body user_id usr-B -> 403 Forbidden
	spoofPayload := []byte(`{
		"user_id": "usr-B",
		"destination_id": "dest-001",
		"latitude": -0.1023,
		"longitude": 100.6728
	}`)
	wSpoof := httptest.NewRecorder()
	tokenUsrA, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-A",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	reqSpoof := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(spoofPayload))
	reqSpoof.Header.Set("Content-Type", "application/json")
	reqSpoof.Header.Set("Authorization", "Bearer "+tokenUsrA)
	r.ServeHTTP(wSpoof, reqSpoof)
	if wSpoof.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 when Bearer token user_id mismatches payload user_id, got %d. Body: %s", wSpoof.Code, wSpoof.Body.String())
	}
}

func TestGamification_LeaderboardAndCertificateDownloadHTML(t *testing.T) {
	r, _ := setupTestRouter()
	spots := defaultIconicSpots()

	// 1. usr-rank-2 check-in 1 spot, usr-rank-1 check-in 2 spot
	for _, tc := range []struct {
		uid   string
		count int
	}{
		{"usr-rank-2", 1},
		{"usr-rank-1", 2},
	} {
		for i := 0; i < tc.count; i++ {
			b, _ := json.Marshal(CheckInRequest{
				UserID:        tc.uid,
				DestinationID: spots[i].ID,
				Latitude:      spots[i].Latitude,
				Longitude:     spots[i].Longitude,
			})
			w := httptest.NewRecorder()
			req := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(b))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Authorization", touristAuthHeader(t, tc.uid))
			r.ServeHTTP(w, req)
			if w.Code != http.StatusOK {
				t.Fatalf("Check-in failed for %s: %d %s", tc.uid, w.Code, w.Body.String())
			}
		}
	}

	// 2. GET /gamification/leaderboard mengurutkan usr-rank-1 (#1) di atas usr-rank-2 (#2)
	wLB := httptest.NewRecorder()
	r.ServeHTTP(wLB, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/leaderboard?limit=10", nil))
	if wLB.Code != http.StatusOK {
		t.Fatalf("Expected 200 on leaderboard, got %d: %s", wLB.Code, wLB.Body.String())
	}
	var respLB common.ResponseStandar
	_ = json.Unmarshal(wLB.Body.Bytes(), &respLB)
	lbList := respLB.Data.(map[string]interface{})["leaderboard"].([]interface{})
	if len(lbList) != 2 {
		t.Fatalf("Expected 2 leaderboard entries, got %d", len(lbList))
	}
	first := lbList[0].(map[string]interface{})
	if first["user_id"] != "usr-rank-1" || int(first["rank"].(float64)) != 1 || int(first["total_stamps"].(float64)) != 2 {
		t.Fatalf("Unexpected #1 leaderboard entry: %+v", first)
	}

	// 3. GET /gamification/certificate/download sebelum terbit -> 404 Not Found
	wMissing := httptest.NewRecorder()
	r.ServeHTTP(wMissing, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/certificate/download?user_id=usr-rank-1", nil))
	if wMissing.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 for unissued certificate download, got %d", wMissing.Code)
	}

	// 4. Check-in 10 spot (500 XP), lalu turunkan ambang Tier 5 ke 500 XP via Admin API sebelum klaim POST /certificate dengan payload XSS
	for _, s := range spots {
		b, _ := json.Marshal(CheckInRequest{
			UserID:        "usr-cert-html",
			DestinationID: s.ID,
			Latitude:      s.Latitude,
			Longitude:     s.Longitude,
		})
		w := httptest.NewRecorder()
		req := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(b))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", touristAuthHeader(t, "usr-cert-html"))
		r.ServeHTTP(w, req)
	}
	lvlBody, _ := json.Marshal(UpdateAdventurerLevelRequest{
		Name: "Wanderer", Title: "Level 5 – Wanderer", MinXP: 500, MaxXP: 3000,
	})
	reqLvl := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/levels/5", bytes.NewReader(lvlBody))
	reqLvl.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqLvl.Header.Set("Content-Type", "application/json")
	wLvl := httptest.NewRecorder()
	r.ServeHTTP(wLvl, reqLvl)
	if wLvl.Code != http.StatusOK {
		t.Fatalf("Expected 200 updating level 5 min_xp, got %d: %s", wLvl.Code, wLvl.Body.String())
	}
	certBody, _ := json.Marshal(CertificateRequest{
		UserID:   "usr-cert-html",
		FullName: "<script>alert(1)</script> Rancak",
	})
	wCert := httptest.NewRecorder()
	reqCert := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certBody))
	reqCert.Header.Set("Content-Type", "application/json")
	reqCert.Header.Set("Authorization", touristAuthHeader(t, "usr-cert-html"))
	r.ServeHTTP(wCert, reqCert)
	if wCert.Code != http.StatusCreated {
		t.Fatalf("Expected 201 for certificate issuance, got %d: %s", wCert.Code, wCert.Body.String())
	}

	// 5. GET /gamification/certificate/download -> 200 text/html dengan auto-escaping XSS
	wHTML := httptest.NewRecorder()
	r.ServeHTTP(wHTML, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/certificate/download?user_id=usr-cert-html", nil))
	if wHTML.Code != http.StatusOK {
		t.Fatalf("Expected 200 on certificate HTML download, got %d", wHTML.Code)
	}
	if !strings.Contains(wHTML.Header().Get("Content-Type"), "text/html") {
		t.Fatalf("Expected text/html content-type, got %s", wHTML.Header().Get("Content-Type"))
	}
	htmlBody := wHTML.Body.String()
	if strings.Contains(htmlBody, "<script>alert(1)</script>") {
		t.Fatalf("XSS payload was not escaped in certificate HTML")
	}
	if !strings.Contains(htmlBody, "&lt;script&gt;alert(1)&lt;/script&gt;") || !strings.Contains(htmlBody, "WISGO-GUB-SB") {
		t.Fatalf("Expected escaped recipient name and certificate ID in HTML")
	}
}

func TestGamificationSecurity_AdminUtamaJWT(t *testing.T) {
	r, _ := setupTestRouter()

	adminBody, _ := json.Marshal(UpdateIconicSpotsRequest{
		UpdatedBy: "usr-admin-komando-01",
		Spots: []AdminIconicSpotInput{
			{DestinationID: "dest-001", BadgeName: "Lencana Harau Komando", SortOrder: 1},
		},
	})

	header := "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9"
	claimsJSON := []byte(`{"sub":"usr-admin-komando-01","role":"admin_utama"}`)
	payloadURL := base64.RawURLEncoding.EncodeToString(claimsJSON)
	payloadStd := base64.StdEncoding.EncodeToString(claimsJSON)

	tokenWisgoSig := header + "." + payloadURL + ".wisgo_sig_komando_2026"
	tokenLegacySig := header + "." + payloadStd + ".wisgo-komando-sig-2026"
	tokenValidAdmin, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-admin-komando-01",
		"role": "admin_utama",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")

	cases := []struct {
		name       string
		token      string
		wantStatus int
	}{
		{
			name:       "signed HS256 admin_utama accepted 200",
			token:      tokenValidAdmin,
			wantStatus: http.StatusOK,
		},
		{
			name:       "unsigned .wisgo_sig_komando_2026 rejected 401",
			token:      tokenWisgoSig,
			wantStatus: http.StatusUnauthorized,
		},
		{
			name:       "unsigned legacy .wisgo-komando-sig-2026 rejected 401",
			token:      tokenLegacySig,
			wantStatus: http.StatusUnauthorized,
		},
		{
			name:       "tourist token rejected 403",
			token:      middleware.TokenTourist,
			wantStatus: http.StatusForbidden,
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			w := httptest.NewRecorder()
			req := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(adminBody))
			req.Header.Set("Content-Type", "application/json")
			req.Header.Set("Authorization", "Bearer "+tc.token)
			r.ServeHTTP(w, req)

			if w.Code != tc.wantStatus {
				t.Fatalf("expected status %d, got %d; body=%s", tc.wantStatus, w.Code, w.Body.String())
			}
		})
	}
}

func TestChallenges_StrictTargetsAndTwoStageClaimFlow(t *testing.T) {
	r, _ := setupTestRouter()

	adminUtamaHeader, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-admin-komando-01",
		"role": "admin_utama",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")

	// 0. Guest GET /gamification/challenges tanpa user_id mengembalikan 3 starter challenges aktif dengan progress 0
	wGuest := httptest.NewRecorder()
	r.ServeHTTP(wGuest, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/challenges", nil))
	if wGuest.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for guest GET /challenges, got %d; body=%s", wGuest.Code, wGuest.Body.String())
	}
	var respGuest common.ResponseStandar
	_ = json.Unmarshal(wGuest.Body.Bytes(), &respGuest)
	guestData, ok := respGuest.Data.(map[string]interface{})
	if !ok {
		t.Fatalf("Expected map data on GET /challenges, got %T", respGuest.Data)
	}
	guestChallenges, ok := guestData["challenges"].([]interface{})
	if !ok || len(guestChallenges) < 3 {
		t.Fatalf("Expected >= 3 seeded starter challenges, got %v", guestData["challenges"])
	}

	// 1. Admin mencoba membuat challenge dengan destinasi non-paspor (dest-999 / Objek Tak Ada) -> 400 Bad Request
	invalidByID, _ := json.Marshal(UpsertChallengeRequest{
		Title:                  "Tantangan Ilegal ID",
		Category:               "Alam & Geopark",
		Description:            "Mengandung destinasi di luar 10 spot paspor",
		TargetDestinationCount: 1,
		TargetDestinationIDs:   []string{"dest-999"},
		RewardTitle:            "100 XP",
		RewardType:             "Badge Khusus",
		RewardPoints:           100,
		DurationDays:           30,
	})
	wInvalidID := httptest.NewRecorder()
	reqInvalidID := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/admin/challenges", bytes.NewReader(invalidByID))
	reqInvalidID.Header.Set("Content-Type", "application/json")
	reqInvalidID.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wInvalidID, reqInvalidID)
	if wInvalidID.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for non-passport target ID dest-999, got %d; body=%s", wInvalidID.Code, wInvalidID.Body.String())
	}

	invalidByName, _ := json.Marshal(UpsertChallengeRequest{
		Title:                  "Tantangan Ilegal Nama",
		Category:               "Alam & Geopark",
		Description:            "Mengandung nama destinasi non-paspor",
		TargetDestinationCount: 1,
		TargetDestinations:     []string{"Objek Tak Ada"},
		RewardTitle:            "100 XP",
		RewardType:             "Badge Khusus",
		RewardPoints:           100,
		DurationDays:           30,
	})
	wInvalidName := httptest.NewRecorder()
	reqInvalidName := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/admin/challenges", bytes.NewReader(invalidByName))
	reqInvalidName.Header.Set("Content-Type", "application/json")
	reqInvalidName.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wInvalidName, reqInvalidName)
	if wInvalidName.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for non-passport target name, got %d; body=%s", wInvalidName.Code, wInvalidName.Body.String())
	}

	// 1b. Non-admin (tourist) ditolak 403 pada admin endpoint
	validCreateBody, _ := json.Marshal(UpsertChallengeRequest{
		Title:                  "Misi 2 Ikon Harau & Jam Gadang",
		CheckinTagline:         "Selesaikan 2 spot ikonik utama",
		Category:               "Alam & Geopark",
		Description:            "Kunjungi Lembah Harau dan Jam Gadang Bukittinggi.",
		TargetDestinationCount: 2,
		TargetDestinationIDs:   []string{"dest-001", "dest-002"},
		RewardTitle:            "250 XP + Lencana Dwi Ikon Minang",
		RewardType:             "Badge Khusus",
		RewardPoints:           250,
		DurationDays:           30,
	})
	wTourist := httptest.NewRecorder()
	reqTourist := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/admin/challenges", bytes.NewReader(validCreateBody))
	reqTourist.Header.Set("Content-Type", "application/json")
	reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	r.ServeHTTP(wTourist, reqTourist)
	if wTourist.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden for tourist creating challenge, got %d", wTourist.Code)
	}

	// 2. Admin membuat challenge valid dengan 2 spot aktif (dest-001, dest-002) -> 201 Created
	wCreate := httptest.NewRecorder()
	reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/admin/challenges", bytes.NewReader(validCreateBody))
	reqCreate.Header.Set("Content-Type", "application/json")
	reqCreate.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wCreate, reqCreate)
	if wCreate.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created for valid challenge, got %d; body=%s", wCreate.Code, wCreate.Body.String())
	}
	var respCreate common.ResponseStandar
	_ = json.Unmarshal(wCreate.Body.Bytes(), &respCreate)
	createdMap := respCreate.Data.(map[string]interface{})
	challengeID, _ := createdMap["id"].(string)
	if challengeID == "" {
		t.Fatalf("Expected non-empty created challenge id, got %+v", createdMap)
	}

	// Cek GET /gamification/challenges?user_id=usr-chl-1 menunjukkan 0/2 & DALAM_PROGRES
	wUserList0 := httptest.NewRecorder()
	r.ServeHTTP(wUserList0, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/challenges?user_id=usr-chl-1", nil))
	if wUserList0.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /challenges?user_id=usr-chl-1, got %d", wUserList0.Code)
	}
	var respList0 common.ResponseStandar
	_ = json.Unmarshal(wUserList0.Body.Bytes(), &respList0)
	list0 := respList0.Data.(map[string]interface{})["challenges"].([]interface{})
	var found0 map[string]interface{}
	for _, raw := range list0 {
		m := raw.(map[string]interface{})
		if m["id"] == challengeID {
			found0 = m
			break
		}
	}
	if found0 == nil {
		t.Fatalf("Created challenge %s not found in GET /challenges", challengeID)
	}
	if int(found0["progress_count"].(float64)) != 0 || int(found0["target_destination_count"].(float64)) != 2 || found0["claim_status"] != "DALAM_PROGRES" {
		t.Fatalf("Expected 0/2 DALAM_PROGRES for usr-chl-1, got %+v", found0)
	}

	// 3. Klaim tanpa token -> 401 Unauthorized; klaim sebelum 2/2 terpenuhi -> 400 Bad Request
	wMissingUID := httptest.NewRecorder()
	reqMissingUID := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader([]byte(`{}`)))
	reqMissingUID.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wMissingUID, reqMissingUID)
	if wMissingUID.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 Unauthorized for claim without token, got %d; body=%s", wMissingUID.Code, wMissingUID.Body.String())
	}

	claimBody, _ := json.Marshal(ClaimChallengeRequest{UserID: "usr-chl-1"})
	wEarlyClaim := httptest.NewRecorder()
	reqEarlyClaim := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqEarlyClaim.Header.Set("Content-Type", "application/json")
	reqEarlyClaim.Header.Set("Authorization", touristAuthHeader(t, "usr-chl-1"))
	r.ServeHTTP(wEarlyClaim, reqEarlyClaim)
	if wEarlyClaim.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for claiming before 2/2, got %d; body=%s", wEarlyClaim.Code, wEarlyClaim.Body.String())
	}

	// 4. Check-in GPS valid di dest-001 dan dest-002
	for _, s := range []struct {
		id  string
		lat float64
		lon float64
	}{
		{"dest-001", -0.1023, 100.6728},
		{"dest-002", -0.30519, 100.36947},
	} {
		b, _ := json.Marshal(CheckInRequest{
			UserID:        "usr-chl-1",
			DestinationID: s.id,
			Latitude:      s.lat,
			Longitude:     s.lon,
		})
		wCI := httptest.NewRecorder()
		reqCI := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(b))
		reqCI.Header.Set("Content-Type", "application/json")
		reqCI.Header.Set("Authorization", touristAuthHeader(t, "usr-chl-1"))
		r.ServeHTTP(wCI, reqCI)
		if wCI.Code != http.StatusOK {
			t.Fatalf("Failed GPS check-in at %s: %d %s", s.id, wCI.Code, wCI.Body.String())
		}
	}

	// 4a. Sebelum claim dipanggil, GET /challenges tetap berstatus DALAM_PROGRES dengan progress_count=2
	wReadyCheck := httptest.NewRecorder()
	r.ServeHTTP(wReadyCheck, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/challenges?user_id=usr-chl-1", nil))
	var respReadyCheck common.ResponseStandar
	_ = json.Unmarshal(wReadyCheck.Body.Bytes(), &respReadyCheck)
	for _, raw := range respReadyCheck.Data.(map[string]interface{})["challenges"].([]interface{}) {
		m := raw.(map[string]interface{})
		if m["id"] == challengeID {
			if int(m["progress_count"].(float64)) != 2 || m["claim_status"] != "DALAM_PROGRES" {
				t.Fatalf("Expected 2/2 still DALAM_PROGRES prior to claim, got %+v", m)
			}
		}
	}

	// 4b. Klaim dengan spoofed Bearer user_id -> 403 Forbidden
	attackerToken, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-attacker",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	wSpoof := httptest.NewRecorder()
	reqSpoof := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqSpoof.Header.Set("Content-Type", "application/json")
	reqSpoof.Header.Set("Authorization", "Bearer "+attackerToken)
	r.ServeHTTP(wSpoof, reqSpoof)
	if wSpoof.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden on spoofed Bearer user_id claim, got %d; body=%s", wSpoof.Code, wSpoof.Body.String())
	}

	// 4c. Klaim sah setelah 2/2 -> 201 Created dengan status SIAP_KLAIM
	validClaimToken, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-chl-1",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	wClaim1 := httptest.NewRecorder()
	reqClaim1 := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqClaim1.Header.Set("Content-Type", "application/json")
	reqClaim1.Header.Set("Authorization", "Bearer "+validClaimToken)
	r.ServeHTTP(wClaim1, reqClaim1)
	if wClaim1.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created on valid challenge claim, got %d; body=%s", wClaim1.Code, wClaim1.Body.String())
	}
	var respClaim1 common.ResponseStandar
	_ = json.Unmarshal(wClaim1.Body.Bytes(), &respClaim1)
	claimData1 := respClaim1.Data.(map[string]interface{})
	claimID, _ := claimData1["id"].(string)
	if claimID == "" || claimData1["status"] != "SIAP_KLAIM" {
		t.Fatalf("Expected SIAP_KLAIM claim with non-empty id, got %+v", claimData1)
	}

	// 4d. Repeat claim -> 200 OK idempotent
	wClaim2 := httptest.NewRecorder()
	reqClaim2 := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqClaim2.Header.Set("Content-Type", "application/json")
	reqClaim2.Header.Set("Authorization", "Bearer "+validClaimToken)
	r.ServeHTTP(wClaim2, reqClaim2)
	if wClaim2.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for repeat claim, got %d; body=%s", wClaim2.Code, wClaim2.Body.String())
	}
	var respClaim2 common.ResponseStandar
	_ = json.Unmarshal(wClaim2.Body.Bytes(), &respClaim2)
	claimData2 := respClaim2.Data.(map[string]interface{})
	if claimData2["id"] != claimID || claimData2["status"] != "SIAP_KLAIM" {
		t.Fatalf("Expected identical SIAP_KLAIM row on repeat claim, got %+v", claimData2)
	}

	// 5. Admin GET /gamification/admin/challenge-claims berisi baris SIAP_KLAIM
	wClaimsList := httptest.NewRecorder()
	reqClaimsList := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/admin/challenge-claims", nil)
	reqClaimsList.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wClaimsList, reqClaimsList)
	if wClaimsList.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /admin/challenge-claims, got %d; body=%s", wClaimsList.Code, wClaimsList.Body.String())
	}
	var respClaimsList common.ResponseStandar
	_ = json.Unmarshal(wClaimsList.Body.Bytes(), &respClaimsList)
	claimsArr := respClaimsList.Data.(map[string]interface{})["claims"].([]interface{})
	foundClaimInAdmin := false
	for _, raw := range claimsArr {
		m := raw.(map[string]interface{})
		if m["id"] == claimID && m["status"] == "SIAP_KLAIM" && m["challenge_id"] == challengeID {
			foundClaimInAdmin = true
			break
		}
	}
	if !foundClaimInAdmin {
		t.Fatalf("Expected claim %s with SIAP_KLAIM in /admin/challenge-claims, got %+v", claimID, claimsArr)
	}

	// 6. Admin PUT /gamification/admin/challenge-claims/:claimId/approve -> 200 HADIAH_TERKIRIM + certificate_code
	approveBody, _ := json.Marshal(ApproveClaimRequest{
		RewardNotes: "Hadiah dan sertifikat resmi diterbitkan Dispar.",
	})
	wApprove1 := httptest.NewRecorder()
	reqApprove1 := httptest.NewRequest(http.MethodPut, fmt.Sprintf("/api/v1/gamification/admin/challenge-claims/%s/approve", claimID), bytes.NewReader(approveBody))
	reqApprove1.Header.Set("Content-Type", "application/json")
	reqApprove1.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wApprove1, reqApprove1)
	if wApprove1.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on approve claim, got %d; body=%s", wApprove1.Code, wApprove1.Body.String())
	}
	var respApprove1 common.ResponseStandar
	_ = json.Unmarshal(wApprove1.Body.Bytes(), &respApprove1)
	approveData1 := respApprove1.Data.(map[string]interface{})
	certCode, _ := approveData1["certificate_code"].(string)
	if approveData1["status"] != "HADIAH_TERKIRIM" || certCode == "" {
		t.Fatalf("Expected HADIAH_TERKIRIM and non-empty certificate_code, got %+v", approveData1)
	}

	// 6b. Repeat approve -> 200 OK dengan certificate_code identik (idempoten)
	wApprove2 := httptest.NewRecorder()
	reqApprove2 := httptest.NewRequest(http.MethodPut, fmt.Sprintf("/api/v1/gamification/admin/challenge-claims/%s/approve", claimID), bytes.NewReader(approveBody))
	reqApprove2.Header.Set("Content-Type", "application/json")
	reqApprove2.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wApprove2, reqApprove2)
	if wApprove2.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on repeat approve, got %d; body=%s", wApprove2.Code, wApprove2.Body.String())
	}
	var respApprove2 common.ResponseStandar
	_ = json.Unmarshal(wApprove2.Body.Bytes(), &respApprove2)
	approveData2 := respApprove2.Data.(map[string]interface{})
	if approveData2["status"] != "HADIAH_TERKIRIM" || approveData2["certificate_code"] != certCode {
		t.Fatalf("Expected identical certificate_code %q on repeat approve, got %+v", certCode, approveData2)
	}

	// 6c. GET /gamification/challenges?user_id=usr-chl-1 merefleksikan HADIAH_TERKIRIM & certificate_code
	wUserList1 := httptest.NewRecorder()
	r.ServeHTTP(wUserList1, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/challenges?user_id=usr-chl-1", nil))
	if wUserList1.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /challenges?user_id=usr-chl-1 post-approve, got %d", wUserList1.Code)
	}
	var respList1 common.ResponseStandar
	_ = json.Unmarshal(wUserList1.Body.Bytes(), &respList1)
	list1 := respList1.Data.(map[string]interface{})["challenges"].([]interface{})
	var found1 map[string]interface{}
	for _, raw := range list1 {
		m := raw.(map[string]interface{})
		if m["id"] == challengeID {
			found1 = m
			break
		}
	}
	if found1 == nil || int(found1["progress_count"].(float64)) != 2 || found1["claim_status"] != "HADIAH_TERKIRIM" || found1["certificate_code"] != certCode {
		t.Fatalf("Expected 2/2 HADIAH_TERKIRIM with cert %q, got %+v", certCode, found1)
	}

	// 7. Admin PUT update & DELETE challenge lifecycle
	updateBody, _ := json.Marshal(UpsertChallengeRequest{
		Title:                  "Misi 2 Ikon Harau & Jam Gadang (Revisi)",
		CheckinTagline:         "Tagline diperbarui",
		Category:               "Budaya & Nagari",
		Description:            "Deskripsi diperbarui",
		TargetDestinationCount: 2,
		TargetDestinationIDs:   []string{"dest-001", "dest-002"},
		RewardTitle:            "250 XP + Sertifikat",
		RewardType:             "Sertifikat & XP",
		RewardPoints:           250,
		DurationDays:           45,
	})
	wUpdate := httptest.NewRecorder()
	reqUpdate := httptest.NewRequest(http.MethodPut, fmt.Sprintf("/api/v1/gamification/admin/challenges/%s", challengeID), bytes.NewReader(updateBody))
	reqUpdate.Header.Set("Content-Type", "application/json")
	reqUpdate.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wUpdate, reqUpdate)
	if wUpdate.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on PUT /admin/challenges/:id, got %d; body=%s", wUpdate.Code, wUpdate.Body.String())
	}

	// GET /admin/challenges harus memuat participant_count >= 1 & completed_count >= 1
	wAdminList := httptest.NewRecorder()
	reqAdminList := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/admin/challenges", nil)
	reqAdminList.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wAdminList, reqAdminList)
	if wAdminList.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /admin/challenges, got %d; body=%s", wAdminList.Code, wAdminList.Body.String())
	}
	var respAdminList common.ResponseStandar
	_ = json.Unmarshal(wAdminList.Body.Bytes(), &respAdminList)
	adminChs := respAdminList.Data.(map[string]interface{})["challenges"].([]interface{})
	var adminFound map[string]interface{}
	for _, raw := range adminChs {
		m := raw.(map[string]interface{})
		if m["id"] == challengeID {
			adminFound = m
			break
		}
	}
	if adminFound == nil || int(adminFound["participant_count"].(float64)) < 1 || int(adminFound["completed_count"].(float64)) < 1 {
		t.Fatalf("Expected updated challenge with participant_count>=1 and completed_count>=1, got %+v", adminFound)
	}

	// DELETE challenge & pastikan setelah dihapus mengembalikan 404
	wDel := httptest.NewRecorder()
	reqDel := httptest.NewRequest(http.MethodDelete, fmt.Sprintf("/api/v1/gamification/admin/challenges/%s", challengeID), nil)
	reqDel.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wDel, reqDel)
	if wDel.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on DELETE /admin/challenges/:id, got %d; body=%s", wDel.Code, wDel.Body.String())
	}

	wAfterDel := httptest.NewRecorder()
	reqAfterDel := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqAfterDel.Header.Set("Content-Type", "application/json")
	reqAfterDel.Header.Set("Authorization", "Bearer "+validClaimToken)
	r.ServeHTTP(wAfterDel, reqAfterDel)
	if wAfterDel.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 Not Found after deleting challenge, got %d", wAfterDel.Code)
	}
}

func TestGamification_LevelsProfilesAndShareTemplates(t *testing.T) {
	r, _ := setupTestRouter()

	adminUtamaHeader, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-admin-komando-01",
		"role": "admin_utama",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")

	// 1. GET /gamification/levels mengembalikan 5 level default
	wLevels0 := httptest.NewRecorder()
	r.ServeHTTP(wLevels0, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/levels", nil))
	if wLevels0.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /gamification/levels, got %d; body=%s", wLevels0.Code, wLevels0.Body.String())
	}
	var respLevels0 common.ResponseStandar
	_ = json.Unmarshal(wLevels0.Body.Bytes(), &respLevels0)
	levelsData0 := respLevels0.Data.(map[string]interface{})
	if int(levelsData0["total"].(float64)) != 5 {
		t.Fatalf("Expected 5 adventurer levels, got %v", levelsData0["total"])
	}
	levelsArr0 := levelsData0["levels"].([]interface{})
	if len(levelsArr0) != 5 {
		t.Fatalf("Expected 5 levels in array, got %d", len(levelsArr0))
	}

	// 2. PUT /gamification/admin/levels/2 dengan tourist JWT -> 403 Forbidden
	levelUpdatePayload, _ := json.Marshal(UpdateAdventurerLevelRequest{
		Title:           "Level 2 – Explorer Sumbar",
		MinTrips:        2,
		MinCheckpoints:  3,
		MinXP:           50,
		MaxXP:           700,
		PerkDescription: "Stempel Paspor Digital & Diskon Tiket Nagari 10%",
	})
	wLvlForbidden := httptest.NewRecorder()
	reqLvlForbidden := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/levels/2", bytes.NewReader(levelUpdatePayload))
	reqLvlForbidden.Header.Set("Content-Type", "application/json")
	reqLvlForbidden.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	r.ServeHTTP(wLvlForbidden, reqLvlForbidden)
	if wLvlForbidden.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden for tourist updating level, got %d; body=%s", wLvlForbidden.Code, wLvlForbidden.Body.String())
	}

	// 2b. PUT /gamification/admin/levels/2 dengan max_xp <= min_xp -> 400 Bad Request
	invalidRangePayload, _ := json.Marshal(UpdateAdventurerLevelRequest{
		Title:           "Invalid Explorer",
		MinTrips:        2,
		MinCheckpoints:  3,
		MinXP:           500,
		MaxXP:           500,
		PerkDescription: "Invalid range",
	})
	wLvlBadRange := httptest.NewRecorder()
	reqLvlBadRange := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/levels/2", bytes.NewReader(invalidRangePayload))
	reqLvlBadRange.Header.Set("Content-Type", "application/json")
	reqLvlBadRange.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wLvlBadRange, reqLvlBadRange)
	if wLvlBadRange.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for max_xp <= min_xp, got %d; body=%s", wLvlBadRange.Code, wLvlBadRange.Body.String())
	}

	// 2c. PUT /gamification/admin/levels/6 (out of 1..5) -> 400 Bad Request
	wLvlOutRange := httptest.NewRecorder()
	reqLvlOutRange := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/levels/6", bytes.NewReader(levelUpdatePayload))
	reqLvlOutRange.Header.Set("Content-Type", "application/json")
	reqLvlOutRange.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wLvlOutRange, reqLvlOutRange)
	if wLvlOutRange.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for level 6, got %d; body=%s", wLvlOutRange.Code, wLvlOutRange.Body.String())
	}

	// 2d. PUT /gamification/admin/levels/2 dengan admin_utama JWT -> 200 OK
	wLvlOK := httptest.NewRecorder()
	reqLvlOK := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/levels/2", bytes.NewReader(levelUpdatePayload))
	reqLvlOK.Header.Set("Content-Type", "application/json")
	reqLvlOK.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wLvlOK, reqLvlOK)
	if wLvlOK.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK updating level 2, got %d; body=%s", wLvlOK.Code, wLvlOK.Body.String())
	}
	var respLvlOK common.ResponseStandar
	_ = json.Unmarshal(wLvlOK.Body.Bytes(), &respLvlOK)
	lvl2Data := respLvlOK.Data.(map[string]interface{})
	if int(lvl2Data["min_xp"].(float64)) != 50 || lvl2Data["perk_description"] != "Stempel Paspor Digital & Diskon Tiket Nagari 10%" {
		t.Fatalf("Unexpected updated level 2 payload: %+v", lvl2Data)
	}

	// 3. User check-in di 1 spot (50 XP) -> GET /gamification/passport mencerminkan total_xp=50, current_level=2, level_name="Explorer", plus levels array
	userID := "usr-tab234-01"
	ciBody, _ := json.Marshal(CheckInRequest{
		UserID:        userID,
		DestinationID: "dest-001",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	})
	wCI := httptest.NewRecorder()
	reqCI := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(ciBody))
	reqCI.Header.Set("Content-Type", "application/json")
	reqCI.Header.Set("Authorization", touristAuthHeader(t, userID))
	r.ServeHTTP(wCI, reqCI)
	if wCI.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for check-in, got %d; body=%s", wCI.Code, wCI.Body.String())
	}

	wPass1 := httptest.NewRecorder()
	r.ServeHTTP(wPass1, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id="+userID, nil))
	if wPass1.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /passport, got %d; body=%s", wPass1.Code, wPass1.Body.String())
	}
	var respPass1 common.ResponseStandar
	_ = json.Unmarshal(wPass1.Body.Bytes(), &respPass1)
	pass1 := respPass1.Data.(map[string]interface{})
	if int(pass1["total_xp"].(float64)) != 50 || int(pass1["total_points"].(float64)) != 100 ||
		int(pass1["current_level"].(float64)) != 2 || pass1["level_name"] != "Explorer" {
		t.Fatalf("Expected 50 XP, 100 points, level 2 Explorer using dynamic threshold, got %+v", pass1)
	}
	if lvls, ok := pass1["levels"].([]interface{}); !ok || len(lvls) != 5 {
		t.Fatalf("Expected 5 dynamic levels embedded in passport response, got %v", pass1["levels"])
	}

	// 4. Admin POST /gamification/admin/profiles/:userId/verify-xp -> 201 Created; GET /passport reflects total_xp=170 (manual_bonus_xp=120)
	badVerifyBody, _ := json.Marshal(VerifyUserXPRequest{
		DestinationName: "Test Invalid XP",
		XPDelta:         0,
	})
	wVerifyBad := httptest.NewRecorder()
	reqVerifyBad := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/admin/profiles/%s/verify-xp", userID), bytes.NewReader(badVerifyBody))
	reqVerifyBad.Header.Set("Content-Type", "application/json")
	reqVerifyBad.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wVerifyBad, reqVerifyBad)
	if wVerifyBad.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for xp_delta=0, got %d; body=%s", wVerifyBad.Code, wVerifyBad.Body.String())
	}

	verifyBody, _ := json.Marshal(VerifyUserXPRequest{
		DestinationID:   "dest-002",
		DestinationName: "Jam Gadang Bukittinggi",
		XPDelta:         120,
		BadgeTitle:      "Bonus Jejak Manual Admin",
		Notes:           "Verifikasi bukti kunjungan manual via WhatsApp Dispar",
	})
	wVerifyForbidden := httptest.NewRecorder()
	reqVerifyForbidden := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/admin/profiles/%s/verify-xp", userID), bytes.NewReader(verifyBody))
	reqVerifyForbidden.Header.Set("Content-Type", "application/json")
	reqVerifyForbidden.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	r.ServeHTTP(wVerifyForbidden, reqVerifyForbidden)
	if wVerifyForbidden.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden for tourist verify-xp, got %d", wVerifyForbidden.Code)
	}

	wVerifyOK := httptest.NewRecorder()
	reqVerifyOK := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/admin/profiles/%s/verify-xp", userID), bytes.NewReader(verifyBody))
	reqVerifyOK.Header.Set("Content-Type", "application/json")
	reqVerifyOK.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wVerifyOK, reqVerifyOK)
	if wVerifyOK.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created for verify-xp, got %d; body=%s", wVerifyOK.Code, wVerifyOK.Body.String())
	}
	var respVerifyOK common.ResponseStandar
	_ = json.Unmarshal(wVerifyOK.Body.Bytes(), &respVerifyOK)
	verifyProfile := respVerifyOK.Data.(map[string]interface{})
	if verifyProfile["user_id"] != userID || int(verifyProfile["total_xp"].(float64)) != 170 {
		t.Fatalf("Expected updated profile total_xp=170 for %s, got %+v", userID, verifyProfile)
	}

	wPass2 := httptest.NewRecorder()
	r.ServeHTTP(wPass2, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id="+userID, nil))
	if wPass2.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /passport after verify-xp, got %d", wPass2.Code)
	}
	var respPass2 common.ResponseStandar
	_ = json.Unmarshal(wPass2.Body.Bytes(), &respPass2)
	pass2 := respPass2.Data.(map[string]interface{})
	if int(pass2["total_xp"].(float64)) != 170 || int(pass2["manual_bonus_xp"].(float64)) != 120 {
		t.Fatalf("Expected total_xp=170 and manual_bonus_xp=120, got %+v", pass2)
	}

	// 4b. GET /gamification/admin/profiles memuat user beserta experience_history (ADMIN_VERIFY & GPS_CHECKIN)
	wProfiles := httptest.NewRecorder()
	reqProfiles := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/admin/profiles", nil)
	reqProfiles.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wProfiles, reqProfiles)
	if wProfiles.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /admin/profiles, got %d; body=%s", wProfiles.Code, wProfiles.Body.String())
	}
	var respProfiles common.ResponseStandar
	_ = json.Unmarshal(wProfiles.Body.Bytes(), &respProfiles)
	profilesData := respProfiles.Data.(map[string]interface{})
	profilesArr := profilesData["profiles"].([]interface{})
	var foundUserProfile map[string]interface{}
	for _, raw := range profilesArr {
		p := raw.(map[string]interface{})
		if p["user_id"] == userID {
			foundUserProfile = p
			break
		}
	}
	if foundUserProfile == nil {
		t.Fatalf("Expected user %s in GET /admin/profiles, got %+v", userID, profilesArr)
	}
	historyArr, ok := foundUserProfile["experience_history"].([]interface{})
	if !ok || len(historyArr) < 2 {
		t.Fatalf("Expected >= 2 experience_history items, got %v", foundUserProfile["experience_history"])
	}
	hasAdminVerify := false
	for _, raw := range historyArr {
		h := raw.(map[string]interface{})
		if h["source"] == "ADMIN_VERIFY" && int(h["xp_earned"].(float64)) == 120 && h["status"] == "verified" {
			hasAdminVerify = true
		}
	}
	if !hasAdminVerify {
		t.Fatalf("Expected ADMIN_VERIFY history item with 120 XP, got %+v", historyArr)
	}

	// 5. GET /gamification/share-templates mengembalikan 2 templates; PUT update watermark & QR URL; validasi error -> 400/404
	wTpl0 := httptest.NewRecorder()
	r.ServeHTTP(wTpl0, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/share-templates", nil))
	if wTpl0.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET /share-templates, got %d; body=%s", wTpl0.Code, wTpl0.Body.String())
	}
	var respTpl0 common.ResponseStandar
	_ = json.Unmarshal(wTpl0.Body.Bytes(), &respTpl0)
	tplData0 := respTpl0.Data.(map[string]interface{})
	if int(tplData0["total"].(float64)) != 2 {
		t.Fatalf("Expected 2 share templates, got %v", tplData0["total"])
	}

	badTplPayload, _ := json.Marshal(UpdateShareTemplateRequest{
		WatermarkText: "Dijelajahi bersama WISGO v2",
		QRDownloadURL: "ftp://invalid-url",
	})
	wTplBad := httptest.NewRecorder()
	reqTplBad := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/share-templates/tpl-transparent", bytes.NewReader(badTplPayload))
	reqTplBad.Header.Set("Content-Type", "application/json")
	reqTplBad.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wTplBad, reqTplBad)
	if wTplBad.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for non-http(s) qr_download_url, got %d; body=%s", wTplBad.Code, wTplBad.Body.String())
	}

	validTplPayload, _ := json.Marshal(UpdateShareTemplateRequest{
		WatermarkText: "Pesona Ranah Minang • WISGO 2026",
		QRDownloadURL: "https://wisgo.sumbarprov.go.id/app?ref=sticker",
	})
	wTplMissing := httptest.NewRecorder()
	reqTplMissing := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/share-templates/tpl-does-not-exist", bytes.NewReader(validTplPayload))
	reqTplMissing.Header.Set("Content-Type", "application/json")
	reqTplMissing.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wTplMissing, reqTplMissing)
	if wTplMissing.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 Not Found for unknown template ID, got %d; body=%s", wTplMissing.Code, wTplMissing.Body.String())
	}

	wTplOK := httptest.NewRecorder()
	reqTplOK := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/share-templates/tpl-transparent", bytes.NewReader(validTplPayload))
	reqTplOK.Header.Set("Content-Type", "application/json")
	reqTplOK.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wTplOK, reqTplOK)
	if wTplOK.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK updating share template, got %d; body=%s", wTplOK.Code, wTplOK.Body.String())
	}
	var respTplOK common.ResponseStandar
	_ = json.Unmarshal(wTplOK.Body.Bytes(), &respTplOK)
	tplUpdated := respTplOK.Data.(map[string]interface{})
	if tplUpdated["watermark_text"] != "Pesona Ranah Minang • WISGO 2026" ||
		!strings.Contains(tplUpdated["qr_image_url"].(string), "https://api.qrserver.com/v1/create-qr-code/?size=250x250&data=") {
		t.Fatalf("Unexpected updated share template: %+v", tplUpdated)
	}

	// Subsequent GET reflects updated watermark
	wTpl1 := httptest.NewRecorder()
	r.ServeHTTP(wTpl1, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/share-templates", nil))
	if wTpl1.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on subsequent GET /share-templates, got %d", wTpl1.Code)
	}
	var respTpl1 common.ResponseStandar
	_ = json.Unmarshal(wTpl1.Body.Bytes(), &respTpl1)
	tplList1 := respTpl1.Data.(map[string]interface{})["templates"].([]interface{})
	foundUpdated := false
	for _, raw := range tplList1 {
		m := raw.(map[string]interface{})
		if m["id"] == "tpl-transparent" && m["watermark_text"] == "Pesona Ranah Minang • WISGO 2026" {
			foundUpdated = true
			break
		}
	}
	if !foundUpdated {
		t.Fatalf("Expected updated watermark in subsequent GET /share-templates, got %+v", tplList1)
	}

	// 6. Approved challenge reward XP mengalir ke GET /passport (approved_challenge_xp) & GET /admin/profiles (CHALLENGE_REWARD), hanya setelah HADIAH_TERKIRIM
	// User check-in 2 spot lagi (dest-002, dest-013) untuk menuntaskan chl-luhak-nan-tuo (dest-002, dest-003, dest-013)
	for _, s := range []struct {
		id  string
		lat float64
		lon float64
	}{
		{"dest-002", -0.30519, 100.36947},
		{"dest-003", -0.47126, 100.62142},
		{"dest-013", -0.4578, 100.4936},
	} {
		b, _ := json.Marshal(CheckInRequest{
			UserID:        userID,
			DestinationID: s.id,
			Latitude:      s.lat,
			Longitude:     s.lon,
		})
		wExtra := httptest.NewRecorder()
		reqExtra := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(b))
		reqExtra.Header.Set("Content-Type", "application/json")
		reqExtra.Header.Set("Authorization", touristAuthHeader(t, userID))
		r.ServeHTTP(wExtra, reqExtra)
		if wExtra.Code != http.StatusOK {
			t.Fatalf("Failed extra checkin at %s: %d %s", s.id, wExtra.Code, wExtra.Body.String())
		}
	}

	claimReq, _ := json.Marshal(ClaimChallengeRequest{UserID: userID})
	wClaim := httptest.NewRecorder()
	reqClaim := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/challenges/chl-luhak-nan-tuo/claim", bytes.NewReader(claimReq))
	reqClaim.Header.Set("Content-Type", "application/json")
	reqClaim.Header.Set("Authorization", touristAuthHeader(t, userID))
	r.ServeHTTP(wClaim, reqClaim)
	if wClaim.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created claiming chl-luhak-nan-tuo, got %d; body=%s", wClaim.Code, wClaim.Body.String())
	}
	var respClaim common.ResponseStandar
	_ = json.Unmarshal(wClaim.Body.Bytes(), &respClaim)
	claimID := respClaim.Data.(map[string]interface{})["id"].(string)

	// Sebelum approve: approved_challenge_xp masih 0, total_xp = 4*50 + 120 = 320
	wPassPreApprove := httptest.NewRecorder()
	r.ServeHTTP(wPassPreApprove, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id="+userID, nil))
	var respPre common.ResponseStandar
	_ = json.Unmarshal(wPassPreApprove.Body.Bytes(), &respPre)
	preData := respPre.Data.(map[string]interface{})
	if int(preData["approved_challenge_xp"].(float64)) != 0 || int(preData["total_xp"].(float64)) != 320 {
		t.Fatalf("Expected approved_challenge_xp=0 and total_xp=320 prior to approve, got %+v", preData)
	}

	// Approve claim -> +300 XP dari chl-luhak-nan-tuo -> total_xp = 620, total_points = 4*100 + 300 = 700
	approveBody, _ := json.Marshal(ApproveClaimRequest{RewardNotes: "Voucher Tenun diterbitkan"})
	wApprove := httptest.NewRecorder()
	reqApprove := httptest.NewRequest(http.MethodPut, fmt.Sprintf("/api/v1/gamification/admin/challenge-claims/%s/approve", claimID), bytes.NewReader(approveBody))
	reqApprove.Header.Set("Content-Type", "application/json")
	reqApprove.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wApprove, reqApprove)
	if wApprove.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK approving claim, got %d; body=%s", wApprove.Code, wApprove.Body.String())
	}

	wPassPostApprove := httptest.NewRecorder()
	r.ServeHTTP(wPassPostApprove, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id="+userID, nil))
	var respPost common.ResponseStandar
	_ = json.Unmarshal(wPassPostApprove.Body.Bytes(), &respPost)
	postData := respPost.Data.(map[string]interface{})
	if int(postData["approved_challenge_xp"].(float64)) != 300 ||
		int(postData["total_xp"].(float64)) != 620 ||
		int(postData["total_points"].(float64)) != 700 {
		t.Fatalf("Expected approved_challenge_xp=300, total_xp=620, total_points=700, got %+v", postData)
	}

	// Verify GET /admin/profiles has CHALLENGE_REWARD history item & tourist RBAC returns 403
	wProfilesForbidden := httptest.NewRecorder()
	reqProfilesForbidden := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/admin/profiles", nil)
	reqProfilesForbidden.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	r.ServeHTTP(wProfilesForbidden, reqProfilesForbidden)
	if wProfilesForbidden.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden for tourist GET /admin/profiles, got %d", wProfilesForbidden.Code)
	}

	wProfilesPost := httptest.NewRecorder()
	reqProfilesPost := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/admin/profiles", nil)
	reqProfilesPost.Header.Set("Authorization", "Bearer "+adminUtamaHeader)
	r.ServeHTTP(wProfilesPost, reqProfilesPost)
	var respProfilesPost common.ResponseStandar
	_ = json.Unmarshal(wProfilesPost.Body.Bytes(), &respProfilesPost)
	hasChallengeReward := false
	for _, raw := range respProfilesPost.Data.(map[string]interface{})["profiles"].([]interface{}) {
		p := raw.(map[string]interface{})
		if p["user_id"] == userID {
			if int(p["total_xp"].(float64)) != 620 {
				t.Fatalf("Expected total_xp=620 in admin profiles, got %v", p["total_xp"])
			}
			for _, hRaw := range p["experience_history"].([]interface{}) {
				h := hRaw.(map[string]interface{})
				if h["source"] == "CHALLENGE_REWARD" && int(h["xp_earned"].(float64)) == 300 {
					hasChallengeReward = true
				}
			}
		}
	}
	if !hasChallengeReward {
		t.Fatalf("Expected CHALLENGE_REWARD item with 300 XP in admin profiles")
	}
}

func TestShareTemplatesMigration_IdempotentAfter000009(t *testing.T) {
	migrationBytes, err := os.ReadFile(filepath.Join("..", "..", "..", "migrations", "000012_challenges_system.sql"))
	if err != nil {
		t.Fatalf("Failed to read 000012_challenges_system.sql: %v", err)
	}
	migrationSQL := string(migrationBytes)

	requiredCols := []string{
		"template_name",
		"watermark_text",
		"qr_download_url",
		"background_banner_url",
		"badge_placeholder_text",
		"preview_mode",
		"updated_at",
	}

	for name, sqlText := range map[string]string{
		"000012_challenges_system.sql": migrationSQL,
		"shareTemplatesEnsureDDL":      shareTemplatesEnsureDDL,
	} {
		insertIdx := strings.Index(sqlText, "INSERT INTO posting_share_templates")
		if insertIdx == -1 {
			t.Fatalf("%s missing INSERT INTO posting_share_templates", name)
		}
		preInsertSQL := sqlText[:insertIdx]
		for _, col := range requiredCols {
			if !strings.Contains(preInsertSQL, "ADD COLUMN IF NOT EXISTS "+col) {
				t.Fatalf("%s missing ALTER TABLE ... ADD COLUMN IF NOT EXISTS %s before seed INSERT", name, col)
			}
		}
	}
}

func TestGetGamificationTrips(t *testing.T) {
	r, _ := setupTestRouter()

	tokenUserA, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-trips-a",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")

	// 1. User baru belum pernah check-in -> trips kosong, summary level 1, xp 0
	wEmpty := httptest.NewRecorder()
	reqEmpty := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/trips?user_id=usr-trips-a", nil)
	reqEmpty.Header.Set("Authorization", "Bearer "+tokenUserA)
	r.ServeHTTP(wEmpty, reqEmpty)

	if wEmpty.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for new user trips, got %d: %s", wEmpty.Code, wEmpty.Body.String())
	}
	var emptyResp struct {
		Status string                    `json:"status"`
		Data   GamificationTripsResponse `json:"data"`
	}
	if err := json.Unmarshal(wEmpty.Body.Bytes(), &emptyResp); err != nil {
		t.Fatalf("failed to parse trips response: %v", err)
	}
	if len(emptyResp.Data.Trips) != 0 || emptyResp.Data.Summary.VisitedCount != 0 || emptyResp.Data.Summary.TotalXP != 0 {
		t.Fatalf("expected 0 trips for new user, got %+v", emptyResp.Data)
	}

	// 2. Lakukan Check-In GPS valid di dest-001 (Lembah Harau)
	checkInBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-trips-a",
		DestinationID: "dest-001",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	})
	wCheck := httptest.NewRecorder()
	reqCheck := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(checkInBody))
	reqCheck.Header.Set("Content-Type", "application/json")
	reqCheck.Header.Set("Authorization", "Bearer "+tokenUserA)
	r.ServeHTTP(wCheck, reqCheck)
	if wCheck.Code != http.StatusOK && wCheck.Code != http.StatusCreated {
		t.Fatalf("expected checkin success, got %d: %s", wCheck.Code, wCheck.Body.String())
	}

	// 3. Panggil ulang GET /gamification/trips -> dest-001 otomatis muncul dengan XP & summary akurat
	wPopulated := httptest.NewRecorder()
	reqPopulated := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/trips", nil)
	reqPopulated.Header.Set("Authorization", "Bearer "+tokenUserA)
	r.ServeHTTP(wPopulated, reqPopulated)

	if wPopulated.Code != http.StatusOK {
		t.Fatalf("expected 200 OK after checkin, got %d: %s", wPopulated.Code, wPopulated.Body.String())
	}
	var popResp struct {
		Status string                    `json:"status"`
		Data   GamificationTripsResponse `json:"data"`
	}
	if err := json.Unmarshal(wPopulated.Body.Bytes(), &popResp); err != nil {
		t.Fatalf("failed to parse populated trips response: %v", err)
	}
	if len(popResp.Data.Trips) != 1 || popResp.Data.Trips[0].DestinationID != "dest-001" {
		t.Fatalf("expected 1 trip for dest-001, got %+v", popResp.Data.Trips)
	}
	if popResp.Data.Summary.VisitedCount != 1 || popResp.Data.Summary.TotalXP != CheckInXPBonus {
		t.Fatalf("unexpected summary after checkin: %+v", popResp.Data.Summary)
	}

	// 4. Anti-IDOR: tokenUserA mencoba meminta user_id milik akun lain -> wajib ditolak 403 Forbidden
	wIDOR := httptest.NewRecorder()
	reqIDOR := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/trips?user_id=usr-other-999", nil)
	reqIDOR.Header.Set("Authorization", "Bearer "+tokenUserA)
	r.ServeHTTP(wIDOR, reqIDOR)
	if wIDOR.Code != http.StatusForbidden {
		t.Fatalf("expected 403 Forbidden on IDOR attempt, got %d: %s", wIDOR.Code, wIDOR.Body.String())
	}
}

func TestXPDynamic_PerSpotRewardDuplicateAndTripsSnapshot(t *testing.T) {
	r, _ := setupTestRouter()

	// 0. Validasi: xp_reward <= 0 wajib ditolak 400 Bad Request
	invalidXP := []byte(`{
		"updated_by": "admin-dispar",
		"spots": [
			{"destination_id": "dest-001", "badge_name": "Lencana Harau", "sort_order": 1, "xp_reward": 0}
		]
	}`)
	reqInvalid := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(invalidXP))
	reqInvalid.Header.Set("Content-Type", "application/json")
	reqInvalid.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wInvalid := httptest.NewRecorder()
	r.ServeHTTP(wInvalid, reqInvalid)
	if wInvalid.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for xp_reward=0, got %d: %s", wInvalid.Code, wInvalid.Body.String())
	}

	// 1. Admin mengatur 2 titik ikonik dengan xp_reward berbeda: dest-001 (default 50) & dest-002 (120)
	putPayload := []byte(`{
		"updated_by": "admin-dispar",
		"spots": [
			{"destination_id": "dest-001", "badge_name": "Lencana Harau", "sort_order": 1},
			{"destination_id": "dest-002", "badge_name": "Lencana Jam Gadang", "sort_order": 2, "xp_reward": 120}
		]
	}`)
	reqPut := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(putPayload))
	reqPut.Header.Set("Content-Type", "application/json")
	reqPut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wPut := httptest.NewRecorder()
	r.ServeHTTP(wPut, reqPut)
	if wPut.Code != http.StatusOK {
		t.Fatalf("PUT /admin/iconic-spots gagal: %d %s", wPut.Code, wPut.Body.String())
	}

	// 2. GET /spots mengembalikan xp_reward 50 dan 120
	wSpots := httptest.NewRecorder()
	r.ServeHTTP(wSpots, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/spots", nil))
	var respSpots common.ResponseStandar
	_ = json.Unmarshal(wSpots.Body.Bytes(), &respSpots)
	spotXP := map[string]int{}
	for _, raw := range respSpots.Data.(map[string]interface{})["spots"].([]interface{}) {
		m := raw.(map[string]interface{})
		spotXP[m["id"].(string)] = int(m["xp_reward"].(float64))
	}
	if spotXP["dest-001"] != 50 || spotXP["dest-002"] != 120 {
		t.Fatalf("expected GET /spots xp_reward dest-001=50, dest-002=120; got %+v", spotXP)
	}

	doCheckIn := func(uid, destID string, lat, lon float64) map[string]interface{} {
		body, _ := json.Marshal(CheckInRequest{
			UserID:        uid,
			DestinationID: destID,
			Latitude:      lat,
			Longitude:     lon,
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", touristAuthHeader(t, uid))
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("check-in %s/%s gagal: %d %s", uid, destID, w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		return resp.Data.(map[string]interface{})
	}

	// 3. Check-in masing-masing memberi XP sesuai titik (50 & 120), points tetap flat 100
	c1 := doCheckIn("usr-dyn-01", "dest-001", -0.1023, 100.6728)
	c2 := doCheckIn("usr-dyn-01", "dest-002", -0.30519, 100.36947)
	if int(c1["xp_earned"].(float64)) != 50 || int(c1["points_earned"].(float64)) != 100 {
		t.Fatalf("dest-001 expected 50 XP & 100 pts, got %+v", c1)
	}
	if int(c2["xp_earned"].(float64)) != 120 || int(c2["points_earned"].(float64)) != 100 {
		t.Fatalf("dest-002 expected 120 XP & 100 pts, got %+v", c2)
	}

	// 4. Check-in duplikat di dest-002: 0 XP, 0 points, snapshot tidak berubah
	cDup := doCheckIn("usr-dyn-01", "dest-002", -0.30519, 100.36947)
	if cDup["already_checked_in"].(bool) != true || int(cDup["xp_earned"].(float64)) != 0 || int(cDup["points_earned"].(float64)) != 0 {
		t.Fatalf("expected duplicate check-in 0 XP & 0 pts, got %+v", cDup)
	}

	// 5. Total XP Paspor Digital = 50 + 120 = 170; Total Points = 200
	wPass := httptest.NewRecorder()
	r.ServeHTTP(wPass, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id=usr-dyn-01", nil))
	var respPass common.ResponseStandar
	_ = json.Unmarshal(wPass.Body.Bytes(), &respPass)
	passData := respPass.Data.(map[string]interface{})
	if int(passData["total_xp"].(float64)) != 170 || int(passData["total_points"].(float64)) != 200 {
		t.Fatalf("expected total_xp=170, total_points=200; got xp=%v pts=%v", passData["total_xp"], passData["total_points"])
	}

	// 6. GetUserTrips menampilkan XP snapshot per check-in (50 & 120)
	wTrips := httptest.NewRecorder()
	r.ServeHTTP(wTrips, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/trips?user_id=usr-dyn-01", nil))
	var respTrips common.ResponseStandar
	_ = json.Unmarshal(wTrips.Body.Bytes(), &respTrips)
	tripXP := map[string]int{}
	for _, raw := range respTrips.Data.(map[string]interface{})["trips"].([]interface{}) {
		m := raw.(map[string]interface{})
		tripXP[m["destination_id"].(string)] = int(m["xp_earned"].(float64))
	}
	if tripXP["dest-001"] != 50 || tripXP["dest-002"] != 120 {
		t.Fatalf("expected trips snapshot dest-001=50, dest-002=120; got %+v", tripXP)
	}

	// 7. Admin mengubah xp_reward dest-002 dari 120 -> 250
	updatePayload := []byte(`{
		"updated_by": "admin-dispar",
		"spots": [
			{"destination_id": "dest-001", "badge_name": "Lencana Harau", "sort_order": 1, "xp_reward": 50},
			{"destination_id": "dest-002", "badge_name": "Lencana Jam Gadang", "sort_order": 2, "xp_reward": 250}
		]
	}`)
	reqUpd := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(updatePayload))
	reqUpd.Header.Set("Content-Type", "application/json")
	reqUpd.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wUpd := httptest.NewRecorder()
	r.ServeHTTP(wUpd, reqUpd)
	if wUpd.Code != http.StatusOK {
		t.Fatalf("PUT update xp_reward gagal: %d %s", wUpd.Code, wUpd.Body.String())
	}

	// 8. Total XP, Trips, dan Profil Admin untuk user lama TETAP 170 & snapshot 120 (tidak berubah!)
	wPassOld := httptest.NewRecorder()
	r.ServeHTTP(wPassOld, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/passport?user_id=usr-dyn-01", nil))
	var respPassOld common.ResponseStandar
	_ = json.Unmarshal(wPassOld.Body.Bytes(), &respPassOld)
	passOldData := respPassOld.Data.(map[string]interface{})
	if int(passOldData["total_xp"].(float64)) != 170 {
		t.Fatalf("user lama total_xp tidak boleh berubah setelah admin ubah xp_reward, got %v",
			passOldData["total_xp"])
	}
	// Spot completed di GET /passport menyertakan xp_earned snapshot (120) walau xp_reward live sudah 250
	for _, raw := range passOldData["spots"].([]interface{}) {
		m := raw.(map[string]interface{})
		if m["id"] == "dest-002" {
			if int(m["xp_reward"].(float64)) != 250 || int(m["xp_earned"].(float64)) != 120 {
				t.Fatalf("dest-002 di /passport harus xp_reward=250 & xp_earned snapshot=120, got %+v", m)
			}
		}
	}

	// 8b. Client lama (tanpa field xp_reward) mengubah badge_name -> xp_reward custom dest-002 (250) TIDAK boleh ter-reset ke 50
	legacyPutPayload := []byte(`{
		"updated_by": "web-admin-legacy",
		"spots": [
			{"destination_id": "dest-001", "badge_name": "Lencana Harau Edited", "sort_order": 1},
			{"destination_id": "dest-002", "badge_name": "Lencana Jam Gadang", "sort_order": 2}
		]
	}`)
	reqLegacyPut := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(legacyPutPayload))
	reqLegacyPut.Header.Set("Content-Type", "application/json")
	reqLegacyPut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wLegacyPut := httptest.NewRecorder()
	r.ServeHTTP(wLegacyPut, reqLegacyPut)
	if wLegacyPut.Code != http.StatusOK {
		t.Fatalf("PUT legacy client gagal: %d %s", wLegacyPut.Code, wLegacyPut.Body.String())
	}
	wSpotsAfterLegacy := httptest.NewRecorder()
	r.ServeHTTP(wSpotsAfterLegacy, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/spots", nil))
	var respSpotsAfterLegacy common.ResponseStandar
	_ = json.Unmarshal(wSpotsAfterLegacy.Body.Bytes(), &respSpotsAfterLegacy)
	for _, raw := range respSpotsAfterLegacy.Data.(map[string]interface{})["spots"].([]interface{}) {
		m := raw.(map[string]interface{})
		if m["id"] == "dest-002" && int(m["xp_reward"].(float64)) != 250 {
			t.Fatalf("dest-002 xp_reward tidak boleh ter-reset saat client lama omit xp_reward, got %v", m["xp_reward"])
		}
	}

	wTripsOld := httptest.NewRecorder()
	r.ServeHTTP(wTripsOld, httptest.NewRequest(http.MethodGet, "/api/v1/gamification/trips?user_id=usr-dyn-01", nil))
	var respTripsOld common.ResponseStandar
	_ = json.Unmarshal(wTripsOld.Body.Bytes(), &respTripsOld)
	for _, raw := range respTripsOld.Data.(map[string]interface{})["trips"].([]interface{}) {
		m := raw.(map[string]interface{})
		if m["destination_id"] == "dest-002" && int(m["xp_earned"].(float64)) != 120 {
			t.Fatalf("riwayat user lama dest-002 harus tetap 120 XP, got %v", m["xp_earned"])
		}
	}

	wProf := httptest.NewRecorder()
	reqProf := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/admin/profiles", nil)
	reqProf.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wProf, reqProf)
	var respProf common.ResponseStandar
	_ = json.Unmarshal(wProf.Body.Bytes(), &respProf)
	foundOldProfile := false
	for _, raw := range respProf.Data.(map[string]interface{})["profiles"].([]interface{}) {
		p := raw.(map[string]interface{})
		if p["user_id"] == "usr-dyn-01" {
			foundOldProfile = true
			if int(p["total_xp"].(float64)) != 170 {
				t.Fatalf("admin profile total_xp user lama harus tetap 170, got %v", p["total_xp"])
			}
			for _, hRaw := range p["experience_history"].([]interface{}) {
				h := hRaw.(map[string]interface{})
				if h["destination_id"] == "dest-002" && int(h["xp_earned"].(float64)) != 120 {
					t.Fatalf("admin profile history dest-002 harus tetap 120 XP, got %v", h["xp_earned"])
				}
			}
		}
	}
	if !foundOldProfile {
		t.Fatalf("profil usr-dyn-01 tidak ditemukan di GET /admin/profiles")
	}

	// 9. User baru check-in di dest-002 mendapat nilai baru 250 XP
	cNewUser := doCheckIn("usr-dyn-02", "dest-002", -0.30519, 100.36947)
	if int(cNewUser["xp_earned"].(float64)) != 250 {
		t.Fatalf("user baru di dest-002 harus mendapat 250 XP, got %v", cNewUser["xp_earned"])
	}
}

func TestXPDynamic_LegacyZeroSnapshotAndTotalWithExtras(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := NewRepository().(*inMemoryRepository)
	svc := NewService(repo)
	handler := NewHandler(svc)
	r := gin.New()
	handler.RegisterRoutes(r.Group("/api/v1"))

	// Simulasi baris stemp_visit lama yang belum punya xp_earned (nilai 0)
	repo.mu.Lock()
	repo.passports["usr-legacy-01"] = map[string]PassportStamp{
		"dest-001": {CheckedInAt: time.Now().UTC().Add(-2 * time.Hour), XPEarned: 0},
	}
	repo.mu.Unlock()

	// Admin atur dest-002 = 120 XP lalu user check-in dest-002
	xp120 := 120
	if _, err := svc.UpdateIconicSpots(UpdateIconicSpotsRequest{
		UpdatedBy: "admin",
		Spots: []AdminIconicSpotInput{
			{DestinationID: "dest-001", SortOrder: 1},
			{DestinationID: "dest-002", SortOrder: 2, XPReward: &xp120},
		},
	}); err != nil {
		t.Fatalf("UpdateIconicSpots gagal: %v", err)
	}
	if _, err := svc.ValidateGPSCheckIn(CheckInRequest{
		UserID:        "usr-legacy-01",
		DestinationID: "dest-002",
		Latitude:      -0.30519,
		Longitude:     100.36947,
	}); err != nil {
		t.Fatalf("check-in dest-002 gagal: %v", err)
	}

	// Tambah manual XP admin +75
	if _, err := svc.VerifyUserXP("usr-legacy-01", "admin", VerifyUserXPRequest{
		DestinationName: "Bonus Kurasi Lapangan",
		XPDelta:         75,
	}); err != nil {
		t.Fatalf("VerifyUserXP gagal: %v", err)
	}

	// Total XP = 50 (legacy dest-001) + 120 (snapshot dest-002) + 75 (manual) = 245
	pass, err := svc.GetDigitalPassport("usr-legacy-01")
	if err != nil {
		t.Fatalf("GetDigitalPassport gagal: %v", err)
	}
	if pass.TotalXP != 245 {
		t.Fatalf("expected total_xp=245 (50 legacy + 120 snapshot + 75 manual), got %d", pass.TotalXP)
	}

	// GetUserTrips harus menampilkan dest-001=50, dest-002=120, manual=75
	tripsResp, err := svc.GetUserTrips("usr-legacy-01")
	if err != nil {
		t.Fatalf("GetUserTrips gagal: %v", err)
	}
	if tripsResp.Summary.TotalXP != 245 {
		t.Fatalf("expected trips summary total_xp=245, got %d", tripsResp.Summary.TotalXP)
	}
	byDest := map[string]int{}
	for _, tr := range tripsResp.Trips {
		if tr.Source == "GPS_CHECKIN" {
			byDest[tr.DestinationID] = tr.XPEarned
		}
	}
	if byDest["dest-001"] != 50 || byDest["dest-002"] != 120 {
		t.Fatalf("expected trips GPS_CHECKIN dest-001=50, dest-002=120; got %+v", byDest)
	}
}

func TestDynamicCheckInXPMigration_IdempotentAndNonDestructive(t *testing.T) {
	migrationBytes, err := os.ReadFile(filepath.Join("..", "..", "..", "migrations", "000029_dynamic_checkin_xp.sql"))
	if err != nil {
		t.Fatalf("gagal membaca 000029_dynamic_checkin_xp.sql: %v", err)
	}
	sqlText := string(migrationBytes)
	required := []string{
		"ADD COLUMN IF NOT EXISTS xp_reward",
		"ADD COLUMN IF NOT EXISTS xp_earned",
		"DEFAULT 50",
		"CHECK (xp_reward > 0)",
		"CHECK (xp_earned > 0)",
	}
	for _, token := range required {
		if !strings.Contains(sqlText, token) {
			t.Fatalf("000029_dynamic_checkin_xp.sql wajib memuat %q", token)
		}
	}
	upper := strings.ToUpper(sqlText)
	if strings.Contains(upper, "DROP TABLE") || strings.Contains(upper, "DELETE FROM") || strings.Contains(upper, "TRUNCATE") {
		t.Fatalf("migrasi 000029 tidak boleh menghapus tabel atau data eksisting")
	}
}

func TestCheckInAdminControl_DynamicRadiusExtraDestClosedAndEmptySpots(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := NewRepository().(*inMemoryRepository)
	svc := NewService(repo)
	handler := NewHandler(svc)
	r := gin.New()
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Destinasi nyata di luar 10 spot ikonik yang diaktifkan Admin dengan radius 500m & 150 XP
	repo.mu.Lock()
	repo.extraCheckInSpots["dest-gunung-marapi"] = models.IconicSpotItem{
		ID:             "dest-gunung-marapi",
		Name:           "Pos Pendakian Marapi",
		Regency:        "Kab. Tanah Datar",
		Latitude:       -0.3810,
		Longitude:      100.4730,
		BadgeName:      "Lencana Pos Marapi",
		XPReward:       150,
		CheckInRadiusM: 500,
	}
	// Simulasi destinasi yang ditutup bencana (blocked)
	repo.blockedSpots["dest-001"] = true
	repo.mu.Unlock()

	// 1a. Jarak ~700m (> 500m) harus ditolak 400 dengan max_radius = 500
	farBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-ctrl-01",
		DestinationID: "dest-gunung-marapi",
		Latitude:      -0.3875,
		Longitude:     100.4730,
	})
	wFar := httptest.NewRecorder()
	reqFar := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(farBody))
	reqFar.Header.Set("Content-Type", "application/json")
	reqFar.Header.Set("Authorization", touristAuthHeader(t, "usr-ctrl-01"))
	r.ServeHTTP(wFar, reqFar)
	if wFar.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 when distance > 500m, got %d: %s", wFar.Code, wFar.Body.String())
	}
	var farResp common.ResponseStandar
	_ = json.Unmarshal(wFar.Body.Bytes(), &farResp)
	if int(farResp.Data.(map[string]interface{})["max_radius"].(float64)) != 500 {
		t.Fatalf("expected max_radius=500 in GPS error response, got %+v", farResp.Data)
	}

	// 1b. Jarak ~330m (> 200m lama, tapi <= 500m dinamis) harus SUKSES & memberi 150 XP
	midBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-ctrl-01",
		DestinationID: "dest-gunung-marapi",
		Latitude:      -0.3840,
		Longitude:     100.4730,
	})
	wMid := httptest.NewRecorder()
	reqMid := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(midBody))
	reqMid.Header.Set("Content-Type", "application/json")
	reqMid.Header.Set("Authorization", touristAuthHeader(t, "usr-ctrl-01"))
	r.ServeHTTP(wMid, reqMid)
	if wMid.Code != http.StatusOK {
		t.Fatalf("expected 200 OK within dynamic 500m radius (~330m), got %d: %s", wMid.Code, wMid.Body.String())
	}
	var midResp common.ResponseStandar
	_ = json.Unmarshal(wMid.Body.Bytes(), &midResp)
	if int(midResp.Data.(map[string]interface{})["xp_earned"].(float64)) != 150 {
		t.Fatalf("expected xp_earned=150 for extra check-in destination, got %+v", midResp.Data)
	}

	// 2. Destinasi yang ditutup bencana / non-verified (dest-001) ditolak check-in
	closedBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-ctrl-01",
		DestinationID: "dest-001",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	})
	wClosed := httptest.NewRecorder()
	reqClosed := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(closedBody))
	reqClosed.Header.Set("Content-Type", "application/json")
	reqClosed.Header.Set("Authorization", touristAuthHeader(t, "usr-ctrl-01"))
	r.ServeHTTP(wClosed, reqClosed)
	if wClosed.Code != http.StatusNotFound {
		t.Fatalf("expected 404 for closed/blocked destination check-in, got %d: %s", wClosed.Code, wClosed.Body.String())
	}

	// 3. Admin mengosongkan daftar spot (spots: []) -> 200 OK, required_stamps=0, tidak eligible sertifikat
	emptyPut := []byte(`{"updated_by": "admin", "spots": []}`)
	wEmptyPut := httptest.NewRecorder()
	reqEmptyPut := httptest.NewRequest(http.MethodPut, "/api/v1/gamification/admin/iconic-spots", bytes.NewReader(emptyPut))
	reqEmptyPut.Header.Set("Content-Type", "application/json")
	reqEmptyPut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	r.ServeHTTP(wEmptyPut, reqEmptyPut)
	if wEmptyPut.Code != http.StatusOK {
		t.Fatalf("expected 200 OK clearing iconic spots, got %d: %s", wEmptyPut.Code, wEmptyPut.Body.String())
	}

	pass, err := svc.GetDigitalPassport("usr-ctrl-01")
	if err != nil {
		t.Fatalf("GetDigitalPassport failed: %v", err)
	}
	if pass.RequiredStamps != 0 || len(pass.Spots) != 0 || pass.IsEligibleForCertificate {
		t.Fatalf("expected empty passport spots with required_stamps=0 & ineligible, got %+v", pass)
	}
}

func TestCheckInAdminControlMigrations_000030And000031(t *testing.T) {
	m30, err := os.ReadFile(filepath.Join("..", "..", "..", "migrations", "000030_checkin_admin_control.sql"))
	if err != nil {
		t.Fatalf("gagal membaca 000030_checkin_admin_control.sql: %v", err)
	}
	sql30 := string(m30)
	for _, token := range []string{
		"ADD COLUMN IF NOT EXISTS checkin_enabled BOOLEAN NOT NULL DEFAULT FALSE",
		"ADD COLUMN IF NOT EXISTS checkin_radius_m INT NOT NULL DEFAULT 200",
		"ADD COLUMN IF NOT EXISTS checkin_points INT NOT NULL DEFAULT 50",
		"CHECK (checkin_radius_m BETWEEN 50 AND 2000)",
		"CHECK (checkin_points > 0)",
	} {
		if !strings.Contains(sql30, token) {
			t.Fatalf("000030_checkin_admin_control.sql wajib memuat %q", token)
		}
	}

	m31, err := os.ReadFile(filepath.Join("..", "..", "..", "migrations", "000031_remove_seeded_destinations.sql"))
	if err != nil {
		t.Fatalf("gagal membaca 000031_remove_seeded_destinations.sql: %v", err)
	}
	sql31 := string(m31)
	if !strings.Contains(sql31, "'dest-001'") || !strings.Contains(sql31, "'dest-022'") {
		t.Fatalf("000031_remove_seeded_destinations.sql wajib menghapus dest-001..dest-022")
	}
}

func TestGPSCheckIn_HardeningAuthBoundsAccuracyAndImpossibleTravel(t *testing.T) {
	gin.SetMode(gin.TestMode)
	repo := NewRepository().(*inMemoryRepository)
	svc := NewService(repo).(*service)
	baseNow := time.Date(2027, 1, 2, 10, 0, 0, 0, time.UTC)
	currentNow := baseNow
	svc.setNowFunc(func() time.Time { return currentNow })

	rl := middleware.NewTokenBucketRateLimiter(60, 60*time.Second)
	handler := NewHandler(svc).WithRateLimiter(rl)
	r := gin.New()
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Tanpa Authorization header -> 401 pada /checkin, /challenges/:id/claim, /certificate
	noAuthCheckIn := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewBufferString(`{"user_id":"usr-unauth","destination_id":"dest-002","latitude":-0.3051,"longitude":100.3692}`))
	noAuthCheckIn.Header.Set("Content-Type", "application/json")
	wNoAuth := httptest.NewRecorder()
	r.ServeHTTP(wNoAuth, noAuthCheckIn)
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("POST /checkin tanpa token seharusnya 401, dapat %d: %s", wNoAuth.Code, wNoAuth.Body.String())
	}

	noAuthClaim := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/challenges/chl-10-destinasi/claim", bytes.NewBufferString(`{"user_id":"usr-unauth"}`))
	noAuthClaim.Header.Set("Content-Type", "application/json")
	wNoAuthClaim := httptest.NewRecorder()
	r.ServeHTTP(wNoAuthClaim, noAuthClaim)
	if wNoAuthClaim.Code != http.StatusUnauthorized {
		t.Fatalf("POST /challenges/:id/claim tanpa token seharusnya 401, dapat %d", wNoAuthClaim.Code)
	}

	noAuthCert := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewBufferString(`{"user_id":"usr-unauth"}`))
	noAuthCert.Header.Set("Content-Type", "application/json")
	wNoAuthCert := httptest.NewRecorder()
	r.ServeHTTP(wNoAuthCert, noAuthCert)
	if wNoAuthCert.Code != http.StatusUnauthorized {
		t.Fatalf("POST /certificate tanpa token seharusnya 401, dapat %d", wNoAuthCert.Code)
	}

	uid := "usr-hardening-01"
	authHdr := touristAuthHeader(t, uid)

	// 2. Koordinat out-of-range (lat+360, lng+360) wajib ditolak 400 (anti wrap-around Haversine = 0m)
	wrapBody, _ := json.Marshal(CheckInRequest{
		UserID:        uid,
		DestinationID: "dest-002",
		Latitude:      -0.3051 + 360.0,
		Longitude:     100.3692 + 360.0,
	})
	reqWrap := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(wrapBody))
	reqWrap.Header.Set("Content-Type", "application/json")
	reqWrap.Header.Set("Authorization", authHdr)
	wWrap := httptest.NewRecorder()
	r.ServeHTTP(wWrap, reqWrap)
	if wWrap.Code != http.StatusBadRequest {
		t.Fatalf("koordinat out-of-range (+360) seharusnya ditolak 400, dapat %d: %s", wWrap.Code, wWrap.Body.String())
	}

	// 3. Akurasi GPS terlalu rendah (> 150m) ditolak 400 LOW_GPS_ACCURACY
	lowAccBody, _ := json.Marshal(CheckInRequest{
		UserID:         uid,
		DestinationID:  "dest-002",
		Latitude:       -0.3051,
		Longitude:      100.3692,
		AccuracyMeters: 250.0,
	})
	reqLowAcc := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(lowAccBody))
	reqLowAcc.Header.Set("Content-Type", "application/json")
	reqLowAcc.Header.Set("Authorization", authHdr)
	wLowAcc := httptest.NewRecorder()
	r.ServeHTTP(wLowAcc, reqLowAcc)
	if wLowAcc.Code != http.StatusBadRequest || !strings.Contains(wLowAcc.Body.String(), "LOW_GPS_ACCURACY") {
		t.Fatalf("accuracy_meters=250 seharusnya 400 LOW_GPS_ACCURACY, dapat %d: %s", wLowAcc.Code, wLowAcc.Body.String())
	}

	// 4. Check-in valid pertama di Jam Gadang (t0) dengan accuracy 25m -> 200 OK
	validSpotA, _ := json.Marshal(CheckInRequest{
		DestinationID:  "dest-002",
		Latitude:       -0.3051,
		Longitude:      100.3692,
		AccuracyMeters: 25.0,
	})
	reqA := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(validSpotA))
	reqA.Header.Set("Content-Type", "application/json")
	reqA.Header.Set("Authorization", authHdr)
	wA := httptest.NewRecorder()
	r.ServeHTTP(wA, reqA)
	if wA.Code != http.StatusOK {
		t.Fatalf("check-in valid pertama (JWT tanpa user_id body) seharusnya 200, dapat %d: %s", wA.Code, wA.Body.String())
	}

	// 5. Check-in ulang idempoten di Spot A setelah 5 detik tetap 200 (tidak diblokir impossible-travel)
	currentNow = baseNow.Add(5 * time.Second)
	reqARetry := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(validSpotA))
	reqARetry.Header.Set("Content-Type", "application/json")
	reqARetry.Header.Set("Authorization", authHdr)
	wARetry := httptest.NewRecorder()
	r.ServeHTTP(wARetry, reqARetry)
	if wARetry.Code != http.StatusOK {
		t.Fatalf("check-in ulang idempoten seharusnya 200, dapat %d: %s", wARetry.Code, wARetry.Body.String())
	}

	// 6. Lompatan mustahil: Jam Gadang -> Lembah Harau (~40km) dalam 15 detik -> 400 IMPOSSIBLE_TRAVEL_SPEED
	currentNow = baseNow.Add(15 * time.Second)
	harauBody, _ := json.Marshal(CheckInRequest{
		UserID:        uid,
		DestinationID: "dest-001",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	})
	reqFast := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(harauBody))
	reqFast.Header.Set("Content-Type", "application/json")
	reqFast.Header.Set("Authorization", authHdr)
	wFast := httptest.NewRecorder()
	r.ServeHTTP(wFast, reqFast)
	if wFast.Code != http.StatusBadRequest || !strings.Contains(wFast.Body.String(), "IMPOSSIBLE_TRAVEL_SPEED") {
		t.Fatalf("teleportasi ~40km dalam 15 detik seharusnya 400 IMPOSSIBLE_TRAVEL_SPEED, dapat %d: %s", wFast.Code, wFast.Body.String())
	}

	// 7. Setelah 2 jam perjalanan wajar -> 200 OK
	currentNow = baseNow.Add(2 * time.Hour)
	reqNormal := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(harauBody))
	reqNormal.Header.Set("Content-Type", "application/json")
	reqNormal.Header.Set("Authorization", authHdr)
	wNormal := httptest.NewRecorder()
	r.ServeHTTP(wNormal, reqNormal)
	if wNormal.Code != http.StatusOK {
		t.Fatalf("perjalanan wajar 2 jam seharusnya 200, dapat %d: %s", wNormal.Code, wNormal.Body.String())
	}

	// 8. Rate limiter terpasang di POST /gamification/checkin -> 429 saat simulasi burst
	reqBurst := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(harauBody))
	reqBurst.Header.Set("Content-Type", "application/json")
	reqBurst.Header.Set("Authorization", authHdr)
	reqBurst.Header.Set("X-Simulate-RateLimit", "burst")
	wBurst := httptest.NewRecorder()
	r.ServeHTTP(wBurst, reqBurst)
	if wBurst.Code != http.StatusTooManyRequests {
		t.Fatalf("simulasi rate limit burst seharusnya 429, dapat %d: %s", wBurst.Code, wBurst.Body.String())
	}

	// 9. Cookie-auth IDOR: Cookie wisgo_admin_session milik usr-cookie-owner tidak boleh check-in atas nama usr-victim (403)
	cookieToken, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-cookie-owner",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	if err != nil {
		t.Fatalf("gagal membuat cookie token: %v", err)
	}
	idorBody, _ := json.Marshal(CheckInRequest{
		UserID:        "usr-victim",
		DestinationID: "dest-002",
		Latitude:      -0.3051,
		Longitude:     100.3692,
	})
	reqCookieIDOR := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(idorBody))
	reqCookieIDOR.Header.Set("Content-Type", "application/json")
	reqCookieIDOR.AddCookie(&http.Cookie{Name: "wisgo_admin_session", Value: cookieToken})
	wCookieIDOR := httptest.NewRecorder()
	r.ServeHTTP(wCookieIDOR, reqCookieIDOR)
	if wCookieIDOR.Code != http.StatusForbidden {
		t.Fatalf("cookie auth dengan user_id berbeda seharusnya 403 Forbidden, dapat %d: %s", wCookieIDOR.Code, wCookieIDOR.Body.String())
	}

	// 10. TokenTourist harus konsisten dengan JWT sub-nya ("user-tourist-01"), bukan hardcode "usr-001"
	touristSelfBody, _ := json.Marshal(CheckInRequest{
		UserID:        "user-tourist-01",
		DestinationID: "dest-002",
		Latitude:      -0.3051,
		Longitude:     100.3692,
	})
	reqTouristSelf := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(touristSelfBody))
	reqTouristSelf.Header.Set("Content-Type", "application/json")
	reqTouristSelf.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wTouristSelf := httptest.NewRecorder()
	r.ServeHTTP(wTouristSelf, reqTouristSelf)
	if wTouristSelf.Code != http.StatusOK {
		t.Fatalf("TokenTourist dengan user_id=user-tourist-01 seharusnya 200 OK, dapat %d: %s", wTouristSelf.Code, wTouristSelf.Body.String())
	}

	// 11. Dua spot berdekatan (<= 2 km) dalam 10 detik tetap 200 OK (tidak kena false-positive impossible travel)
	repo.mu.Lock()
	nearbySpot := models.IconicSpotItem{
		ID:             "dest-nearby-jamgadang",
		Name:           "Pasar Ateh Bukittinggi",
		Regency:        "Kota Bukittinggi",
		Latitude:       -0.3006, // ~500m utara Jam Gadang (-0.3051, 100.3692)
		Longitude:      100.3692,
		BadgeName:      "Lencana Pasar Ateh",
		XPReward:       60,
		CheckInRadiusM: 200,
	}
	repo.iconicSpots = append(repo.iconicSpots, nearbySpot)
	repo.mu.Unlock()

	uidNear := "usr-nearby-01"
	nearAuth := touristAuthHeader(t, uidNear)
	currentNow = baseNow.Add(4 * time.Hour)
	nearA, _ := json.Marshal(CheckInRequest{
		UserID:        uidNear,
		DestinationID: "dest-002",
		Latitude:      -0.3051,
		Longitude:     100.3692,
	})
	reqNearA := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(nearA))
	reqNearA.Header.Set("Content-Type", "application/json")
	reqNearA.Header.Set("Authorization", nearAuth)
	wNearA := httptest.NewRecorder()
	r.ServeHTTP(wNearA, reqNearA)
	if wNearA.Code != http.StatusOK {
		t.Fatalf("check-in spot A (nearby test) seharusnya 200, dapat %d: %s", wNearA.Code, wNearA.Body.String())
	}

	currentNow = currentNow.Add(10 * time.Second)
	nearB, _ := json.Marshal(CheckInRequest{
		UserID:        uidNear,
		DestinationID: "dest-nearby-jamgadang",
		Latitude:      -0.3006,
		Longitude:     100.3692,
	})
	reqNearB := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(nearB))
	reqNearB.Header.Set("Content-Type", "application/json")
	reqNearB.Header.Set("Authorization", nearAuth)
	wNearB := httptest.NewRecorder()
	r.ServeHTTP(wNearB, reqNearB)
	if wNearB.Code != http.StatusOK {
		t.Fatalf("check-in spot berdekatan (~500m) dalam 10 detik seharusnya 200, dapat %d: %s", wNearB.Code, wNearB.Body.String())
	}
}

type barrierReadRepo struct {
	Repository
	mu        sync.Mutex
	entered   int
	bothReady chan struct{}
	timeout   time.Duration
}

func (b *barrierReadRepo) GetUserPassportStamps(userID string) map[string]PassportStamp {
	stamps := b.Repository.GetUserPassportStamps(userID)
	if len(stamps) == 0 {
		b.mu.Lock()
		b.entered++
		if b.entered == 2 {
			close(b.bothReady)
		}
		b.mu.Unlock()

		select {
		case <-b.bothReady:
		case <-time.After(b.timeout):
		}
	}
	return stamps
}

func TestGPSCheckIn_ConcurrentImpossibleTravelSerialized(t *testing.T) {
	baseRepo := NewRepository()
	repo := &barrierReadRepo{
		Repository: baseRepo,
		bothReady:  make(chan struct{}),
		timeout:    120 * time.Millisecond,
	}
	svc := NewService(repo).(*service)
	fixedNow := time.Date(2027, 1, 2, 12, 0, 0, 0, time.UTC)
	svc.setNowFunc(func() time.Time { return fixedNow })

	reqs := []CheckInRequest{
		{
			UserID:        "usr-race-01",
			DestinationID: "dest-002", // Jam Gadang
			Latitude:      -0.3051,
			Longitude:     100.3692,
		},
		{
			UserID:        "usr-race-01",
			DestinationID: "dest-001", // Lembah Harau (~40 km)
			Latitude:      -0.1023,
			Longitude:     100.6728,
		},
	}

	start := make(chan struct{})
	errs := make([]error, len(reqs))
	var wg sync.WaitGroup
	for i, req := range reqs {
		wg.Add(1)
		go func(idx int, r CheckInRequest) {
			defer wg.Done()
			<-start
			_, errs[idx] = svc.ValidateGPSCheckIn(r)
		}(i, req)
	}
	close(start)
	wg.Wait()

	succeeded := 0
	impossibleRejected := 0
	for _, err := range errs {
		if err == nil {
			succeeded++
			continue
		}
		var travelErr *ImpossibleTravelError
		if errors.As(err, &travelErr) {
			impossibleRejected++
		} else {
			t.Fatalf("error tidak terduga pada concurrent check-in: %v", err)
		}
	}
	if succeeded != 1 || impossibleRejected != 1 {
		t.Fatalf("concurrent teleportasi 40km harus meloloskan tepat 1 & menolak 1 ImpossibleTravelError; got succeeded=%d, impossibleRejected=%d, errs=%v", succeeded, impossibleRejected, errs)
	}
}
