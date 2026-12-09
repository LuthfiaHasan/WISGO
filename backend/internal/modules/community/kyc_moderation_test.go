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
	"time"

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

func TestVerifiedHostSecondTripPreservesApprovedKYCAndKTPURL(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo)

	trip1, err := svc.CreateSharedTrip(CreateSharedTripRequest{
		UserID:           "usr-host-verified",
		Title:            "Trip Pertama Harau",
		DestinationRoute: "Lembah Harau",
		AvailableSeats:   6,
		CostPerPerson:    150000,
		ContactWA:        "6281200001111",
		HostName:         "Budi Host",
		KTPPhotoURL:      "/uploads/kyc/ktp-budi.jpg",
	})
	if err != nil {
		t.Fatalf("CreateSharedTrip #1 failed: %v", err)
	}

	_, kycAfterApprove, err := svc.VerifyOpenTrip(trip1.ID, VerifyOpenTripRequest{
		Action:  "approve",
		AdminID: "adm-01",
	})
	if err != nil || kycAfterApprove == nil || kycAfterApprove.KYCStatus != VerificationStatusApproved {
		t.Fatalf("Expected KYC APPROVED after #1 approve, got err=%v kyc=%+v", err, kycAfterApprove)
	}

	// Host terverifikasi membuat trip ke-2 tanpa upload KTP ulang
	trip2, err := svc.CreateSharedTrip(CreateSharedTripRequest{
		UserID:           "usr-host-verified",
		Title:            "Trip Kedua Mandeh",
		DestinationRoute: "Kawasan Bahari Mandeh",
		AvailableSeats:   8,
		CostPerPerson:    200000,
		ContactWA:        "6281200001111",
		HostName:         "Budi Host",
	})
	if err != nil {
		t.Fatalf("CreateSharedTrip #2 failed: %v", err)
	}
	if trip2.VerificationStatus != VerificationStatusPendingAdmin {
		t.Fatalf("Expected trip #2 to remain PENDING_ADMIN, got %s", trip2.VerificationStatus)
	}

	kycAfterSecond, err := repo.GetOrganizerKYC("usr-host-verified")
	if err != nil || kycAfterSecond == nil {
		t.Fatalf("GetOrganizerKYC failed: err=%v kyc=%+v", err, kycAfterSecond)
	}
	if kycAfterSecond.KYCStatus != VerificationStatusApproved {
		t.Fatalf("Expected verified host KYC status to remain APPROVED, got %s", kycAfterSecond.KYCStatus)
	}
	if kycAfterSecond.KTPPhotoURL != "/uploads/kyc/ktp-budi.jpg" {
		t.Fatalf("Expected KTPPhotoURL preserved, got %q", kycAfterSecond.KTPPhotoURL)
	}
}

func TestCreateSharedTripEnforcesBearerUserID(t *testing.T) {
	r, _ := setupTestRouter()

	exp := time.Now().Add(time.Hour).Unix()
	attackerTok, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":     "usr-attacker",
		"user_id": "usr-attacker",
		"role":    "tourist",
		"exp":     exp,
	}, "")
	if err != nil {
		t.Fatalf("SignHMACToken attacker failed: %v", err)
	}
	realHostTok, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":     "usr-realhost",
		"user_id": "usr-realhost",
		"role":    "tourist",
		"exp":     exp,
	}, "")
	if err != nil {
		t.Fatalf("SignHMACToken realhost failed: %v", err)
	}

	// 1. Spoof user_id berbeda dengan Bearer token harus ditolak 403
	spoofBody := `{"user_id":"usr-victim","title":"Trip Spoof","destination_route":"Harau","available_seats":4,"cost_per_person":100000,"host_name":"Penipu"}`
	reqSpoof := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", strings.NewReader(spoofBody))
	reqSpoof.Header.Set("Content-Type", "application/json")
	reqSpoof.Header.Set("Authorization", "Bearer "+attackerTok)
	wSpoof := httptest.NewRecorder()
	r.ServeHTTP(wSpoof, reqSpoof)
	if wSpoof.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 on mismatched Bearer vs body user_id, got %d: %s", wSpoof.Code, wSpoof.Body.String())
	}

	// 2. Payload tanpa user_id otomatis memakai user_id dari Bearer token
	cleanBody := `{"title":"Trip Asli","destination_route":"Harau","available_seats":4,"cost_per_person":100000,"host_name":"Host Sah"}`
	reqClean := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", strings.NewReader(cleanBody))
	reqClean.Header.Set("Content-Type", "application/json")
	reqClean.Header.Set("Authorization", "Bearer "+realHostTok)
	wClean := httptest.NewRecorder()
	r.ServeHTTP(wClean, reqClean)
	if wClean.Code != http.StatusCreated {
		t.Fatalf("Expected 201 for valid Bearer create, got %d: %s", wClean.Code, wClean.Body.String())
	}
	var resp struct {
		Data struct {
			Trip models.SharedTrip `json:"trip"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wClean.Body.Bytes(), &resp); err != nil {
		t.Fatalf("Failed to parse create response: %v", err)
	}
	if resp.Data.Trip.UserID != "usr-realhost" {
		t.Fatalf("Expected trip user_id 'usr-realhost' from Bearer token, got %q", resp.Data.Trip.UserID)
	}
}

func TestGetSharedTripsIncludesSavedRundown(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo)

	trip, err := svc.CreateSharedTrip(CreateSharedTripRequest{
		UserID:           "usr-rd-host",
		Title:            "Trip Rundown Test",
		DestinationRoute: "Lembah Harau",
		AvailableSeats:   4,
		CostPerPerson:    100000,
	})
	if err != nil {
		t.Fatalf("CreateSharedTrip failed: %v", err)
	}
	_, err = svc.UpdateSharedTripRundown(trip.ID, UpdateRundownRequest{
		UserID: "usr-rd-host",
		Rundown: []RundownItemInput{
			{Time: "07.00 - 08.30 WIB", Activity: "Kumpul Pagi", Location: "Simpang Harau"},
			{Time: "09.00 - 11.00 WIB", Activity: "Trekking Lembah", Location: "Harau"},
		},
	})
	if err != nil {
		t.Fatalf("UpdateSharedTripRundown failed: %v", err)
	}

	trips, err := svc.GetSharedTrips()
	if err != nil {
		t.Fatalf("GetSharedTrips failed: %v", err)
	}
	var found *models.SharedTrip
	for i := range trips {
		if trips[i].ID == trip.ID {
			found = &trips[i]
			break
		}
	}
	if found == nil || len(found.Rundown) != 2 {
		t.Fatalf("Expected 2 rundown items embedded in GetSharedTrips, got %+v", found)
	}
	if found.Rundown[0].Activity != "Kumpul Pagi" || found.Rundown[1].Activity != "Trekking Lembah" {
		t.Fatalf("Expected rundown sorted by sort_order, got %+v", found.Rundown)
	}
}

func TestVerifyOpenTrip_RejectDoesNotRevokeApprovedKYC(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo)

	trip1, err := svc.CreateSharedTrip(CreateSharedTripRequest{
		UserID:           "usr-host-keep",
		Title:            "Trip Pertama",
		DestinationRoute: "Lembah Harau",
		AvailableSeats:   6,
		CostPerPerson:    120000,
		ContactWA:        "6281200002222",
		HostName:         "Andi Host",
		KTPPhotoURL:      "/api/v1/admin/community/kyc-files/ktp-andi.jpg",
	})
	if err != nil {
		t.Fatalf("CreateSharedTrip #1 failed: %v", err)
	}
	if _, kyc1, err := svc.VerifyOpenTrip(trip1.ID, VerifyOpenTripRequest{
		Action:  "approve",
		AdminID: "admin-1",
	}); err != nil || kyc1 == nil || kyc1.KYCStatus != VerificationStatusApproved {
		t.Fatalf("Expected approve #1 to set KYC APPROVED, err=%v kyc=%+v", err, kyc1)
	}

	trip2, err := svc.CreateSharedTrip(CreateSharedTripRequest{
		UserID:           "usr-host-keep",
		Title:            "Trip Kedua",
		DestinationRoute: "Air Terjun Nyarai",
		AvailableSeats:   8,
		CostPerPerson:    200000,
		ContactWA:        "6281200002222",
		HostName:         "Andi Host",
	})
	if err != nil {
		t.Fatalf("CreateSharedTrip #2 failed: %v", err)
	}

	rejectedTrip, kycAfterReject, err := svc.VerifyOpenTrip(trip2.ID, VerifyOpenTripRequest{
		Action:          "reject",
		RejectionReason: "Kuota tidak sesuai SOP",
		AdminID:         "admin-1",
	})
	if err != nil {
		t.Fatalf("VerifyOpenTrip reject #2 failed: %v", err)
	}
	if rejectedTrip.VerificationStatus != VerificationStatusRejected ||
		rejectedTrip.AdminRejectionReason != "Kuota tidak sesuai SOP" {
		t.Fatalf("Expected trip2 REJECTED with reason, got status=%s reason=%q",
			rejectedTrip.VerificationStatus, rejectedTrip.AdminRejectionReason)
	}
	if kycAfterReject == nil || kycAfterReject.KYCStatus != VerificationStatusApproved {
		t.Fatalf("Expected verified host KYC to remain APPROVED when rejecting a later trip, got %+v", kycAfterReject)
	}
}

func TestAdminOpenTripPaymentsAndEscrowSummary(t *testing.T) {
	r, h := setupTestRouter()
	svc := h.service
	intPtr := func(v int) *int { return &v }

	trip, err := svc.CreateSharedTrip(CreateSharedTripRequest{
		UserID:           "usr-host-escrow",
		Title:            "Eksplorasi Harau Escrow",
		DestinationRoute: "Lembah Harau",
		AvailableSeats:   6,
		CostPerPerson:    150000,
		ContactWA:        "6281200009999",
		HostName:         "Host Harau",
	})
	if err != nil {
		t.Fatalf("CreateSharedTrip failed: %v", err)
	}
	if _, _, err := svc.VerifyOpenTrip(trip.ID, VerifyOpenTripRequest{
		Action:  "approve",
		AdminID: "adm-01",
	}); err != nil {
		t.Fatalf("VerifyOpenTrip approve failed: %v", err)
	}

	// Peserta 1: 1 kursi QRIS -> confirm (ESCROW_LOCKED)
	pay1, err := svc.CreateOpenTripPayment(trip.ID, CreateOpenTripPaymentRequest{
		UserID:           "usr-p1",
		FullName:         "Siti Rahma",
		PhoneNumber:      "081211112222",
		EmergencyContact: "081299990001",
		SpecialNotes:     "Tidak alergi",
		Seats:            intPtr(1),
		PaymentMethod:    PaymentMethodQRIS,
	})
	if err != nil {
		t.Fatalf("CreateOpenTripPayment #1 failed: %v", err)
	}
	if _, _, err := svc.ConfirmOpenTripPayment(trip.ID, pay1.ID, "usr-p1"); err != nil {
		t.Fatalf("ConfirmOpenTripPayment #1 failed: %v", err)
	}

	// Peserta 2: 2 kursi VIRTUAL_ACCOUNT -> confirm (ESCROW_LOCKED)
	pay2, err := svc.CreateOpenTripPayment(trip.ID, CreateOpenTripPaymentRequest{
		UserID:           "usr-p2",
		FullName:         "Budi Santoso",
		PhoneNumber:      "081233334444",
		EmergencyContact: "081299990002",
		SpecialNotes:     "Bawa tripod",
		Seats:            intPtr(2),
		PaymentMethod:    PaymentMethodVirtualAccount,
	})
	if err != nil {
		t.Fatalf("CreateOpenTripPayment #2 failed: %v", err)
	}
	if _, _, err := svc.ConfirmOpenTripPayment(trip.ID, pay2.ID, "usr-p2"); err != nil {
		t.Fatalf("ConfirmOpenTripPayment #2 failed: %v", err)
	}

	// Peserta 3: 1 kursi masih PENDING_PAYMENT (tidak boleh masuk total_revenue / escrow_amount_idr)
	if _, err := svc.CreateOpenTripPayment(trip.ID, CreateOpenTripPaymentRequest{
		UserID:           "usr-p3",
		FullName:         "Rina Pending",
		PhoneNumber:      "081255556666",
		EmergencyContact: "Ibu Rina (081299990003)",
		Seats:            intPtr(1),
		PaymentMethod:    PaymentMethodWisgoPay,
	}); err != nil {
		t.Fatalf("CreateOpenTripPayment #3 failed: %v", err)
	}

	// 1. GET /admin/community/shared-trips menyertakan escrow_amount_idr, escrow_status, dan participants
	reqTrips := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/shared-trips", nil)
	reqTrips.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wTrips := httptest.NewRecorder()
	r.ServeHTTP(wTrips, reqTrips)
	if wTrips.Code != http.StatusOK {
		t.Fatalf("Expected 200 on admin shared-trips, got %d: %s", wTrips.Code, wTrips.Body.String())
	}
	var tripsResp struct {
		Data struct {
			Items []AdminOpenTripModerationItem `json:"items"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wTrips.Body.Bytes(), &tripsResp); err != nil {
		t.Fatalf("Failed to unmarshal admin shared-trips: %v", err)
	}
	var found *AdminOpenTripModerationItem
	for i := range tripsResp.Data.Items {
		if tripsResp.Data.Items[i].Trip.ID == trip.ID {
			found = &tripsResp.Data.Items[i]
			break
		}
	}
	if found == nil {
		t.Fatalf("Trip %s not found in admin shared-trips", trip.ID)
	}
	if found.EscrowAmountIDR != 450000 || found.EscrowStatus != "DITAHAN_DI_ESCROW" {
		t.Fatalf("Expected escrow 450000/DITAHAN_DI_ESCROW, got %.0f/%s", found.EscrowAmountIDR, found.EscrowStatus)
	}
	if len(found.Participants) != 2 {
		t.Fatalf("Expected 2 confirmed participants in roster, got %d", len(found.Participants))
	}
	if found.Participants[0].BookingCode == "" || found.Participants[0].EmergencyContact == "" {
		t.Fatalf("Expected enriched booking_code & emergency_contact in roster, got %+v", found.Participants[0])
	}

	// 2. GET /admin/community/payments: tanpa token -> 401, tourist -> 403
	reqUnauth := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/payments", nil)
	wUnauth := httptest.NewRecorder()
	r.ServeHTTP(wUnauth, reqUnauth)
	if wUnauth.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 without token, got %d", wUnauth.Code)
	}

	reqTourist := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/payments", nil)
	reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wTourist := httptest.NewRecorder()
	r.ServeHTTP(wTourist, reqTourist)
	if wTourist.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for tourist role, got %d", wTourist.Code)
	}

	// 3. GET /admin/community/payments dengan token Admin
	reqPay := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/payments?trip_id="+trip.ID, nil)
	reqPay.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wPay := httptest.NewRecorder()
	r.ServeHTTP(wPay, reqPay)
	if wPay.Code != http.StatusOK {
		t.Fatalf("Expected 200 on admin payments, got %d: %s", wPay.Code, wPay.Body.String())
	}
	var payResp struct {
		Data struct {
			Total        int                        `json:"total"`
			TotalRevenue float64                    `json:"total_revenue"`
			Payments     []AdminOpenTripPaymentItem `json:"payments"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wPay.Body.Bytes(), &payResp); err != nil {
		t.Fatalf("Failed to unmarshal admin payments: %v", err)
	}
	if payResp.Data.Total != 3 || payResp.Data.TotalRevenue != 450000 {
		t.Fatalf("Expected total=3 and total_revenue=450000 (excluding pending), got total=%d revenue=%.0f",
			payResp.Data.Total, payResp.Data.TotalRevenue)
	}
	if payResp.Data.Payments[0].TripTitle != "Eksplorasi Harau Escrow" {
		t.Fatalf("Expected trip_title populated, got %q", payResp.Data.Payments[0].TripTitle)
	}

	// 4. Filter status=ESCROW_LOCKED -> hanya 2 transaksi
	reqFiltered := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/payments?trip_id="+trip.ID+"&status=ESCROW_LOCKED", nil)
	reqFiltered.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wFiltered := httptest.NewRecorder()
	r.ServeHTTP(wFiltered, reqFiltered)
	if wFiltered.Code != http.StatusOK {
		t.Fatalf("Expected 200 on filtered admin payments, got %d", wFiltered.Code)
	}
	var filtResp struct {
		Data struct {
			Total int `json:"total"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wFiltered.Body.Bytes(), &filtResp); err != nil {
		t.Fatalf("Failed to unmarshal filtered admin payments: %v", err)
	}
	if filtResp.Data.Total != 2 {
		t.Fatalf("Expected 2 ESCROW_LOCKED payments, got %d", filtResp.Data.Total)
	}
}
