package reviews

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/gin-gonic/gin"
)

type mockDestinationLookup struct {
	items map[string]*models.Destination
}

func (m *mockDestinationLookup) FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error) {
	if d, ok := m.items[idOrSlugOrQR]; ok {
		return d, nil
	}
	return nil, nil
}

func TestRepositoryReviewsHybridGPSAndHelpful(t *testing.T) {
	repo := NewInMemoryRepository()
	memRepo := repo.(*inMemoryRepository)

	visitedTime := time.Now().Add(-2 * time.Hour).UTC()
	memRepo.SeedUserStamp("user-gps-1", "dst-ngarai", "Ngarai Sianok", "stamp-ngarai-01", visitedTime)

	// 1. Ulasan pertama dari user yang punya stempel check-in unused -> otomatis Verified GPS
	first, err := repo.CreateReview(models.DestinationReview{
		DestinationID:   "dst-ngarai",
		DestinationName: "Ngarai Sianok",
		UserID:          "user-gps-1",
		UserName:        "Rizky Pratama",
		AuthorBadge:     "Penjelajah Minang",
		Rating:          5,
		ReviewComment:   "Pemandangan tebing Ngarai Sianok pagi ini cerah sekali dan jalur trekking aman.",
		RawText:         "Pemandangan tebing Ngarai Sianok pagi ini cerah sekali dan jalur trekking aman.",
		Tags:            []string{"Cuaca Cerah", "Jalur Aman"},
		CharacterCount:  79,
	})
	if err != nil {
		t.Fatalf("CreateReview pertama gagal: %v", err)
	}
	if !first.IsGPSVerified || first.StempVisitID != "stamp-ngarai-01" || first.VisitedAt == nil {
		t.Fatalf("Ulasan pertama seharusnya terverifikasi GPS dengan stemp_visit_id, dapat: %+v", first)
	}

	// 2. Ulasan kedua dari user yang sama setelah stempel dipakai -> tetap diterima sebagai ulasan reguler
	second, err := repo.CreateReview(models.DestinationReview{
		DestinationID:   "dst-ngarai",
		DestinationName: "Ngarai Sianok",
		UserID:          "user-gps-1",
		UserName:        "Rizky Pratama",
		AuthorBadge:     "Penjelajah Minang",
		Rating:          4,
		ReviewComment:   "Update kondisi sore hari mulai gerimis tipis, parkiran bawah masih cukup lengang.",
		RawText:         "Update kondisi sore hari mulai gerimis tipis, parkiran bawah masih cukup lengang.",
		Tags:            []string{"Gerimis"},
		CharacterCount:  80,
	})
	if err != nil {
		t.Fatalf("CreateReview kedua gagal: %v", err)
	}
	if second.IsGPSVerified || second.StempVisitID != "" {
		t.Fatalf("Ulasan kedua seharusnya tidak memakai ulang stempel yang sudah terpakai: %+v", second)
	}

	// 3. Ulasan dari user tanpa stempel GPS -> berhasil dengan IsGPSVerified = false
	third, err := repo.CreateReview(models.DestinationReview{
		DestinationID:   "dst-ngarai",
		DestinationName: "Ngarai Sianok",
		UserID:          "user-reg-2",
		UserName:        "Siti Rahma",
		AuthorBadge:     "Wisatawan WISGO",
		Rating:          4,
		ReviewComment:   "Suasana asri, banyak warung kuliner hangat di sekitar area pandang utama wisata.",
		RawText:         "Suasana asri, banyak warung kuliner hangat di sekitar area pandang utama wisata.",
		CharacterCount:  79,
	})
	if err != nil {
		t.Fatalf("CreateReview reguler gagal: %v", err)
	}
	if third.IsGPSVerified {
		t.Fatalf("Ulasan tanpa stempel seharusnya tidak berstatus GPS verified")
	}

	// 4. Toggle helpful anti-spam per (review_id, user_id)
	h1, err := repo.ToggleHelpful(first.ID, "user-reg-2")
	if err != nil || h1.HelpfulCount != 1 || !h1.IsHelpful {
		t.Fatalf("Toggle helpful pertama diharapkan count=1 is_helpful=true, dapat: %+v err=%v", h1, err)
	}
	h2, err := repo.ToggleHelpful(first.ID, "user-reg-2")
	if err != nil || h2.HelpfulCount != 0 || h2.IsHelpful {
		t.Fatalf("Toggle helpful kedua oleh user yang sama seharusnya membatalkan vote, dapat: %+v err=%v", h2, err)
	}
	h3, err := repo.ToggleHelpful(first.ID, "user-reg-3")
	if err != nil || h3.HelpfulCount != 1 || !h3.IsHelpful {
		t.Fatalf("Toggle helpful oleh user lain diharapkan count=1, dapat: %+v err=%v", h3, err)
	}

	// 5. Moderasi hide oleh admin menyembunyikan dari list publik tetapi tetap muncul di list admin
	hideFlag := true
	impFlag := true
	modRev, err := repo.ModerateReview(second.ID, ModerateReviewRequest{
		IsHidden:              &hideFlag,
		IsImportant:           &impFlag,
		AdminModerationReason: "Duplikat laporan sore dengan informasi kurang relevan",
	})
	if err != nil || !modRev.IsHidden || !modRev.IsImportant {
		t.Fatalf("ModerateReview gagal memperbarui status: %+v err=%v", modRev, err)
	}

	publicList, summary, err := repo.GetPublicReviews("dst-ngarai")
	if err != nil {
		t.Fatalf("GetPublicReviews gagal: %v", err)
	}
	if len(publicList) != 2 || summary.TotalReviews != 2 || summary.VerifiedCount != 1 {
		t.Fatalf("Ringkasan publik tidak sesuai, len=%d summary=%+v", len(publicList), summary)
	}

	adminList, err := repo.ListAdminReviews("dst-ngarai")
	if err != nil || len(adminList) != 3 {
		t.Fatalf("ListAdminReviews diharapkan 3 item termasuk yang hidden, dapat %d err=%v", len(adminList), err)
	}

	// 6. Hapus ulasan beserta pengiriman notifikasi moderasi
	deleted, err := repo.DeleteReviewWithNotice(third.ID, "Mengandung informasi tidak akurat setelah pengecekan lapangan")
	if err != nil || deleted.ID != third.ID {
		t.Fatalf("DeleteReviewWithNotice gagal: %v", err)
	}
	notices := memRepo.ListNotificationsByUser(third.UserID)
	if len(notices) != 1 || notices[0].NotificationType != "review_moderation" {
		t.Fatalf("Notifikasi moderasi diharapkan tercatat ke user, dapat: %+v", notices)
	}
}

func TestReviewsEndpointsAndAdminModeration(t *testing.T) {
	gin.SetMode(gin.TestMode)

	repo := NewInMemoryRepository()
	memRepo := repo.(*inMemoryRepository)
	memRepo.SeedUserStamp("user-tourist-01", "dst-ngarai", "Ngarai Sianok", "stamp-t1-01", time.Now().Add(-1*time.Hour))

	destLookup := &mockDestinationLookup{
		items: map[string]*models.Destination{
			"dst-ngarai": {
				ID:   "dst-ngarai",
				Name: "Ngarai Sianok",
			},
		},
	}

	svc := NewServiceWithDestinations(repo, destLookup)
	h := NewHandler(svc)

	router := gin.New()
	v1 := router.Group("/api/v1")
	h.RegisterRoutes(v1)

	// 1. Validasi komentar < 30 karakter ditolak 400
	shortPayload := `{"user_id":"user-tourist-01","user_name":"Rizky","rating":5,"review_comment":"Bagus banget tempatnya"}`
	reqShort := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dst-ngarai/reviews", bytes.NewBufferString(shortPayload))
	reqShort.Header.Set("Content-Type", "application/json")
	wShort := httptest.NewRecorder()
	router.ServeHTTP(wShort, reqShort)
	if wShort.Code != http.StatusBadRequest {
		t.Fatalf("Komentar < 30 karakter seharusnya 400, dapat %d: %s", wShort.Code, wShort.Body.String())
	}

	// 2. Bearer token mismatch user_id ditolak 403
	mismatchPayload := `{"user_id":"user-lain","user_name":"Penyusup","rating":5,"review_comment":"Komentar ini cukup panjang lebih dari tiga puluh karakter untuk pengujian."}`
	reqMismatch := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dst-ngarai/reviews", bytes.NewBufferString(mismatchPayload))
	reqMismatch.Header.Set("Content-Type", "application/json")
	reqMismatch.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wMismatch := httptest.NewRecorder()
	router.ServeHTTP(wMismatch, reqMismatch)
	if wMismatch.Code != http.StatusForbidden {
		t.Fatalf("Bearer mismatch seharusnya 403, dapat %d: %s", wMismatch.Code, wMismatch.Body.String())
	}

	// 3. Submit ulasan valid dengan TokenTourist -> 201 & is_gps_verified = true
	validPayload := `{"user_name":"Rizky Pratama","rating":5,"review_comment":"Pemandangan pagi dari Puncak Tabiang Takuruang sungguh memukau dan fasilitas tertata rapi.","tags":["Spot Foto","Fasilitas Bersih","Spot Foto"]}`
	reqValid := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dst-ngarai/reviews", bytes.NewBufferString(validPayload))
	reqValid.Header.Set("Content-Type", "application/json")
	reqValid.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wValid := httptest.NewRecorder()
	router.ServeHTTP(wValid, reqValid)
	if wValid.Code != http.StatusCreated {
		t.Fatalf("Submit ulasan valid seharusnya 201, dapat %d: %s", wValid.Code, wValid.Body.String())
	}

	var createEnv struct {
		Status string `json:"status"`
		Data   struct {
			Review models.DestinationReview `json:"review"`
		} `json:"data"`
	}
	if err := json.Unmarshal(wValid.Body.Bytes(), &createEnv); err != nil {
		t.Fatalf("Gagal parse response create review: %v", err)
	}
	revID := createEnv.Data.Review.ID
	if !createEnv.Data.Review.IsGPSVerified || createEnv.Data.Review.DestinationName != "Ngarai Sianok" || len(createEnv.Data.Review.Tags) != 2 {
		t.Fatalf("Data review tidak sesuai ekspektasi: %+v", createEnv.Data.Review)
	}

	// 4. Toggle helpful endpoint -> 200
	helpfulBody := `{"user_id":"user-tourist-01"}`
	reqHelp := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/"+revID+"/helpful", bytes.NewBufferString(helpfulBody))
	reqHelp.Header.Set("Content-Type", "application/json")
	reqHelp.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wHelp := httptest.NewRecorder()
	router.ServeHTTP(wHelp, reqHelp)
	if wHelp.Code != http.StatusOK {
		t.Fatalf("Toggle helpful seharusnya 200, dapat %d: %s", wHelp.Code, wHelp.Body.String())
	}

	// 5. GET public reviews -> 200 & summary
	reqPub := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dst-ngarai/reviews", nil)
	wPub := httptest.NewRecorder()
	router.ServeHTTP(wPub, reqPub)
	if wPub.Code != http.StatusOK {
		t.Fatalf("GET public reviews seharusnya 200, dapat %d", wPub.Code)
	}

	// 6. RBAC Admin endpoints: tanpa token 401, token tourist 403, token admin_dispar 200
	reqNoAuth := httptest.NewRequest(http.MethodGet, "/api/v1/admin/reviews", nil)
	wNoAuth := httptest.NewRecorder()
	router.ServeHTTP(wNoAuth, reqNoAuth)
	if wNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("GET /admin/reviews tanpa token seharusnya 401, dapat %d", wNoAuth.Code)
	}

	reqTouristAdmin := httptest.NewRequest(http.MethodGet, "/api/v1/admin/reviews", nil)
	reqTouristAdmin.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wTouristAdmin := httptest.NewRecorder()
	router.ServeHTTP(wTouristAdmin, reqTouristAdmin)
	if wTouristAdmin.Code != http.StatusForbidden {
		t.Fatalf("GET /admin/reviews token tourist seharusnya 403, dapat %d", wTouristAdmin.Code)
	}

	// 7. Moderasi hide dengan admin_dispar
	modBody := `{"is_hidden":true,"admin_moderation_reason":"Disembunyikan sementara untuk verifikasi foto laporan"}`
	reqMod := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/reviews/"+revID+"/moderate", bytes.NewBufferString(modBody))
	reqMod.Header.Set("Content-Type", "application/json")
	reqMod.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wMod := httptest.NewRecorder()
	router.ServeHTTP(wMod, reqMod)
	if wMod.Code != http.StatusOK {
		t.Fatalf("PATCH moderate seharusnya 200, dapat %d: %s", wMod.Code, wMod.Body.String())
	}

	// Pastikan review tersembunyi tidak muncul lagi di GET publik
	reqPubAfterHide := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dst-ngarai/reviews", nil)
	wPubAfterHide := httptest.NewRecorder()
	router.ServeHTTP(wPubAfterHide, reqPubAfterHide)
	var pubEnv struct {
		Data DestinationReviewsResponse `json:"data"`
	}
	_ = json.Unmarshal(wPubAfterHide.Body.Bytes(), &pubEnv)
	if pubEnv.Data.Summary.TotalReviews != 0 {
		t.Fatalf("Review tersembunyi seharusnya tidak muncul di endpoint publik, dapat summary=%+v", pubEnv.Data.Summary)
	}

	// 8. Hapus ulasan oleh Pokdarwis tanpa reason -> 400; dengan reason -> 200
	reqDelNoReason := httptest.NewRequest(http.MethodDelete, "/api/v1/admin/reviews/"+revID, bytes.NewBufferString(`{"reason":""}`))
	reqDelNoReason.Header.Set("Content-Type", "application/json")
	reqDelNoReason.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	wDelNoReason := httptest.NewRecorder()
	router.ServeHTTP(wDelNoReason, reqDelNoReason)
	if wDelNoReason.Code != http.StatusBadRequest {
		t.Fatalf("DELETE review tanpa reason seharusnya 400, dapat %d", wDelNoReason.Code)
	}

	reqDelValid := httptest.NewRequest(http.MethodDelete, "/api/v1/admin/reviews/"+revID, bytes.NewBufferString(`{"reason":"Konten ulasan terbukti melanggar pedoman komunitas WISGO"}`))
	reqDelValid.Header.Set("Content-Type", "application/json")
	reqDelValid.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	wDelValid := httptest.NewRecorder()
	router.ServeHTTP(wDelValid, reqDelValid)
	if wDelValid.Code != http.StatusOK {
		t.Fatalf("DELETE review dengan reason oleh Pokdarwis seharusnya 200, dapat %d: %s", wDelValid.Code, wDelValid.Body.String())
	}
}

func TestReviewPhotoURLValidation(t *testing.T) {
	gin.SetMode(gin.TestMode)

	repo := NewInMemoryRepository()
	svc := NewService(repo)
	h := NewHandler(svc)

	router := gin.New()
	v1 := router.Group("/api/v1")
	h.RegisterRoutes(v1)

	postReview := func(photoURL string) *httptest.ResponseRecorder {
		payloadBytes, _ := json.Marshal(map[string]interface{}{
			"user_id":        "user-tourist-01",
			"user_name":      "Rizky",
			"rating":         5,
			"review_comment": "Pemandangan sangat bersih, udara sejuk, dan fasilitas toilet rapi pagi ini.",
			"photo_url":      photoURL,
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dst-ngarai/reviews", bytes.NewReader(payloadBytes))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		return w
	}

	// 1. Tanpa foto (kosong) -> 201
	wEmpty := postReview("")
	if wEmpty.Code != http.StatusCreated {
		t.Fatalf("Tanpa foto seharusnya 201, dapat %d: %s", wEmpty.Code, wEmpty.Body.String())
	}

	// 2. Foto data:image/png;base64 valid -> 201
	validPNG := "data:image/png;base64,iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII="
	wPNG := postReview(validPNG)
	if wPNG.Code != http.StatusCreated {
		t.Fatalf("Data URI PNG valid seharusnya 201, dapat %d: %s", wPNG.Code, wPNG.Body.String())
	}

	// 3. SVG XSS -> 400
	wSVG := postReview("data:image/svg+xml;base64,PHN2Zz48L3N2Zz4=")
	if wSVG.Code != http.StatusBadRequest {
		t.Fatalf("Data URI SVG seharusnya ditolak 400, dapat %d", wSVG.Code)
	}

	// 4. Base64 korup -> 400
	wCorrupt := postReview("data:image/jpeg;base64,!!!bukan-base64!!!")
	if wCorrupt.Code != http.StatusBadRequest {
		t.Fatalf("Base64 korup seharusnya ditolak 400, dapat %d", wCorrupt.Code)
	}

	// 5. Melebihi batas MaxReviewPhotoDataURILen -> 400
	oversized := "data:image/jpeg;base64," + string(bytes.Repeat([]byte("A"), MaxReviewPhotoDataURILen+16))
	wLarge := postReview(oversized)
	if wLarge.Code != http.StatusBadRequest {
		t.Fatalf("Foto melebihi 2 MB seharusnya ditolak 400, dapat %d", wLarge.Code)
	}
}
