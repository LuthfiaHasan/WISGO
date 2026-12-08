package community

import (
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/jpeg"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

func TestOpenTripKYCUploadCreatePendingAndAdminVerify(t *testing.T) {
	t.Setenv("PRIVATE_KYC_UPLOAD_DIR", t.TempDir())
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")

	r, _ := setupTestRouter()

	// 1. Upload file bukan gambar harus ditolak 400
	var badBuf bytes.Buffer
	badW := multipart.NewWriter(&badBuf)
	_ = badW.WriteField("doc_type", "ktp")
	_ = badW.WriteField("user_id", "usr-host-kyc")
	badPart, _ := badW.CreateFormFile("file", "ktp.txt")
	_, _ = badPart.Write([]byte("ini bukan gambar"))
	_ = badW.Close()

	reqBad := httptest.NewRequest(http.MethodPost, "/api/v1/community/open-trip/kyc/upload", &badBuf)
	reqBad.Header.Set("Content-Type", badW.FormDataContentType())
	wBad := httptest.NewRecorder()
	r.ServeHTTP(wBad, reqBad)
	if wBad.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for non-image KYC file, got %d: %s", wBad.Code, wBad.Body.String())
	}

	// 2. Upload JPEG valid asli (terdekode & terkompresi ulang aman tanpa EXIF)
	img := image.NewRGBA(image.Rect(0, 0, 16, 16))
	img.SetRGBA(0, 0, color.RGBA{30, 64, 175, 255})
	var jpegBuf bytes.Buffer
	_ = jpeg.Encode(&jpegBuf, img, &jpeg.Options{Quality: 85})
	validJPEG := jpegBuf.Bytes()
	var goodBuf bytes.Buffer
	goodW := multipart.NewWriter(&goodBuf)
	_ = goodW.WriteField("doc_type", "ktp")
	_ = goodW.WriteField("user_id", "usr-host-kyc")
	goodPart, _ := goodW.CreateFormFile("file", "ktp_host.jpg")
	_, _ = goodPart.Write(validJPEG)
	_ = goodW.Close()

	reqUp := httptest.NewRequest(http.MethodPost, "/api/v1/community/open-trip/kyc/upload", &goodBuf)
	reqUp.Header.Set("Content-Type", goodW.FormDataContentType())
	wUp := httptest.NewRecorder()
	r.ServeHTTP(wUp, reqUp)
	if wUp.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on valid KYC JPEG upload, got %d: %s", wUp.Code, wUp.Body.String())
	}

	var upResp struct {
		Data UploadKYCDocumentResponse `json:"data"`
	}
	if err := json.Unmarshal(wUp.Body.Bytes(), &upResp); err != nil {
		t.Fatalf("Failed to parse upload response: %v", err)
	}
	if !strings.HasPrefix(upResp.Data.URL, "/api/v1/admin/community/kyc-files/") || upResp.Data.Storage != "local_private" {
		t.Fatalf("Unexpected KYC upload response: %+v", upResp.Data)
	}

	// 3. Create Open Trip lengkap -> status awal PENDING_ADMIN
	createPayload := CreateSharedTripRequest{
		UserID:              "usr-host-kyc",
		Title:               "Eksplorasi Lembah Harau KYC",
		Category:            "Alam & Geopark",
		DestinationRoute:    "Lembah Harau & Sarasah Bunta",
		DepartureDate:       "2026-12-20T06:30:00Z",
		AvailableSeats:      8,
		CostPerPerson:       150000,
		ContactWA:           "08127578953",
		MeetingPointName:    "Rest Area Simpang Harau",
		MeetingPointAddress: "Jl. Raya Payakumbuh-Harau KM 8",
		MeetingPointLat:     -0.1132,
		MeetingPointLng:     100.6721,
		GoogleMapsURL:       "https://www.google.com/maps/search/?api=1&query=-0.1132,100.6721",
		Duration:            "1 Hari (Day Trip)",
		DifficultyLevel:     "Hard",
		Includes:            []string{"Tiket masuk", "Pemandu lokal"},
		Excludes:            []string{"Pengeluaran pribadi"},
		OfflineRules: []models.OfflineTripRule{
			{Title: "Tepat Waktu", RuleDescription: "Toleransi 15 menit", IconCode: "schedule"},
		},
		HostName:          "Rahmat Hidayat",
		HostSocialMedia:   "@rahmathidayat",
		HostExperience:    "5 tahun pemandu gunung",
		HostLicenseNumber: "APGI-SUMBAR-2026",
		KTPPhotoURL:       upResp.Data.URL,
	}
	bodyBytes, _ := json.Marshal(createPayload)
	reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(bodyBytes))
	reqCreate.Header.Set("Content-Type", "application/json")
	wCreate := httptest.NewRecorder()
	r.ServeHTTP(wCreate, reqCreate)
	if wCreate.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on create shared trip, got %d: %s", wCreate.Code, wCreate.Body.String())
	}

	var createResp struct {
		Data struct {
			Trip models.SharedTrip `json:"trip"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wCreate.Body.Bytes(), &createResp); err != nil {
		t.Fatalf("Failed to parse create response: %v", err)
	}
	tripID := createResp.Data.Trip.ID
	if createResp.Data.Trip.VerificationStatus != VerificationStatusPendingAdmin {
		t.Fatalf("Expected PENDING_ADMIN, got %s", createResp.Data.Trip.VerificationStatus)
	}
	if createResp.Data.Trip.MeetingPointName != "Rest Area Simpang Harau" || len(createResp.Data.Trip.Includes) != 2 {
		t.Fatalf("Expected meeting point and includes persisted, got %+v", createResp.Data.Trip)
	}

	// 4. Feed publik GET /shared-trips tidak boleh membocorkan ktp_photo_url
	reqPub := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips", nil)
	wPub := httptest.NewRecorder()
	r.ServeHTTP(wPub, reqPub)
	if strings.Contains(wPub.Body.String(), "ktp_photo_url") || strings.Contains(wPub.Body.String(), upResp.Data.URL) {
		t.Fatalf("Public shared-trips feed leaked sensitive KYC URL! Body: %s", wPub.Body.String())
	}

	// 5. Non-admin (tourist) ditolak 403 di endpoint admin moderasi
	reqNonAdmin := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/shared-trips?status=PENDING_ADMIN", nil)
	reqNonAdmin.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wNonAdmin := httptest.NewRecorder()
	r.ServeHTTP(wNonAdmin, reqNonAdmin)
	if wNonAdmin.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for tourist accessing admin moderation, got %d", wNonAdmin.Code)
	}

	// 6. Admin dapat melihat item + dokumen KYC dan mengakses file privat KYC
	reqAdminList := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/shared-trips?status=PENDING_ADMIN", nil)
	reqAdminList.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wAdminList := httptest.NewRecorder()
	r.ServeHTTP(wAdminList, reqAdminList)
	if wAdminList.Code != http.StatusOK {
		t.Fatalf("Expected 200 on admin moderation list, got %d: %s", wAdminList.Code, wAdminList.Body.String())
	}
	if !strings.Contains(wAdminList.Body.String(), upResp.Data.URL) {
		t.Fatalf("Expected admin list to include KYC photo URL %s, got: %s", upResp.Data.URL, wAdminList.Body.String())
	}

	reqFile := httptest.NewRequest(http.MethodGet, upResp.Data.URL, nil)
	reqFile.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wFile := httptest.NewRecorder()
	r.ServeHTTP(wFile, reqFile)
	if wFile.Code != http.StatusOK || http.DetectContentType(wFile.Body.Bytes()) != "image/jpeg" {
		t.Fatalf("Expected 200 and valid re-encoded JPEG bytes on admin KYC file download, got %d (%d bytes, mime=%s)", wFile.Code, wFile.Body.Len(), http.DetectContentType(wFile.Body.Bytes()))
	}

	// 7. Reject tanpa alasan -> 400; Approve oleh Admin -> 200 APPROVED
	reqBadRej := httptest.NewRequest(http.MethodPost, "/api/v1/admin/community/shared-trips/"+tripID+"/verify", strings.NewReader(`{"action":"reject"}`))
	reqBadRej.Header.Set("Content-Type", "application/json")
	reqBadRej.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wBadRej := httptest.NewRecorder()
	r.ServeHTTP(wBadRej, reqBadRej)
	if wBadRej.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 when rejecting without reason, got %d", wBadRej.Code)
	}

	reqApprove := httptest.NewRequest(http.MethodPost, "/api/v1/admin/community/shared-trips/"+tripID+"/verify", strings.NewReader(`{"action":"approve","admin_id":"adm-01"}`))
	reqApprove.Header.Set("Content-Type", "application/json")
	reqApprove.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wApprove := httptest.NewRecorder()
	r.ServeHTTP(wApprove, reqApprove)
	if wApprove.Code != http.StatusOK {
		t.Fatalf("Expected 200 on admin approve, got %d: %s", wApprove.Code, wApprove.Body.String())
	}
	var appResp struct {
		Data struct {
			Trip models.SharedTrip            `json:"trip"`
			KYC  *models.OpenTripOrganizerKYC `json:"kyc"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wApprove.Body.Bytes(), &appResp); err != nil {
		t.Fatalf("Failed to parse approve response: %v", err)
	}
	if appResp.Data.Trip.VerificationStatus != VerificationStatusApproved || appResp.Data.KYC == nil || appResp.Data.KYC.KYCStatus != VerificationStatusApproved {
		t.Fatalf("Expected both trip and KYC APPROVED, got trip=%s kyc=%+v", appResp.Data.Trip.VerificationStatus, appResp.Data.KYC)
	}
}
