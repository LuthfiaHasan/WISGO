package gamification

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"fmt"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

func setupTestRouter() (*gin.Engine, *Handler) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	service := NewService(repo)
	handler := NewHandler(service)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)

	return r, handler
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
		w := httptest.NewRecorder()
		r.ServeHTTP(w, rCheck)
		if w.Code != http.StatusOK {
			t.Fatalf("Failed checkin for %s: %s", s.id, w.Body.String())
		}
	}

	// 3. Klaim sertifikat setelah 10 titik terpenuhi (harus sukses 201 Created)
	certReq, _ := json.Marshal(CertificateRequest{
		UserID:   "usr-001",
		FullName: "Rahmat Hidayat (Wisatawan Teladan)",
	})
	reqCert := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certReq))
	reqCert.Header.Set("Content-Type", "application/json")
	wCert := httptest.NewRecorder()
	r.ServeHTTP(wCert, reqCert)

	if wCert.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created for certificate, got %d. Body: %s", wCert.Code, wCert.Body.String())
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

	// 4. Klaim ulang sertifikat: harus mengembalikan sertifikat yang sama (200 OK)
	wCertRepeat := httptest.NewRecorder()
	reqCertRepeat := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certReq))
	reqCertRepeat.Header.Set("Content-Type", "application/json")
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

	if wNoUser.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for check-in with missing user_id, got %d. Body: %s", wNoUser.Code, wNoUser.Body.String())
	}

	// 2. Whitespace user_id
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

	if wEmptyUser.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for check-in with whitespace user_id, got %d. Body: %s", wEmptyUser.Code, wEmptyUser.Body.String())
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
	reqSpoof := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/checkin", bytes.NewReader(spoofPayload))
	reqSpoof.Header.Set("Content-Type", "application/json")
	reqSpoof.Header.Set("Authorization", "Bearer jwt-wisgo-usr-A-1700000000")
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

	// 4. Tuntaskan 10/10 untuk usr-cert-html dan terbitkan sertifikat dengan payload XSS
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
		r.ServeHTTP(w, req)
	}
	certBody, _ := json.Marshal(CertificateRequest{
		UserID:   "usr-cert-html",
		FullName: "<script>alert(1)</script> Rancak",
	})
	wCert := httptest.NewRecorder()
	reqCert := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/certificate", bytes.NewReader(certBody))
	reqCert.Header.Set("Content-Type", "application/json")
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

	cases := []struct {
		name       string
		token      string
		wantStatus int
	}{
		{
			name:       "admin_utama with .wisgo_sig_komando_2026",
			token:      tokenWisgoSig,
			wantStatus: http.StatusOK,
		},
		{
			name:       "admin_utama with legacy .wisgo-komando-sig-2026",
			token:      tokenLegacySig,
			wantStatus: http.StatusOK,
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

	adminUtamaHeader := "eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9." +
		base64.RawURLEncoding.EncodeToString([]byte(`{"sub":"usr-admin-komando-01","role":"admin_utama"}`)) +
		".wisgo_sig_komando_2026"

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

	// 3. Klaim tanpa user_id -> 400 MISSING_USER_ID; klaim sebelum 2/2 terpenuhi -> 400 Bad Request
	wMissingUID := httptest.NewRecorder()
	reqMissingUID := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader([]byte(`{}`)))
	reqMissingUID.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(wMissingUID, reqMissingUID)
	if wMissingUID.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request for missing user_id on claim, got %d; body=%s", wMissingUID.Code, wMissingUID.Body.String())
	}

	claimBody, _ := json.Marshal(ClaimChallengeRequest{UserID: "usr-chl-1"})
	wEarlyClaim := httptest.NewRecorder()
	reqEarlyClaim := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqEarlyClaim.Header.Set("Content-Type", "application/json")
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
	wSpoof := httptest.NewRecorder()
	reqSpoof := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqSpoof.Header.Set("Content-Type", "application/json")
	reqSpoof.Header.Set("Authorization", "Bearer jwt-wisgo-usr-attacker-1700000000")
	r.ServeHTTP(wSpoof, reqSpoof)
	if wSpoof.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden on spoofed Bearer user_id claim, got %d; body=%s", wSpoof.Code, wSpoof.Body.String())
	}

	// 4c. Klaim sah setelah 2/2 -> 201 Created dengan status SIAP_KLAIM
	wClaim1 := httptest.NewRecorder()
	reqClaim1 := httptest.NewRequest(http.MethodPost, fmt.Sprintf("/api/v1/gamification/challenges/%s/claim", challengeID), bytes.NewReader(claimBody))
	reqClaim1.Header.Set("Content-Type", "application/json")
	reqClaim1.Header.Set("Authorization", "Bearer jwt-wisgo-usr-chl-1-1700000000")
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
	r.ServeHTTP(wAfterDel, reqAfterDel)
	if wAfterDel.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 Not Found after deleting challenge, got %d", wAfterDel.Code)
	}
}


