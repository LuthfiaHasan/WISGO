package destination

import (
	"bytes"
	"encoding/base64"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

func setupTestRouter() *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	service := NewService(repo)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	handler := NewHandler(service, cache)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)
	handler.RegisterPublicShareRoutes(r)

	return r
}

func TestDestinationSuite(t *testing.T) {
	r := setupTestRouter()

	t.Run("TC-01: GET /api/v1/destinations mengembalikan minimal 20 destinasi Sumbar", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var list []models.Destination
		if err := json.Unmarshal(rec.Body.Bytes(), &list); err != nil {
			t.Fatalf("failed to decode response: %v", err)
		}
		if len(list) < 20 {
			t.Fatalf("expected at least 20 seeded destinations, got %d", len(list))
		}
	})

	t.Run("TC-02: Kalkulasi Jarak Spasial GPS Mengurutkan Jam Gadang Terdekat dari Bukittinggi", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations?lat=-0.30519&lng=100.36947", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var list []models.Destination
		_ = json.Unmarshal(rec.Body.Bytes(), &list)
		if len(list) == 0 || list[0].Slug != "jam-gadang-bukittinggi" {
			t.Fatalf("expected jam-gadang-bukittinggi as nearest #1 destination, got %+v", list[0].Slug)
		}
		if list[0].DistanceKm > 1.0 {
			t.Fatalf("expected distance <= 1.0 km, got %v", list[0].DistanceKm)
		}
	})

	t.Run("TC-03: GET /api/v1/destinations/:id memuat 4 Statistik + 5 Indikator Medan + Tips + Tarif Perda", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/lembah-harau?lat=-0.9471&lng=100.4172", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var detail models.Destination
		if err := json.Unmarshal(rec.Body.Bytes(), &detail); err != nil {
			t.Fatalf("failed to decode detail: %v", err)
		}
		if detail.MedanIndicator == nil {
			t.Fatal("expected MedanIndicator (5 Indikator Medan) to be present")
		}
		if len(detail.Tips) == 0 {
			t.Fatal("expected LocalTips (Kartu Tips Menjaga Tempat) to be present")
		}
		if len(detail.Tariffs) == 0 {
			t.Fatal("expected OfficialTariffs (Tabel Fair-Price Perda) to be present")
		}
	})

	t.Run("TC-04: GET /api/v1/destinations/:id/tariffs & /offline-bundle berfungsi untuk FE-1 & FE-2", func(t *testing.T) {
		reqTariff := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/tariffs", nil)
		recTariff := httptest.NewRecorder()
		r.ServeHTTP(recTariff, reqTariff)
		if recTariff.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on /tariffs, got %d", recTariff.Code)
		}

		reqOffline := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-004/offline-bundle", nil)
		recOffline := httptest.NewRecorder()
		r.ServeHTTP(recOffline, reqOffline)
		if recOffline.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on /offline-bundle, got %d", recOffline.Code)
		}

		var bundleRes OfflineBundleResponse
		_ = json.Unmarshal(recOffline.Body.Bytes(), &bundleRes)
		if len(bundleRes.EmergencyContacts) == 0 {
			t.Fatal("expected emergency_contacts to be included in offline-bundle")
		}
		if bundleRes.EmergencyCallProtocol == nil || bundleRes.EmergencyCallProtocol.NationalEmergency == "" {
			t.Fatal("expected emergency_call_protocol to be configured in offline-bundle")
		}
	})

	t.Run("TC-05: POST /api/v1/admin/destinations menolak request tanpa Bearer Token (401 Unauthorized)", func(t *testing.T) {
		body := []byte(`{"name":"Destinasi Tanpa Token"}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBuffer(body))
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized, got %d", rec.Code)
		}
	})

	t.Run("TC-06: PUT /api/v1/admin/destinations/:id menolak Role Tourist (403 Forbidden)", func(t *testing.T) {
		body := []byte(`{"crowd_level":"Sepi"}`)
		req := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-001", bytes.NewBuffer(body))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden for role tourist, got %d", rec.Code)
		}
	})

	t.Run("TC-07: POST & PUT /api/v1/admin/destinations dengan Token Admin Dispar (FS-1) berhasil", func(t *testing.T) {
		createBody := []byte(`{"name":"Tabek Patah Tanah Datar","category":"Alam & Tebing","city_regency":"Kab. Tanah Datar","estimated_cost":10000}`)
		reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBuffer(createBody))
		reqCreate.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recCreate := httptest.NewRecorder()
		r.ServeHTTP(recCreate, reqCreate)

		if recCreate.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created, got %d", recCreate.Code)
		}

		updateBody := []byte(`{"crowd_level":"Ramai","medan_indicator":{"vehicle_access":"Mobil & Bus Pariwisata OK","trekking_level":"Datar / Mudah","cellular_signal":"4G Kuat","facilities":"Toilet & Musala Lengkap","guide_need":"Mandiri"}}`)
		reqUpdate := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-001", bytes.NewBuffer(updateBody))
		reqUpdate.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recUpdate := httptest.NewRecorder()
		r.ServeHTTP(recUpdate, reqUpdate)

		if recUpdate.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on CMS update, got %d", recUpdate.Code)
		}
	})

	t.Run("TC-08: PUT /api/v1/admin/destinations/:id/tariffs berhasil sinkronisasi Tarif Perda", func(t *testing.T) {
		tariffBody := []byte(`{"tariffs":[{"item_name":"Tiket Masuk Resmi Perda Baru","category":"tiket","price":15000,"unit":"per orang","regulation_ref":"Perda Sumbar Terbaru 2026"}]}`)
		req := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-001/tariffs", bytes.NewBuffer(tariffBody))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on tariff sync, got %d", rec.Code)
		}
	})

	t.Run("TC-09: POST /api/v1/destinations/hidden-gem berhasil diinput oleh Wisatawan (Role Tourist)", func(t *testing.T) {
		hiddenGemPayload := []byte(`{
			"name": "Air Terjun Lubuk Hitam",
			"city_regency": "Kota Padang",
			"description": "Air terjun alami tiga tingkat yang tersembunyi di perbukitan Bungus Teluk Kabung.",
			"latitude": -1.025,
			"longitude": 100.415,
			"tips_menjaga": "Bawa kantong sampah sendiri dan dilarang membuat api unggun di area hutan lindung.",
			"vehicle_access": "Hanya Motor / Jalan Kaki",
			"cellular_signal": "Blank Spot",
			"trekking_level": "Curam / Ekstrem"
		}`)

		req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(hiddenGemPayload))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for tourist hidden gem, got %d: %s", rec.Code, rec.Body.String())
		}

		var res struct {
			Status  string             `json:"status"`
			Message string             `json:"message"`
			Data    models.Destination `json:"data"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to parse response: %v", err)
		}

		if !res.Data.IsHiddenGem {
			t.Fatal("expected IsHiddenGem to be true")
		}
		if res.Data.VerificationStatus != "pending" {
			t.Fatalf("expected VerificationStatus 'pending', got '%s'", res.Data.VerificationStatus)
		}
		if res.Data.Category != "Hidden Gem" {
			t.Fatalf("expected Category 'Hidden Gem', got '%s'", res.Data.Category)
		}
		if len(res.Data.Tips) == 0 {
			t.Fatal("expected Tips Menjaga to be auto-populated")
		}
		if res.Data.MedanIndicator == nil || res.Data.MedanIndicator.CellularSignal != "Blank Spot" {
			t.Fatal("expected MedanIndicator cellular_signal to be 'Blank Spot'")
		}
	})

	t.Run("TC-10: Kurasi & Verifikasi Input Hidden Gem oleh Admin Dispar", func(t *testing.T) {
		// 1. Wisatawan mencoba verifikasi sendiri -> Ditolak 403 Forbidden
		verifyPayload := []byte(`{"status":"approved"}`)
		reqTouristVerify := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/dest-021/verify", bytes.NewBuffer(verifyPayload))
		reqTouristVerify.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		recTouristVerify := httptest.NewRecorder()
		r.ServeHTTP(recTouristVerify, reqTouristVerify)

		if recTouristVerify.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden for tourist verify, got %d", recTouristVerify.Code)
		}

		// 2. Admin Dispar melihat daftar pending
		reqPending := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/pending", nil)
		reqPending.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recPending := httptest.NewRecorder()
		r.ServeHTTP(recPending, reqPending)

		if recPending.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on admin pending list, got %d", recPending.Code)
		}

		// 3. Admin Dispar menyetujui destinasi hidden gem -> 200 OK
		reqAdminVerify := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/dest-021/verify", bytes.NewBuffer(verifyPayload))
		reqAdminVerify.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recAdminVerify := httptest.NewRecorder()
		r.ServeHTTP(recAdminVerify, reqAdminVerify)

		if recAdminVerify.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on admin verify, got %d: %s", recAdminVerify.Code, recAdminVerify.Body.String())
		}

		var verifyRes struct {
			Status  string             `json:"status"`
			Message string             `json:"message"`
			Data    models.Destination `json:"data"`
		}
		_ = json.Unmarshal(recAdminVerify.Body.Bytes(), &verifyRes)
		if verifyRes.Data.VerificationStatus != "verified" {
			t.Fatalf("expected VerificationStatus 'verified' after admin approval, got '%s'", verifyRes.Data.VerificationStatus)
		}
	})

	t.Run("TC-11: GET /api/v1/categories mengembalikan 5 Master Categories & Auto-Category Mapping", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/categories", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var resp CategoriesResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
			t.Fatalf("failed to decode categories: %v", err)
		}

		if resp.Total != 5 || len(resp.Categories) != 5 {
			t.Fatalf("expected 5 canonical categories, got total=%d len=%d", resp.Total, len(resp.Categories))
		}

		expectedIDs := map[string]bool{
			"cat-alam-geopark":  false,
			"cat-budaya-nagari": false,
			"cat-hidden-gem":    false,
			"cat-religi":        false,
			"cat-kuliner":       false,
		}

		for _, c := range resp.Categories {
			if _, exists := expectedIDs[c.ID]; exists {
				expectedIDs[c.ID] = true
			}
			if c.DestinationCount <= 0 {
				t.Fatalf("expected positive destination count for category %s, got %d", c.ID, c.DestinationCount)
			}
		}

		for id, found := range expectedIDs {
			if !found {
				t.Fatalf("category %s not found in response", id)
			}
		}

		// Filter by category_id pada /destinations
		reqFilter := httptest.NewRequest(http.MethodGet, "/api/v1/destinations?category_id=cat-religi", nil)
		recFilter := httptest.NewRecorder()
		r.ServeHTTP(recFilter, reqFilter)

		if recFilter.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on category_id filter, got %d", recFilter.Code)
		}

		var filtered []models.Destination
		_ = json.Unmarshal(recFilter.Body.Bytes(), &filtered)
		if len(filtered) == 0 {
			t.Fatal("expected at least 1 destination for cat-religi")
		}
		for _, d := range filtered {
			if d.CategoryID != "cat-religi" {
				t.Fatalf("expected CategoryID 'cat-religi', got '%s'", d.CategoryID)
			}
		}
	})

	t.Run("TC-12: GET /api/v1/destinations/:id menyajikan cuaca real-time & weather_status per kota/kabupaten", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var dest models.Destination
		if err := json.Unmarshal(rec.Body.Bytes(), &dest); err != nil {
			t.Fatalf("failed to decode destination: %v", err)
		}

		if dest.WeatherStatus == "" {
			t.Fatal("expected weather_status to be non-empty")
		}
		if dest.Weather == nil {
			t.Fatal("expected Weather object to be populated")
		}
		if dest.Weather.CityRegency != dest.CityRegency {
			t.Fatalf("expected weather city '%s', got '%s'", dest.CityRegency, dest.Weather.CityRegency)
		}
		if dest.Weather.TemperatureC <= 0 {
			t.Fatalf("expected positive temperature, got %d", dest.Weather.TemperatureC)
		}
		if dest.Weather.Forecast == "" {
			t.Fatal("expected forecast to be non-empty")
		}
	})

	t.Run("TC-13: Validasi Sesi & Penolakan Usulan Hidden Gem Anonim", func(t *testing.T) {
		payload := []byte(`{
			"name": "Lembah Harau View Point Rahasia",
			"city_regency": "Kabupaten Lima Puluh Kota",
			"description": "Tebing tersembunyi dengan pemandangan lembah memukau.",
			"latitude": -0.098,
			"longitude": 100.672
		}`)

		// 1. Submit tanpa Bearer token dan tanpa user_id -> 400 Bad Request
		reqAnon := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(payload))
		reqAnon.Header.Set("Content-Type", "application/json")
		recAnon := httptest.NewRecorder()
		r.ServeHTTP(recAnon, reqAnon)

		if recAnon.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request for anonymous hidden gem submission, got %d: %s", recAnon.Code, recAnon.Body.String())
		}

		// 2. Submit dengan invalid token -> 401 Unauthorized
		reqInvalidToken := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(payload))
		reqInvalidToken.Header.Set("Authorization", "Bearer invalid-random-token")
		reqInvalidToken.Header.Set("Content-Type", "application/json")
		recInvalidToken := httptest.NewRecorder()
		r.ServeHTTP(recInvalidToken, reqInvalidToken)

		if recInvalidToken.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized for invalid token, got %d: %s", recInvalidToken.Code, recInvalidToken.Body.String())
		}

		// 3. Submit dengan user_id valid di payload -> 201 Created
		userPayload := []byte(`{
			"user_id": "usr-001",
			"name": "Lembah Harau View Point Rahasia Terverifikasi",
			"city_regency": "Kabupaten Lima Puluh Kota",
			"description": "Tebing tersembunyi dengan pemandangan lembah memukau.",
			"latitude": -0.098,
			"longitude": 100.672
		}`)
		reqUser := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(userPayload))
		reqUser.Header.Set("Content-Type", "application/json")
		recUser := httptest.NewRecorder()
		r.ServeHTTP(recUser, reqUser)

		if recUser.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for hidden gem with user_id, got %d: %s", recUser.Code, recUser.Body.String())
		}
	})

	t.Run("TC-14: Meja Kurasi Usulan Destinasi Wisatawan (Tabel new_tour: List, Create, Approve, Reject & Merge)", func(t *testing.T) {
		// 1. GET /api/v1/destinations/new-tours
		reqList := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/new-tours", nil)
		recList := httptest.NewRecorder()
		r.ServeHTTP(recList, reqList)
		if recList.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET /destinations/new-tours, got %d", recList.Code)
		}

		// 2. POST /api/v1/destinations/new-tours
		createBody := []byte(`{
			"name": "Air Terjun Sarasah Barasok",
			"category": "Hidden Gem",
			"city_regency": "Kab. Lima Puluh Kota",
			"description": "Air terjun bertingkat dengan kabut embun pagi di lembah Harau.",
			"latitude": -0.1012,
			"longitude": 100.6731,
			"tips_menjaga": "Jangan membuang plastik dan tetap di jalur setapak Pokdarwis.",
			"submitter_name": "Ilham Fathoni",
			"submitter_phone": "6281234567890",
			"is_sensitive": true
		}`)
		reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/new-tours", bytes.NewBuffer(createBody))
		reqCreate.Header.Set("Content-Type", "application/json")
		recCreate := httptest.NewRecorder()
		r.ServeHTTP(recCreate, reqCreate)
		if recCreate.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /destinations/new-tours, got %d: %s", recCreate.Code, recCreate.Body.String())
		}

		// 3. PUT /api/v1/admin/new-tours/nt-002/approve -> mempromosikan ke destinations
		reqApprove := httptest.NewRequest(http.MethodPut, "/api/v1/admin/new-tours/nt-002/approve", nil)
		reqApprove.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recApprove := httptest.NewRecorder()
		r.ServeHTTP(recApprove, reqApprove)
		if recApprove.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on PUT /admin/new-tours/nt-002/approve, got %d: %s", recApprove.Code, recApprove.Body.String())
		}

		// 4. POST /api/v1/admin/new-tours/merge -> menggabungkan nt-001 dan nt-003
		mergeBody := []byte(`{
			"submission_ids": ["nt-001", "nt-003"],
			"primary_data_submission_id": "nt-001",
			"cover_photo_submission_id": "nt-003",
			"custom_name": "Air Terjun Sarasah Murai Harau"
		}`)
		reqMerge := httptest.NewRequest(http.MethodPost, "/api/v1/admin/new-tours/merge", bytes.NewBuffer(mergeBody))
		reqMerge.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqMerge.Header.Set("Content-Type", "application/json")
		recMerge := httptest.NewRecorder()
		r.ServeHTTP(recMerge, reqMerge)
		if recMerge.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on POST /admin/new-tours/merge, got %d: %s", recMerge.Code, recMerge.Body.String())
		}
	})

	t.Run("TC-15: Kartu Foto Berbagi Lokasi Wisata Tanpa Link (Kartu Kiri: JSON, SVG, & PNG)", func(t *testing.T) {
		// 1. GET /api/v1/destinations/dest-001/share-card (JSON + Data URI Gambar)
		reqJSON := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/share-card", nil)
		recJSON := httptest.NewRecorder()
		r.ServeHTTP(recJSON, reqJSON)
		if recJSON.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET /destinations/dest-001/share-card, got %d: %s", recJSON.Code, recJSON.Body.String())
		}
		if !bytes.Contains(recJSON.Body.Bytes(), []byte("Lembah Harau")) ||
			!bytes.Contains(recJSON.Body.Bytes(), []byte("Diusulkan oleh: Budi")) ||
			!bytes.Contains(recJSON.Body.Bytes(), []byte("Jelajahi tanpa sinyal di WISGO")) {
			t.Fatalf("expected destination share card fields in JSON, got: %s", recJSON.Body.String())
		}

		// 2. GET /api/v1/destinations/dest-001/share-card.svg (Gambar Poster SVG Langsung)
		reqSVG := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/share-card.svg", nil)
		recSVG := httptest.NewRecorder()
		r.ServeHTTP(recSVG, reqSVG)
		if recSVG.Code != http.StatusOK || !bytes.Contains(recSVG.Body.Bytes(), []byte("<svg")) {
			t.Fatalf("expected valid SVG image on /share-card.svg, got status=%d", recSVG.Code)
		}

		// 3. GET /api/v1/destinations/dest-001/share-card.png (Gambar Poster PNG Langsung)
		reqPNG := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/share-card.png", nil)
		recPNG := httptest.NewRecorder()
		r.ServeHTTP(recPNG, reqPNG)
		if recPNG.Code != http.StatusOK || len(recPNG.Body.Bytes()) < 100 {
			t.Fatalf("expected valid PNG image on /share-card.png, got status=%d len=%d", recPNG.Code, len(recPNG.Body.Bytes()))
		}
	})

	t.Run("TC-16: Kartu Foto Jejak Petualanganku Tanpa Link (Kartu Kanan: Peta Sumbar, 3 Statistik, SVG, & PNG)", func(t *testing.T) {
		// 1. POST /api/v1/gamification/share-card
		body := []byte(`{
			"user_id": "usr-001",
			"full_name": "Latifa Keysha",
			"level_number": 4,
			"visited_locations_count": 14,
			"visited_regencies_count": 6,
			"favorite_category": "Alam"
		}`)
		reqPost := httptest.NewRequest(http.MethodPost, "/api/v1/gamification/share-card", bytes.NewBuffer(body))
		reqPost.Header.Set("Content-Type", "application/json")
		recPost := httptest.NewRecorder()
		r.ServeHTTP(recPost, reqPost)
		if recPost.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /gamification/share-card, got %d: %s", recPost.Code, recPost.Body.String())
		}
		if !bytes.Contains(recPost.Body.Bytes(), []byte("Latifa Keysha")) ||
			!bytes.Contains(recPost.Body.Bytes(), []byte("Penjelajah Lv. 4")) ||
			!bytes.Contains(recPost.Body.Bytes(), []byte("Jejak Petualanganku")) ||
			!bytes.Contains(recPost.Body.Bytes(), []byte("ANTI_OVERLAP_REPULSION")) {
			t.Fatalf("expected explorer footprint fields & anti-overlap policy in JSON, got: %s", recPost.Body.String())
		}

		// Verifikasi matematis: tidak ada 2 pin atau 2 cluster yang saling menindih (dempet)
		var postWrapper struct {
			Data ExplorerFootprintShareResponse `json:"data"`
		}
		if err := json.Unmarshal(recPost.Body.Bytes(), &postWrapper); err != nil {
			t.Fatalf("failed to decode footprint response: %v", err)
		}
		if len(postWrapper.Data.MapClusters) == 0 {
			t.Fatal("expected non-empty anti-overlap map_clusters")
		}
		for i := 0; i < len(postWrapper.Data.MapClusters); i++ {
			for j := i + 1; j < len(postWrapper.Data.MapClusters); j++ {
				dx := float64(postWrapper.Data.MapClusters[j].CanvasX - postWrapper.Data.MapClusters[i].CanvasX)
				dy := float64(postWrapper.Data.MapClusters[j].CanvasY - postWrapper.Data.MapClusters[i].CanvasY)
				if dx*dx+dy*dy < 40.0*40.0 {
					t.Fatalf("expected map clusters to be non-overlapping (>= 40px apart), got %+v and %+v",
						postWrapper.Data.MapClusters[i], postWrapper.Data.MapClusters[j])
				}
			}
		}

		// 2. GET /api/v1/gamification/share-card.svg (Gambar Poster Peta Sumbar SVG Langsung)
		reqSVG := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/share-card.svg?full_name=Latifa+Keysha", nil)
		recSVG := httptest.NewRecorder()
		r.ServeHTTP(recSVG, reqSVG)
		if recSVG.Code != http.StatusOK || !bytes.Contains(recSVG.Body.Bytes(), []byte("Jejak Petualanganku")) {
			t.Fatalf("expected valid SVG image on /gamification/share-card.svg, got status=%d", recSVG.Code)
		}
	})

	t.Run("TC-17: Sistem Pelaporan & Penutupan Lokasi Wisata Akibat Bencana (Galodo / Banjir) + Re-Open", func(t *testing.T) {
		// 1. Wisatawan melaporkan dest-015 tertutup karena GALODO
		reportPayload := []byte(`{
			"user_id": "usr-001",
			"reporter_name": "Budi Santoso",
			"closure_reason": "GALODO",
			"description": "Air terjun sudah tertutup material batu besar karena banjir bandang galodo, tidak bisa dikunjungi lagi.",
			"is_permanent": true
		}`)
		reqReport := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dest-015/report-closed", bytes.NewBuffer(reportPayload))
		reqReport.Header.Set("Content-Type", "application/json")
		recReport := httptest.NewRecorder()
		r.ServeHTTP(recReport, reqReport)

		if recReport.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /destinations/dest-015/report-closed, got %d: %s", recReport.Code, recReport.Body.String())
		}

		var createdRes struct {
			ClosureReport models.DestinationClosureReport `json:"closure_report"`
		}
		_ = json.Unmarshal(recReport.Body.Bytes(), &createdRes)
		reportID := createdRes.ClosureReport.ID
		if reportID == "" || createdRes.ClosureReport.Status != "PENDING_REVIEW" {
			t.Fatalf("expected PENDING_REVIEW closure report, got %+v", createdRes.ClosureReport)
		}

		// 2. Admin Dispar me-review & menyetujui penutupan lokasi (Approve)
		approvePayload := []byte(`{"admin_notes": "Diverifikasi tim BPBD: Lokasi resmi ditutup dari WISGO karena dampak galodo."}`)
		reqApprove := httptest.NewRequest(http.MethodPost, "/api/v1/admin/closure-reports/"+reportID+"/approve", bytes.NewBuffer(approvePayload))
		reqApprove.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqApprove.Header.Set("Content-Type", "application/json")
		recApprove := httptest.NewRecorder()
		r.ServeHTTP(recApprove, reqApprove)

		if recApprove.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on POST /admin/closure-reports/%s/approve, got %d: %s", reportID, recApprove.Code, recApprove.Body.String())
		}

		// 3. Pastikan dest-015 OTOMATIS HILANG (tertutup) dari katalog publik GET /api/v1/destinations
		reqList := httptest.NewRequest(http.MethodGet, "/api/v1/destinations", nil)
		recList := httptest.NewRecorder()
		r.ServeHTTP(recList, reqList)
		var publicList []models.Destination
		_ = json.Unmarshal(recList.Body.Bytes(), &publicList)
		for _, d := range publicList {
			if d.ID == "dest-015" {
				t.Fatal("expected dest-015 to be hidden from public /api/v1/destinations after closure approval")
			}
		}

		// 4. Admin membuka kembali (Re-Open) lokasi setelah selesai direvitalisasi
		reqReopen := httptest.NewRequest(http.MethodPost, "/api/v1/admin/closure-reports/"+reportID+"/reopen", nil)
		reqReopen.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recReopen := httptest.NewRecorder()
		r.ServeHTTP(recReopen, reqReopen)
		if recReopen.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on POST /admin/closure-reports/%s/reopen, got %d: %s", reportID, recReopen.Code, recReopen.Body.String())
		}

		// 5. Pastikan dest-015 tampil kembali di GET /api/v1/destinations
		reqListAfter := httptest.NewRequest(http.MethodGet, "/api/v1/destinations", nil)
		recListAfter := httptest.NewRecorder()
		r.ServeHTTP(recListAfter, reqListAfter)
		var listAfter []models.Destination
		_ = json.Unmarshal(recListAfter.Body.Bytes(), &listAfter)
		foundReopened := false
		for _, d := range listAfter {
			if d.ID == "dest-015" {
				foundReopened = true
				break
			}
		}
		if !foundReopened {
			t.Fatal("expected dest-015 to reappear in public /api/v1/destinations after reopen")
		}
	})

	t.Run("TC-18: Sinkronisasi 3 Tab Detail Destinasi (5 Chip Fasilitas, Sub-Note Tarif Perda, & Proteksi 403 Ulasan Terkunci)", func(t *testing.T) {
		// 1. GET /api/v1/destinations/dest-001 harus memiliki facilities_list (5 chip), terrain_note, sub_note tarif, & reviews
		reqDetail := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001", nil)
		recDetail := httptest.NewRecorder()
		r.ServeHTTP(recDetail, reqDetail)
		if recDetail.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET /destinations/dest-001, got %d", recDetail.Code)
		}
		bodyBytes := recDetail.Body.Bytes()
		if !bytes.Contains(bodyBytes, []byte("Tempat Parkir Luas Tepi Tebing")) ||
			!bytes.Contains(bodyBytes, []byte("Sentra UMKM Makanan")) ||
			!bytes.Contains(bodyBytes, []byte("Akses seluruh titik air terjun Sarasah")) ||
			!bytes.Contains(bodyBytes, []byte("Hendri Saputra")) {
			t.Fatalf("expected enriched 3-tab fields in GET /destinations/dest-001, got: %s", string(bodyBytes))
		}

		// 2. User yang BELUM Check-In GPS atau belum selesai Open Trip mencoba kirim ulasan -> 403 Forbidden (Ulasan Terkunci)
		unverifiedReview := []byte(`{
			"user_id": "usr-belum-kunjung-77",
			"reviewer_name": "Tamu Belum Berkunjung",
			"rating": 5,
			"comment": "Coba kirim ulasan sebelum check-in GPS"
		}`)
		reqLocked := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dest-001/reviews", bytes.NewBuffer(unverifiedReview))
		reqLocked.Header.Set("Content-Type", "application/json")
		recLocked := httptest.NewRecorder()
		r.ServeHTTP(recLocked, reqLocked)
		if recLocked.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden for locked review, got %d: %s", recLocked.Code, recLocked.Body.String())
		}

		// 3. User yang SUDAH menyelesaikan Open Trip / Check-In GPS mengirim ulasan -> 201 Created
		verifiedReview := []byte(`{
			"user_id": "usr-tourist-01",
			"reviewer_name": "Doni Pratama",
			"rating": 5,
			"comment": "Setelah selesai Open Trip Harau, fasilitas parkir dan gazebo tepi sungai benar-benar nyaman!"
		}`)
		reqUnlocked := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dest-001/reviews", bytes.NewBuffer(verifiedReview))
		reqUnlocked.Header.Set("Content-Type", "application/json")
		recUnlocked := httptest.NewRecorder()
		r.ServeHTTP(recUnlocked, reqUnlocked)
		if recUnlocked.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for verified explorer review, got %d: %s", recUnlocked.Code, recUnlocked.Body.String())
		}
	})

	t.Run("TC-19: Jejak WISGO Stiker Transparan PNG, 4 Chip Fasilitas, Toggle QR, Upload Foto, Preset, & Riwayat Cloud", func(t *testing.T) {
		// 1. Kartu Penuh (full_card) dengan 4 chip Fasilitas Tersedia & QR Aktif
		reqFull := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/share-card?mode=full_card&show_qr_code=true&proposer_name=fia", nil)
		recFull := httptest.NewRecorder()
		r.ServeHTTP(recFull, reqFull)
		if recFull.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET full_card share-card, got %d: %s", recFull.Code, recFull.Body.String())
		}
		var fullResp struct {
			Data DestinationShareCardResponse `json:"data"`
		}
		if err := json.Unmarshal(recFull.Body.Bytes(), &fullResp); err != nil {
			t.Fatalf("failed to decode full_card response: %v", err)
		}
		if fullResp.Data.Mode != "full_card" || fullResp.Data.IsTransparent || !fullResp.Data.ShowQRCode {
			t.Fatalf("unexpected full_card flags: mode=%s transparent=%v qr=%v", fullResp.Data.Mode, fullResp.Data.IsTransparent, fullResp.Data.ShowQRCode)
		}
		if len(fullResp.Data.Facilities) != 4 {
			t.Fatalf("expected 4 facility chips (Parkir, Musholla, Toilet, Spot Foto), got %d: %+v", len(fullResp.Data.Facilities), fullResp.Data.Facilities)
		}
		if fullResp.Data.ProposerDisplay != "Diusulkan oleh: fia" {
			t.Fatalf("expected proposer 'Diusulkan oleh: fia', got %q", fullResp.Data.ProposerDisplay)
		}

		// 2. Stiker Transparan (PNG) dengan QR Kode Mati -> verifikasi pixel sudut benar-benar alpha == 0
		reqStickerPNG := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/share-card.png?mode=transparent_sticker&show_qr_code=false", nil)
		recStickerPNG := httptest.NewRecorder()
		r.ServeHTTP(recStickerPNG, reqStickerPNG)
		if recStickerPNG.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on transparent sticker PNG, got %d", recStickerPNG.Code)
		}
		decodedImg, err := png.Decode(bytes.NewReader(recStickerPNG.Body.Bytes()))
		if err != nil {
			t.Fatalf("failed to decode transparent sticker PNG: %v", err)
		}
		_, _, _, cornerAlpha := decodedImg.At(2, 2).RGBA()
		if cornerAlpha != 0 {
			t.Fatalf("expected transparent PNG corner alpha == 0, got %d", cornerAlpha)
		}
		// Pastikan area QR (450, 650) bukan kotak putih penuh karena show_qr_code=false
		qrR, qrG, qrB, _ := decodedImg.At(450, 650).RGBA()
		if qrR == 0xffff && qrG == 0xffff && qrB == 0xffff {
			t.Fatalf("expected QR box hidden when show_qr_code=false, but got white pixel at QR coordinates")
		}

		// 3. Katalog Preset Foto Sumbar (Ganti Foto Sendiri)
		reqPresets := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/share-card/photo-presets?destination_id=dest-001", nil)
		recPresets := httptest.NewRecorder()
		r.ServeHTTP(recPresets, reqPresets)
		if recPresets.Code != http.StatusOK || !bytes.Contains(recPresets.Body.Bytes(), []byte("preset-harau-tebing")) {
			t.Fatalf("expected 200 OK with prioritized Harau preset for dest-001, got %d: %s", recPresets.Code, recPresets.Body.String())
		}

		// 4. Upload Foto Pribadi via multipart/form-data & base64
		tinyImg := image.NewRGBA(image.Rect(0, 0, 8, 8))
		tinyImg.SetRGBA(0, 0, color.RGBA{31, 122, 76, 255})
		var pngBuf bytes.Buffer
		_ = png.Encode(&pngBuf, tinyImg)

		var mpBody bytes.Buffer
		mw := multipart.NewWriter(&mpBody)
		fw, _ := mw.CreateFormFile("photo", "harau-pribadi.png")
		_, _ = fw.Write(pngBuf.Bytes())
		_ = mw.Close()

		reqUpMP := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/share-card/upload-photo", &mpBody)
		reqUpMP.Header.Set("Content-Type", mw.FormDataContentType())
		recUpMP := httptest.NewRecorder()
		r.ServeHTTP(recUpMP, reqUpMP)
		if recUpMP.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on multipart photo upload, got %d: %s", recUpMP.Code, recUpMP.Body.String())
		}
		var upResp struct {
			Data UploadedSharePhotoResponse `json:"data"`
		}
		_ = json.Unmarshal(recUpMP.Body.Bytes(), &upResp)
		if !strings.HasPrefix(upResp.Data.PhotoURL, "/uploads/share-cards/") || upResp.Data.UploadFormat != "multipart" {
			t.Fatalf("unexpected multipart upload response: %+v", upResp.Data)
		}
		t.Cleanup(func() {
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(upResp.Data.PhotoURL, "/")))
		})

		b64Payload, _ := json.Marshal(map[string]string{
			"photo_base64": "data:image/png;base64," + base64.StdEncoding.EncodeToString(pngBuf.Bytes()),
		})
		reqUpB64 := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/share-card/upload-photo", bytes.NewReader(b64Payload))
		reqUpB64.Header.Set("Content-Type", "application/json")
		recUpB64 := httptest.NewRecorder()
		r.ServeHTTP(recUpB64, reqUpB64)
		if recUpB64.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on base64 photo upload, got %d: %s", recUpB64.Code, recUpB64.Body.String())
		}
		var upB64Resp struct {
			Data UploadedSharePhotoResponse `json:"data"`
		}
		_ = json.Unmarshal(recUpB64.Body.Bytes(), &upB64Resp)
		t.Cleanup(func() {
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(upB64Resp.Data.PhotoURL, "/")))
		})

		// 5. POST buat & simpan Stiker Transparan ke Cloud, lalu cek Riwayat (GET) & Hapus (DELETE)
		postBody := []byte(`{
			"user_id": "usr-test-fia",
			"mode": "transparent_sticker",
			"show_qr_code": false,
			"proposer_name": "fia",
			"custom_photo_url": "` + upResp.Data.PhotoURL + `",
			"caption": "Stiker transparan Lembah Harau siap tempel di IG Story!"
		}`)
		reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dest-001/share-card", bytes.NewReader(postBody))
		reqCreate.Header.Set("Content-Type", "application/json")
		recCreate := httptest.NewRecorder()
		r.ServeHTTP(recCreate, reqCreate)
		if recCreate.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST share-card, got %d: %s", recCreate.Code, recCreate.Body.String())
		}
		var createdResp struct {
			Data DestinationShareCardResponse `json:"data"`
		}
		_ = json.Unmarshal(recCreate.Body.Bytes(), &createdResp)
		if !createdResp.Data.IsTransparent || createdResp.Data.ShowQRCode || createdResp.Data.HeroPhotoURL != upResp.Data.PhotoURL {
			t.Fatalf("unexpected created sticker card: %+v", createdResp.Data)
		}

		// Cek Riwayat Cloud
		reqHist := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/share-cards/history?user_id=usr-test-fia&mode=transparent_sticker", nil)
		recHist := httptest.NewRecorder()
		r.ServeHTTP(recHist, reqHist)
		if recHist.Code != http.StatusOK || !bytes.Contains(recHist.Body.Bytes(), []byte(createdResp.Data.CardID)) {
			t.Fatalf("expected created card %s in history, got %d: %s", createdResp.Data.CardID, recHist.Code, recHist.Body.String())
		}

		// Hapus dari Riwayat Cloud
		reqDel := httptest.NewRequest(http.MethodDelete, "/api/v1/destinations/share-cards/"+createdResp.Data.CardID+"?user_id=usr-test-fia", nil)
		recDel := httptest.NewRecorder()
		r.ServeHTTP(recDel, reqDel)
		if recDel.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on DELETE share-card history, got %d: %s", recDel.Code, recDel.Body.String())
		}
	})

	t.Run("TC-20: Real Scannable ISO/IEC 18004 QR Code (PNG, SVG, Custom Payload, & Halaman Preview HTML /share/:id)", func(t *testing.T) {
		// 1. Verifikasi matriks QR ISO/IEC 18004 memiliki quiet zone (0,0 == false) dan finder pattern 7x7 asli
		bmp, err := GenerateRealQRBitmap("https://wisgo.sumbarprov.go.id/share/dest-001")
		if err != nil || len(bmp) < 29 {
			t.Fatalf("expected valid ISO QR bitmap >= 29x29 (with quiet zone), got err=%v len=%d", err, len(bmp))
		}
		if bmp[0][0] {
			t.Fatalf("expected quiet zone at (0,0) to be white/false")
		}
		// Cari baris pertama gelap (awal finder pattern 7x7 top-left)
		startRow := -1
		for i := 0; i < len(bmp); i++ {
			if bmp[i][i] {
				startRow = i
				break
			}
		}
		if startRow < 1 {
			t.Fatalf("expected quiet zone before top-left finder pattern, got startRow=%d", startRow)
		}
		// Verifikasi pola finder 7x7: sudut luar gelap, cincin dalam terang, inti 3x3 gelap
		if !bmp[startRow][startRow] || bmp[startRow+1][startRow+1] || !bmp[startRow+3][startRow+3] {
			t.Fatalf("invalid ISO/IEC 18004 finder pattern at offset %d", startRow)
		}

		// 2. GET /api/v1/destinations/dest-001/qr.png (PNG QR asli 320x320)
		reqQRPNG := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/qr.png?size=320", nil)
		recQRPNG := httptest.NewRecorder()
		r.ServeHTTP(recQRPNG, reqQRPNG)
		if recQRPNG.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET /destinations/dest-001/qr.png, got %d", recQRPNG.Code)
		}
		if !strings.HasSuffix(recQRPNG.Header().Get("X-WISGO-QR-Payload"), "/share/dest-001") {
			t.Fatalf("expected X-WISGO-QR-Payload ending with /share/dest-001, got %q", recQRPNG.Header().Get("X-WISGO-QR-Payload"))
		}
		qrImg, err := png.Decode(bytes.NewReader(recQRPNG.Body.Bytes()))
		if err != nil || qrImg.Bounds().Dx() != 320 || qrImg.Bounds().Dy() != 320 {
			t.Fatalf("expected 320x320 valid PNG QR, got err=%v bounds=%v", err, qrImg.Bounds())
		}

		// 3. GET /api/v1/destinations/dest-001/qr.svg dengan custom qr_payload
		reqQRSVG := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/qr.svg?qr_payload=QR-SMBR-LPK-001", nil)
		recQRSVG := httptest.NewRecorder()
		r.ServeHTTP(recQRSVG, reqQRSVG)
		if recQRSVG.Code != http.StatusOK || !bytes.Contains(recQRSVG.Body.Bytes(), []byte("<svg")) {
			t.Fatalf("expected 200 OK valid SVG QR, got %d", recQRSVG.Code)
		}
		if recQRSVG.Header().Get("X-WISGO-QR-Payload") != "QR-SMBR-LPK-001" {
			t.Fatalf("expected custom qr_payload header QR-SMBR-LPK-001, got %q", recQRSVG.Header().Get("X-WISGO-QR-Payload"))
		}

		// 4. GET /api/v1/gamification/qr.png?user_id=usr-001
		reqExpQR := httptest.NewRequest(http.MethodGet, "/api/v1/gamification/qr.png?user_id=usr-001", nil)
		recExpQR := httptest.NewRecorder()
		r.ServeHTTP(recExpQR, reqExpQR)
		if recExpQR.Code != http.StatusOK || !strings.HasSuffix(recExpQR.Header().Get("X-WISGO-QR-Payload"), "/share/explorer/usr-001") {
			t.Fatalf("expected 200 OK on explorer QR PNG, got %d payload=%q", recExpQR.Code, recExpQR.Header().Get("X-WISGO-QR-Payload"))
		}

		// 5. GET /share/dest-001 (Halaman Preview Web Mobile-Friendly saat QR di-scan kamera HP)
		reqHTML := httptest.NewRequest(http.MethodGet, "/share/dest-001", nil)
		recHTML := httptest.NewRecorder()
		r.ServeHTTP(recHTML, reqHTML)
		if recHTML.Code != http.StatusOK ||
			!bytes.Contains(recHTML.Body.Bytes(), []byte("Lembah Harau")) ||
			!bytes.Contains(recHTML.Body.Bytes(), []byte("Fasilitas Tersedia")) ||
			!bytes.Contains(recHTML.Body.Bytes(), []byte("wisgo://destination/dest-001")) {
			t.Fatalf("expected valid HTML destination preview page on /share/dest-001, got %d", recHTML.Code)
		}

		// 6. GET /share/explorer/usr-001 (Halaman Preview Jejak Petualanganku saat QR di-scan)
		reqExpHTML := httptest.NewRequest(http.MethodGet, "/share/explorer/usr-001", nil)
		recExpHTML := httptest.NewRecorder()
		r.ServeHTTP(recExpHTML, reqExpHTML)
		if recExpHTML.Code != http.StatusOK ||
			!bytes.Contains(recExpHTML.Body.Bytes(), []byte("JEJAK PETUALANGANKU")) ||
			!bytes.Contains(recExpHTML.Body.Bytes(), []byte("wisgo://explorer/usr-001")) {
			t.Fatalf("expected valid HTML explorer preview page on /share/explorer/usr-001, got %d", recExpHTML.Code)
		}
	})

	t.Run("TC-21: Multipart Foto & Video Upload Laporan Penutupan Destinasi + Pencocokan Slug Mobile", func(t *testing.T) {
		tinyImg := image.NewRGBA(image.Rect(0, 0, 8, 8))
		tinyImg.SetRGBA(0, 0, color.RGBA{185, 28, 28, 255})
		var pngBuf bytes.Buffer
		_ = png.Encode(&pngBuf, tinyImg)

		var mpBody bytes.Buffer
		mw := multipart.NewWriter(&mpBody)
		_ = mw.WriteField("destination_id", "nyarai-terpencil")
		_ = mw.WriteField("destination_name", "Ekowisata Air Terjun Nyarai & Lubuk Salero")
		_ = mw.WriteField("city_regency", "Kab. Padang Pariaman")
		_ = mw.WriteField("reporter_name", "Fia Lapangan")
		_ = mw.WriteField("reporter_phone", "081275001122")
		_ = mw.WriteField("closure_reason", "Bencana Galodo & Banjir Bandang")
		_ = mw.WriteField("incident_date", "2026-12-02")
		_ = mw.WriteField("description", "Jembatan akses trekking Nyarai terputus akibat banjir bandang hulu sungai.")
		pf, _ := mw.CreateFormFile("photo", "nyarai-galodo.png")
		_, _ = pf.Write(pngBuf.Bytes())
		vf, _ := mw.CreateFormFile("video", "nyarai-galodo.mp4")
		_, _ = vf.Write([]byte{0x00, 0x00, 0x00, 0x18, 'f', 't', 'y', 'p', 'm', 'p', '4', '2'})
		_ = mw.Close()

		req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/nyarai-terpencil/report-closed", &mpBody)
		req.Header.Set("Content-Type", mw.FormDataContentType())
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		if rec.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on multipart closure report, got %d: %s", rec.Code, rec.Body.String())
		}

		var res struct {
			ClosureReport models.DestinationClosureReport `json:"closure_report"`
		}
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if !strings.HasPrefix(res.ClosureReport.PhotoEvidenceURL, "/uploads/closure-evidence/") ||
			!strings.HasPrefix(res.ClosureReport.VideoEvidenceURL, "/uploads/closure-evidence/") ||
			res.ClosureReport.IncidentDate != "2026-12-02" {
			t.Fatalf("unexpected multipart closure report payload: %+v", res.ClosureReport)
		}
		t.Cleanup(func() {
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(res.ClosureReport.PhotoEvidenceURL, "/")))
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(res.ClosureReport.VideoEvidenceURL, "/")))
		})

		// Verifikasi alias field model Dart ClosureReport (destination_title, region, category, reporter_contact, evidence_photo)
		aliasBody := []byte(`{
			"destination_id": "dest-001",
			"destination_title": "Lembah Harau",
			"region": "Kab. Lima Puluh Kota",
			"category": "Longsor Tebing",
			"reporter_name": "Budi Wisatawan",
			"reporter_contact": "081363001122",
			"evidence_photo": "https://cdn.wisgo.id/bukti-longsor.jpg",
			"description": "Akses jalan setapak tertutup material longsor kecil."
		}`)
		reqAlias := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dest-001/report-closed", bytes.NewReader(aliasBody))
		reqAlias.Header.Set("Content-Type", "application/json")
		recAlias := httptest.NewRecorder()
		r.ServeHTTP(recAlias, reqAlias)
		if recAlias.Code != http.StatusCreated || !bytes.Contains(recAlias.Body.Bytes(), []byte("LONGSOR")) || !bytes.Contains(recAlias.Body.Bytes(), []byte("081363001122")) {
			t.Fatalf("expected 201 Created with aliased FE fields, got %d: %s", recAlias.Code, recAlias.Body.String())
		}
	})

	t.Run("TC-22: Unduh Maps Hybrid (Offline Bundle MapPack, Katalog Wilayah Sumbar, Estimator Tile, & CRUD user_offline_maps)", func(t *testing.T) {
		// 1. GET /api/v1/destinations/dest-001/offline-bundle?radius_km=30 -> memuat map_pack lengkap
		reqBundle := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/offline-bundle?radius_km=30", nil)
		recBundle := httptest.NewRecorder()
		r.ServeHTTP(recBundle, reqBundle)
		if recBundle.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on offline-bundle, got %d: %s", recBundle.Code, recBundle.Body.String())
		}
		var bundle OfflineBundleResponse
		if err := json.Unmarshal(recBundle.Body.Bytes(), &bundle); err != nil {
			t.Fatalf("failed to decode offline-bundle: %v", err)
		}
		if bundle.MapPack == nil || bundle.MapPack.MinZoom != 9 || bundle.MapPack.MaxZoom != 13 || bundle.MapPack.EstimatedTiles <= 0 {
			t.Fatalf("unexpected map_pack on radius 30km: %+v", bundle.MapPack)
		}
		if bundle.MapPack.DownloadStrategy != "HYBRID_CLIENT_TILE_DOWNLOAD" || bundle.MapPack.TileURLTemplate == "" {
			t.Fatalf("expected HYBRID_CLIENT_TILE_DOWNLOAD & tile_url_template, got %+v", bundle.MapPack)
		}

		// 2. GET /api/v1/offline-maps/regions -> 6 paket wilayah Sumbar
		reqReg := httptest.NewRequest(http.MethodGet, "/api/v1/offline-maps/regions", nil)
		recReg := httptest.NewRecorder()
		r.ServeHTTP(recReg, reqReg)
		if recReg.Code != http.StatusOK || !bytes.Contains(recReg.Body.Bytes(), []byte("region-sumbar-full")) {
			t.Fatalf("expected 200 OK with Sumbar offline regions, got %d: %s", recReg.Code, recReg.Body.String())
		}

		// 3. GET /api/v1/offline-maps/estimate?destination_id=dest-002&radius_km=50
		reqEst := httptest.NewRequest(http.MethodGet, "/api/v1/offline-maps/estimate?destination_id=dest-002&radius_km=50", nil)
		recEst := httptest.NewRecorder()
		r.ServeHTTP(recEst, reqEst)
		if recEst.Code != http.StatusOK || !bytes.Contains(recEst.Body.Bytes(), []byte("Lintas Kota")) {
			t.Fatalf("expected 200 OK on offline map estimate, got %d: %s", recEst.Code, recEst.Body.String())
		}

		// 4. POST, GET, & DELETE /api/v1/offline-maps/my-areas
		saveBody := []byte(`{
			"user_id": "usr-map-test",
			"area_id": "dest-002",
			"area_name": "Jam Gadang Bukittinggi",
			"radius_km": 15,
			"tile_count": 140,
			"size_bytes": 2867200
		}`)
		reqSave := httptest.NewRequest(http.MethodPost, "/api/v1/offline-maps/my-areas", bytes.NewReader(saveBody))
		reqSave.Header.Set("Content-Type", "application/json")
		recSave := httptest.NewRecorder()
		r.ServeHTTP(recSave, reqSave)
		if recSave.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /offline-maps/my-areas, got %d: %s", recSave.Code, recSave.Body.String())
		}

		reqList := httptest.NewRequest(http.MethodGet, "/api/v1/offline-maps/my-areas?user_id=usr-map-test", nil)
		recList := httptest.NewRecorder()
		r.ServeHTTP(recList, reqList)
		if recList.Code != http.StatusOK || !bytes.Contains(recList.Body.Bytes(), []byte("Jam Gadang Bukittinggi")) {
			t.Fatalf("expected saved area in GET /offline-maps/my-areas, got %d: %s", recList.Code, recList.Body.String())
		}

		reqDel := httptest.NewRequest(http.MethodDelete, "/api/v1/offline-maps/my-areas/dest-002?user_id=usr-map-test", nil)
		recDel := httptest.NewRecorder()
		r.ServeHTTP(recDel, reqDel)
		if recDel.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on DELETE /offline-maps/my-areas/dest-002, got %d: %s", recDel.Code, recDel.Body.String())
		}
	})

	t.Run("TC-23: Jalur Trekking Wisata Terpencil (destination_trails & offline-bundle)", func(t *testing.T) {
		// 1. GET /api/v1/offline-maps/trails -> daftar jalur kurasi Sumbar
		reqAll := httptest.NewRequest(http.MethodGet, "/api/v1/offline-maps/trails", nil)
		recAll := httptest.NewRecorder()
		r.ServeHTTP(recAll, reqAll)
		if recAll.Code != http.StatusOK || !bytes.Contains(recAll.Body.Bytes(), []byte("Air Terjun Nyarai")) {
			t.Fatalf("expected 200 OK with curated trails, got %d: %s", recAll.Code, recAll.Body.String())
		}

		// 2. GET /api/v1/destinations/dest-001/trail -> jalur Lembah Harau
		reqOne := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/trail", nil)
		recOne := httptest.NewRecorder()
		r.ServeHTTP(recOne, reqOne)
		if recOne.Code != http.StatusOK || !bytes.Contains(recOne.Body.Bytes(), []byte("Sarasah Bunta")) {
			t.Fatalf("expected 200 OK with Harau trail, got %d: %s", recOne.Code, recOne.Body.String())
		}

		// 3. GET /api/v1/destinations/dest-001/offline-bundle -> otomatis memuat trekking_trail
		reqBundle := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/offline-bundle?radius_km=5", nil)
		recBundle := httptest.NewRecorder()
		r.ServeHTTP(recBundle, reqBundle)
		if recBundle.Code != http.StatusOK || !bytes.Contains(recBundle.Body.Bytes(), []byte("trekking_trail")) {
			t.Fatalf("expected offline-bundle to include trekking_trail, got %d: %s", recBundle.Code, recBundle.Body.String())
		}

		// 4. POST /api/v1/destinations/dest-talang/trail -> tambah jalur trekking baru
		trailPayload := []byte(`{
			"trail_name": "Jalur Pendakian Danau Talang Solok",
			"trailhead_name": "Posko Wisata Kampuang Batu Dalam",
			"distance_km": 3.4,
			"estimated_walk_minutes": 75,
			"elevation_gain_m": 290,
			"difficulty": "Sedang",
			"guide_required": false,
			"waypoints": [[-1.0085, 100.6780], [-1.0120, 100.6815], [-1.0155, 100.6845]],
			"checkpoints": [{"name":"Posko Kampuang Batu","type":"trailhead","lat":-1.0085,"lng":100.6780,"km_from_start":0}]
		}`)
		reqPost := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/dest-talang/trail", bytes.NewReader(trailPayload))
		reqPost.Header.Set("Content-Type", "application/json")
		recPost := httptest.NewRecorder()
		r.ServeHTTP(recPost, reqPost)
		if recPost.Code != http.StatusCreated || !bytes.Contains(recPost.Body.Bytes(), []byte("Danau Talang")) {
			t.Fatalf("expected 201 Created on POST /destinations/dest-talang/trail, got %d: %s", recPost.Code, recPost.Body.String())
		}
	})
}
