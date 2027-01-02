package reviews

import (
	"bytes"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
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

func TestReviewCommentsEndpointsAndAuthorization(t *testing.T) {
	gin.SetMode(gin.TestMode)

	repo := NewInMemoryRepository()
	destLookup := &mockDestinationLookup{
		items: map[string]*models.Destination{
			"dst-harau": {
				ID:   "dst-harau",
				Name: "Lembah Harau",
			},
		},
	}

	svc := NewServiceWithDestinations(repo, destLookup)
	h := NewHandler(svc)

	router := gin.New()
	v1 := router.Group("/api/v1")
	h.RegisterRoutes(v1)

	// Buat ulasan awal pada dst-harau
	rev, err := svc.CreateReview("dst-harau", CreateReviewRequest{
		UserID:        "user-tourist-01",
		UserName:      "Rizky Pratama",
		Rating:        5,
		ReviewComment: "Tebing granit Lembah Harau sangat megah, udara pagi segar dan jalur tertata baik.",
	})
	if err != nil {
		t.Fatalf("CreateReview gagal: %v", err)
	}

	// Token tambahan untuk wisatawan kedua (bukan pemilik komentar pertama)
	otherTouristToken, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "user-tourist-02",
		"name": "Siti Rahma",
		"role": "tourist",
		"jti":  "test-jti-tourist-02",
		"iat":  time.Now().Unix(),
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	if err != nil {
		t.Fatalf("Gagal sign token tourist kedua: %v", err)
	}

	// 1. Pastikan comment_count awal = 0 pada GET /destinations/:id/reviews
	getPublicReviewCommentCount := func() int {
		t.Helper()
		req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dst-harau/reviews", nil)
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("GET public reviews diharapkan 200, dapat %d: %s", w.Code, w.Body.String())
		}
		var env struct {
			Data DestinationReviewsResponse `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &env); err != nil {
			t.Fatalf("Gagal parse response public reviews: %v", err)
		}
		if len(env.Data.Reviews) != 1 {
			t.Fatalf("Diharapkan 1 ulasan, dapat %d", len(env.Data.Reviews))
		}
		return env.Data.Reviews[0].CommentCount
	}

	if cnt := getPublicReviewCommentCount(); cnt != 0 {
		t.Fatalf("comment_count awal seharusnya 0, dapat %d", cnt)
	}

	// 2. Akses POST komentar tanpa JWT -> 401
	reqNoJWT := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/"+rev.ID+"/comments", bytes.NewBufferString(`{"content":"Terima kasih infonya!"}`))
	reqNoJWT.Header.Set("Content-Type", "application/json")
	wNoJWT := httptest.NewRecorder()
	router.ServeHTTP(wNoJWT, reqNoJWT)
	if wNoJWT.Code != http.StatusUnauthorized {
		t.Fatalf("POST comment tanpa JWT seharusnya 401, dapat %d: %s", wNoJWT.Code, wNoJWT.Body.String())
	}

	// 3. Validasi panjang < 3 dan > 500 rune UTF-8 -> 400
	reqTooShort := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/"+rev.ID+"/comments", bytes.NewBufferString(`{"content":"ok"}`))
	reqTooShort.Header.Set("Content-Type", "application/json")
	reqTooShort.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wTooShort := httptest.NewRecorder()
	router.ServeHTTP(wTooShort, reqTooShort)
	if wTooShort.Code != http.StatusBadRequest {
		t.Fatalf("Komentar < 3 karakter seharusnya 400, dapat %d: %s", wTooShort.Code, wTooShort.Body.String())
	}

	tooLongPayload, _ := json.Marshal(map[string]string{
		"content": strings.Repeat("a", MaxReviewCommentCharacters+1),
	})
	reqTooLong := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/"+rev.ID+"/comments", bytes.NewReader(tooLongPayload))
	reqTooLong.Header.Set("Content-Type", "application/json")
	reqTooLong.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wTooLong := httptest.NewRecorder()
	router.ServeHTTP(wTooLong, reqTooLong)
	if wTooLong.Code != http.StatusBadRequest {
		t.Fatalf("Komentar > 500 karakter seharusnya 400, dapat %d: %s", wTooLong.Code, wTooLong.Body.String())
	}

	// 4. Spoofing user_id berbeda dari JWT -> 403
	reqSpoof := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/"+rev.ID+"/comments", bytes.NewBufferString(`{"user_id":"user-palsu","content":"Mencoba menyamar sebagai user lain"}`))
	reqSpoof.Header.Set("Content-Type", "application/json")
	reqSpoof.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wSpoof := httptest.NewRecorder()
	router.ServeHTTP(wSpoof, reqSpoof)
	if wSpoof.Code != http.StatusForbidden {
		t.Fatalf("Spoofing user_id seharusnya ditolak 403, dapat %d: %s", wSpoof.Code, wSpoof.Body.String())
	}

	// 5. review_id tidak ditemukan pada GET & POST -> 404
	reqGet404 := httptest.NewRequest(http.MethodGet, "/api/v1/reviews/rev-tidak-ada/comments", nil)
	wGet404 := httptest.NewRecorder()
	router.ServeHTTP(wGet404, reqGet404)
	if wGet404.Code != http.StatusNotFound {
		t.Fatalf("GET comments review_id tidak ada seharusnya 404, dapat %d", wGet404.Code)
	}

	reqPost404 := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/rev-tidak-ada/comments", bytes.NewBufferString(`{"content":"Apakah akses mobil aman?"}`))
	reqPost404.Header.Set("Content-Type", "application/json")
	reqPost404.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wPost404 := httptest.NewRecorder()
	router.ServeHTTP(wPost404, reqPost404)
	if wPost404.Code != http.StatusNotFound {
		t.Fatalf("POST comment review_id tidak ada seharusnya 404, dapat %d", wPost404.Code)
	}

	// 6. Create komentar sukses (sanitasi HTML + ambil identitas dari JWT) -> 201
	postComment := func(token, content string) CreateReviewCommentResponse {
		t.Helper()
		body, _ := json.Marshal(map[string]string{"content": content})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/reviews/"+rev.ID+"/comments", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", "Bearer "+token)
		w := httptest.NewRecorder()
		router.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("POST comment valid seharusnya 201, dapat %d: %s", w.Code, w.Body.String())
		}
		var env struct {
			Status string                      `json:"status"`
			Data   CreateReviewCommentResponse `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &env); err != nil {
			t.Fatalf("Gagal parse response create comment: %v", err)
		}
		return env.Data
	}

	c1 := postComment(middleware.TokenTourist, "<b>Setuju!</b> <script>alert(1)</script>Pagi jam 7 paling sejuk.")
	if c1.TotalComments != 1 || c1.Comment.UserID != "user-tourist-01" || c1.Comment.UserRole != "tourist" {
		t.Fatalf("Komentar 1 tidak sesuai ekspektasi: %+v", c1)
	}
	if strings.Contains(c1.Comment.Content, "<script>") || strings.Contains(c1.Comment.Content, "<b>") {
		t.Fatalf("Sanitasi plain text gagal membersihkan tag HTML/script: %q", c1.Comment.Content)
	}
	if c1.Comment.UserName == "" {
		t.Fatalf("UserName seharusnya diambil dari klaim JWT, bukan kosong")
	}

	c2 := postComment(otherTouristToken, "Apakah parkiran bus besar muat di dekat Sarasah Bunta?")
	c3 := postComment(middleware.TokenTourist, "Muat kok, ada lapangan parkir luas di dekat gerbang utama.")
	if c3.TotalComments != 3 {
		t.Fatalf("TotalComments setelah 3 komentar seharusnya 3, dapat %d", c3.TotalComments)
	}

	// Pastikan comment_count pada GET /destinations/:id/reviews ikut bertambah jadi 3
	if cnt := getPublicReviewCommentCount(); cnt != 3 {
		t.Fatalf("comment_count di GET /destinations/:id/reviews seharusnya 3, dapat %d", cnt)
	}

	// 7. List komentar publik dengan paginasi limit & offset -> 200
	reqList := httptest.NewRequest(http.MethodGet, "/api/v1/reviews/"+rev.ID+"/comments?limit=2&offset=1", nil)
	wList := httptest.NewRecorder()
	router.ServeHTTP(wList, reqList)
	if wList.Code != http.StatusOK {
		t.Fatalf("GET comments seharusnya 200, dapat %d: %s", wList.Code, wList.Body.String())
	}
	var listEnv struct {
		Status string                 `json:"status"`
		Data   ReviewCommentsResponse `json:"data"`
	}
	if err := json.Unmarshal(wList.Body.Bytes(), &listEnv); err != nil {
		t.Fatalf("Gagal parse response list comments: %v", err)
	}
	if listEnv.Data.ReviewID != rev.ID || listEnv.Data.TotalComments != 3 || len(listEnv.Data.Comments) != 2 {
		t.Fatalf("Paginasi list comments tidak sesuai: %+v", listEnv.Data)
	}

	// 8. DELETE tanpa JWT -> 401
	reqDelNoJWT := httptest.NewRequest(http.MethodDelete, "/api/v1/reviews/"+rev.ID+"/comments/"+c1.Comment.ID, nil)
	wDelNoJWT := httptest.NewRecorder()
	router.ServeHTTP(wDelNoJWT, reqDelNoJWT)
	if wDelNoJWT.Code != http.StatusUnauthorized {
		t.Fatalf("DELETE comment tanpa JWT seharusnya 401, dapat %d", wDelNoJWT.Code)
	}

	// 9. DELETE oleh user lain (bukan pemilik & bukan admin) -> 403
	reqDelOther := httptest.NewRequest(http.MethodDelete, "/api/v1/reviews/"+rev.ID+"/comments/"+c1.Comment.ID, nil)
	reqDelOther.Header.Set("Authorization", "Bearer "+otherTouristToken)
	wDelOther := httptest.NewRecorder()
	router.ServeHTTP(wDelOther, reqDelOther)
	if wDelOther.Code != http.StatusForbidden {
		t.Fatalf("DELETE oleh user lain seharusnya 403, dapat %d: %s", wDelOther.Code, wDelOther.Body.String())
	}

	// 10. DELETE oleh pemilik komentar -> 200 & total_comments turun jadi 2
	reqDelOwner := httptest.NewRequest(http.MethodDelete, "/api/v1/reviews/"+rev.ID+"/comments/"+c1.Comment.ID, nil)
	reqDelOwner.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	wDelOwner := httptest.NewRecorder()
	router.ServeHTTP(wDelOwner, reqDelOwner)
	if wDelOwner.Code != http.StatusOK {
		t.Fatalf("DELETE oleh pemilik seharusnya 200, dapat %d: %s", wDelOwner.Code, wDelOwner.Body.String())
	}
	var delOwnerEnv struct {
		Data DeleteReviewCommentResponse `json:"data"`
	}
	_ = json.Unmarshal(wDelOwner.Body.Bytes(), &delOwnerEnv)
	if delOwnerEnv.Data.TotalComments != 2 {
		t.Fatalf("TotalComments pasca-hapus oleh pemilik seharusnya 2, dapat %d", delOwnerEnv.Data.TotalComments)
	}

	// 11. DELETE oleh admin_dispar (komentar milik tourist lain) -> 200 & total_comments turun jadi 1
	reqDelAdmin := httptest.NewRequest(http.MethodDelete, "/api/v1/reviews/"+rev.ID+"/comments/"+c2.Comment.ID, nil)
	reqDelAdmin.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	wDelAdmin := httptest.NewRecorder()
	router.ServeHTTP(wDelAdmin, reqDelAdmin)
	if wDelAdmin.Code != http.StatusOK {
		t.Fatalf("DELETE oleh admin_dispar seharusnya 200, dapat %d: %s", wDelAdmin.Code, wDelAdmin.Body.String())
	}
	var delAdminEnv struct {
		Data DeleteReviewCommentResponse `json:"data"`
	}
	_ = json.Unmarshal(wDelAdmin.Body.Bytes(), &delAdminEnv)
	if delAdminEnv.Data.TotalComments != 1 {
		t.Fatalf("TotalComments pasca-hapus oleh admin_dispar seharusnya 1, dapat %d", delAdminEnv.Data.TotalComments)
	}

	// 12. DELETE oleh pokdarwis (komentar milik tourist) -> 200 & total_comments turun jadi 0
	reqDelPokdarwis := httptest.NewRequest(http.MethodDelete, "/api/v1/reviews/"+rev.ID+"/comments/"+c3.Comment.ID, nil)
	reqDelPokdarwis.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	wDelPokdarwis := httptest.NewRecorder()
	router.ServeHTTP(wDelPokdarwis, reqDelPokdarwis)
	if wDelPokdarwis.Code != http.StatusOK {
		t.Fatalf("DELETE oleh pokdarwis seharusnya 200, dapat %d: %s", wDelPokdarwis.Code, wDelPokdarwis.Body.String())
	}
	var delPokEnv struct {
		Data DeleteReviewCommentResponse `json:"data"`
	}
	_ = json.Unmarshal(wDelPokdarwis.Body.Bytes(), &delPokEnv)
	if delPokEnv.Data.TotalComments != 0 {
		t.Fatalf("TotalComments pasca-hapus oleh pokdarwis seharusnya 0, dapat %d", delPokEnv.Data.TotalComments)
	}

	// Pastikan komentar yang sudah hidden tidak bisa dihapus ulang (404) & comment_count kembali 0
	reqDelAgain := httptest.NewRequest(http.MethodDelete, "/api/v1/reviews/"+rev.ID+"/comments/"+c3.Comment.ID, nil)
	reqDelAgain.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	wDelAgain := httptest.NewRecorder()
	router.ServeHTTP(wDelAgain, reqDelAgain)
	if wDelAgain.Code != http.StatusNotFound {
		t.Fatalf("DELETE komentar yang sudah dihapus seharusnya 404, dapat %d", wDelAgain.Code)
	}
	if cnt := getPublicReviewCommentCount(); cnt != 0 {
		t.Fatalf("comment_count di GET /destinations/:id/reviews setelah semua dihapus seharusnya 0, dapat %d", cnt)
	}
}

func TestReviewComments_AdminUtamaAndHiddenReviewGuards(t *testing.T) {
	repo := NewInMemoryRepository()
	svc := NewService(repo)

	rev, err := svc.CreateReview("dst-hidden-guard", CreateReviewRequest{
		UserID:        "usr-owner",
		UserName:      "Pemilik Ulasan",
		Rating:        5,
		ReviewComment: "Lokasi sangat bersih dan nyaman untuk keluarga di akhir pekan.",
	})
	if err != nil {
		t.Fatalf("CreateReview gagal: %v", err)
	}
	created, err := svc.CreateReviewComment(rev.ID, "usr-commenter", "Penanggap", "tourist", CreateReviewCommentRequest{
		UserID:  "usr-commenter",
		Content: "Terima kasih infonya!",
	})
	if err != nil {
		t.Fatalf("CreateReviewComment gagal: %v", err)
	}

	// admin_utama harus diizinkan menghapus komentar (selaras dengan mobile UI)
	delResp, err := svc.DeleteReviewComment(rev.ID, created.Comment.ID, "usr-admin-utama", "admin_utama")
	if err != nil {
		t.Fatalf("DeleteReviewComment oleh admin_utama seharusnya sukses, dapat error: %v", err)
	}
	if delResp.TotalComments != 0 {
		t.Fatalf("TotalComments seharusnya 0, dapat %d", delResp.TotalComments)
	}

	// Ulasan yang disembunyikan moderasi tidak boleh bisa dilist maupun dikomentari lagi
	hide := true
	if _, err := svc.ModerateReview(rev.ID, ModerateReviewRequest{
		IsHidden:              &hide,
		AdminModerationReason: "Disembunyikan moderasi untuk verifikasi",
	}); err != nil {
		t.Fatalf("ModerateReview hide gagal: %v", err)
	}
	if _, err := svc.ListReviewComments(rev.ID, 20, 0); !errors.Is(err, ErrReviewNotFound) {
		t.Fatalf("ListReviewComments pada ulasan hidden seharusnya ErrReviewNotFound, dapat %v", err)
	}
	if _, err := svc.CreateReviewComment(rev.ID, "usr-commenter", "Penanggap", "tourist", CreateReviewCommentRequest{
		UserID:  "usr-commenter",
		Content: "Seharusnya ditolak",
	}); !errors.Is(err, ErrReviewNotFound) {
		t.Fatalf("CreateReviewComment pada ulasan hidden seharusnya ErrReviewNotFound, dapat %v", err)
	}
}
