package destination

import (
	"bytes"
	"context"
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
	"sync"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/push"
	"github.com/gin-gonic/gin"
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
		createBody := []byte(`{"name":"Tabek Patah Tanah Datar","category":"Alam & Geopark","city_regency":"Kab. Tanah Datar","estimated_cost":10000,"medan_indicator":{"vehicle_access":"Mobil Pribadi","trekking_level":"Datar / Mudah","cellular_signal":"4G Kuat","guide_need":"Mandiri"}}`)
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
			"category": "Hidden Gem",
			"city_regency": "Kota Padang",
			"description": "Air terjun alami tiga tingkat yang tersembunyi di perbukitan Bungus Teluk Kabung.",
			"latitude": -1.025,
			"longitude": 100.415,
			"cover_image": "https://example.com/hidden-gem-cover.jpg",
			"tips_menjaga": "Bawa kantong sampah sendiri dan dilarang membuat api unggun di area hutan lindung.",
			"vehicle_access": "Hanya Motor / Jalan Kaki",
			"cellular_signal": "Blank Spot",
			"guide_need": "Disarankan",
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
			"category": "Hidden Gem",
			"city_regency": "Kabupaten Lima Puluh Kota",
			"description": "Tebing tersembunyi dengan pemandangan lembah memukau.",
			"latitude": -0.098,
			"longitude": 100.672,
			"cover_image": "https://example.com/hidden-gem-cover.jpg",
			"vehicle_access": "Motor",
			"cellular_signal": "Sinyal Lemah",
			"guide_need": "Disarankan",
			"trekking_level": "Sedang"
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
			res.ClosureReport.IncidentDate != "2026-12-02" {
			t.Fatalf("unexpected multipart closure report payload: %+v", res.ClosureReport)
		}
		t.Cleanup(func() {
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(res.ClosureReport.PhotoEvidenceURL, "/")))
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

type spyDestinationNotifier struct {
	mu           sync.Mutex
	events       []push.NewDestinationEvent
	called       chan push.NewDestinationEvent
	statusEvents []push.SubmissionStatusEvent
	statusCalled chan push.SubmissionStatusEvent
}

func newSpyDestinationNotifier() *spyDestinationNotifier {
	return &spyDestinationNotifier{
		called:       make(chan push.NewDestinationEvent, 10),
		statusCalled: make(chan push.SubmissionStatusEvent, 10),
	}
}

func (s *spyDestinationNotifier) NotifyNewDestination(_ context.Context, ev push.NewDestinationEvent) push.BroadcastResult {
	s.mu.Lock()
	s.events = append(s.events, ev)
	s.mu.Unlock()
	s.called <- ev
	return push.BroadcastResult{TargetCount: 1, SentCount: 1, RadiusKm: ev.RadiusKm}
}

func (s *spyDestinationNotifier) NotifySubmissionStatus(_ context.Context, ev push.SubmissionStatusEvent) error {
	s.mu.Lock()
	s.statusEvents = append(s.statusEvents, ev)
	s.mu.Unlock()
	s.statusCalled <- ev
	return nil
}

func (s *spyDestinationNotifier) count() int {
	s.mu.Lock()
	defer s.mu.Unlock()
	return len(s.events)
}

func TestVerifyDestination_IdempotentNoDuplicatePush(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	spy := newSpyDestinationNotifier()
	svc := NewServiceWithNotifier(repo, spy, 200)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Tourist submits pending hidden gem
	submitBody := []byte(`{
		"name": "Air Terjun Sarasah Baru",
		"category": "Hidden Gem",
		"city_regency": "Kab. Lima Puluh Kota",
		"description": "Air terjun baru di kawasan Harau.",
		"latitude": -0.0850,
		"longitude": 100.6950,
		"cover_image": "https://example.com/hidden-gem-cover.jpg",
		"vehicle_access": "Motor",
		"cellular_signal": "Sinyal Lemah",
		"guide_need": "Disarankan",
		"trekking_level": "Sedang"
	}`)
	reqSubmit := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(submitBody))
	reqSubmit.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqSubmit.Header.Set("Content-Type", "application/json")
	recSubmit := httptest.NewRecorder()
	r.ServeHTTP(recSubmit, reqSubmit)
	if recSubmit.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", recSubmit.Code, recSubmit.Body.String())
	}

	var submitRes struct {
		Data models.Destination `json:"data"`
	}
	if err := json.Unmarshal(recSubmit.Body.Bytes(), &submitRes); err != nil {
		t.Fatalf("failed to decode submit response: %v", err)
	}
	destID := submitRes.Data.ID
	if submitRes.Data.VerificationStatus != "pending" {
		t.Fatalf("expected pending status, got %s", submitRes.Data.VerificationStatus)
	}

	// 2. First PATCH /verify -> 200, verified_at != nil, notifier called ONCE with RadiusKm == 150
	verifyBody := []byte(`{"status":"verified","notify_radius_km":150}`)
	reqVerify1 := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+destID+"/verify", bytes.NewBuffer(verifyBody))
	reqVerify1.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqVerify1.Header.Set("Content-Type", "application/json")
	recVerify1 := httptest.NewRecorder()
	r.ServeHTTP(recVerify1, reqVerify1)
	if recVerify1.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on first verify, got %d: %s", recVerify1.Code, recVerify1.Body.String())
	}

	var verifyRes1 struct {
		Data models.Destination `json:"data"`
	}
	if err := json.Unmarshal(recVerify1.Body.Bytes(), &verifyRes1); err != nil {
		t.Fatalf("failed to decode first verify response: %v", err)
	}
	if verifyRes1.Data.VerifiedAt == nil {
		t.Fatal("expected verified_at to be set on first verify")
	}
	firstVerifiedAt := *verifyRes1.Data.VerifiedAt

	select {
	case ev := <-spy.called:
		if ev.DestinationID != destID {
			t.Fatalf("expected event DestinationID %s, got %s", destID, ev.DestinationID)
		}
		if ev.RadiusKm != 150 {
			t.Fatalf("expected event RadiusKm 150, got %v", ev.RadiusKm)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("timed out waiting for async NotifyNewDestination dispatch")
	}

	// 3. Second PATCH /verify AND PUT /admin/destinations/:id edit -> no duplicate push, verified_at unchanged
	reqVerify2 := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+destID+"/verify", bytes.NewBuffer(verifyBody))
	reqVerify2.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqVerify2.Header.Set("Content-Type", "application/json")
	recVerify2 := httptest.NewRecorder()
	r.ServeHTTP(recVerify2, reqVerify2)
	if recVerify2.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on second verify, got %d: %s", recVerify2.Code, recVerify2.Body.String())
	}

	var verifyRes2 struct {
		Data models.Destination `json:"data"`
	}
	if err := json.Unmarshal(recVerify2.Body.Bytes(), &verifyRes2); err != nil {
		t.Fatalf("failed to decode second verify response: %v", err)
	}
	if verifyRes2.Data.VerifiedAt == nil || !verifyRes2.Data.VerifiedAt.Equal(firstVerifiedAt) {
		t.Fatalf("expected verified_at to remain %v, got %v", firstVerifiedAt, verifyRes2.Data.VerifiedAt)
	}

	editBody := []byte(`{"crowd_level":"Ramai","description":"Deskripsi diperbarui admin."}`)
	reqEdit := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/"+destID, bytes.NewBuffer(editBody))
	reqEdit.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqEdit.Header.Set("Content-Type", "application/json")
	recEdit := httptest.NewRecorder()
	r.ServeHTTP(recEdit, reqEdit)
	if recEdit.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on admin edit, got %d: %s", recEdit.Code, recEdit.Body.String())
	}

	var edited models.Destination
	if err := json.Unmarshal(recEdit.Body.Bytes(), &edited); err != nil {
		t.Fatalf("failed to decode edit response: %v", err)
	}
	if edited.VerifiedAt == nil || !edited.VerifiedAt.Equal(firstVerifiedAt) {
		t.Fatalf("expected verified_at to remain %v after edit, got %v", firstVerifiedAt, edited.VerifiedAt)
	}

	if waiter, ok := svc.(interface{ WaitPendingNotifications() }); ok {
		waiter.WaitPendingNotifications()
	}
	if got := spy.count(); got != 1 {
		t.Fatalf("expected notifier spy call count to stay 1, got %d", got)
	}
}

func TestGetDestinations_NewlyApprovedAndRadiusFilter(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()

	now := time.Now()
	recentLatest := now.Add(-2 * time.Hour)
	recentOlder := now.Add(-24 * time.Hour)
	expiredTime := now.Add(-20 * 24 * time.Hour)

	// 1. Recent Sumbar destination (Bukittinggi ~72 km from Padang) -> INCLUDE (#1 newest)
	repo.CreateCMS(models.Destination{
		ID:                 "dest-new-sumbar-1",
		Name:               "Puncak Lawang Baru",
		Category:           "Alam & Geopark",
		CityRegency:        "Kab. Agam",
		Latitude:           -0.2700,
		Longitude:          100.2400,
		VerificationStatus: "verified",
		VerifiedAt:         &recentLatest,
	})
	// 2. Recent Sumbar destination (Harau ~98 km from Padang) -> INCLUDE (#2)
	repo.CreateCMS(models.Destination{
		ID:                 "dest-new-sumbar-2",
		Name:               "Tebing Harau Utara",
		Category:           "Alam & Geopark",
		CityRegency:        "Kab. Lima Puluh Kota",
		Latitude:           -0.1023,
		Longitude:          100.6728,
		VerificationStatus: "verified",
		VerifiedAt:         &recentOlder,
	})
	// 3. Old destination (>14 days ago, in Padang) -> EXCLUDE
	repo.CreateCMS(models.Destination{
		ID:                 "dest-old-sumbar",
		Name:               "Pantai Lama Padang",
		Category:           "Alam & Geopark",
		CityRegency:        "Kota Padang",
		Latitude:           -0.9500,
		Longitude:          100.4200,
		VerificationStatus: "verified",
		VerifiedAt:         &expiredTime,
	})
	// 4. Recent destination outside 200 km (Banda Aceh > 900 km) -> EXCLUDE
	repo.CreateCMS(models.Destination{
		ID:                 "dest-new-far",
		Name:               "Pantai Jauh Aceh",
		Category:           "Alam & Geopark",
		CityRegency:        "Kota Banda Aceh",
		Latitude:           5.5483,
		Longitude:          95.3238,
		VerificationStatus: "verified",
		VerifiedAt:         &recentLatest,
	})

	svc := NewService(repo)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&recent_days=14&lat=-0.9471&lng=100.4172&radius_km=200", nil)
	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, req)

	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
	}

	var list []models.Destination
	if err := json.Unmarshal(rec.Body.Bytes(), &list); err != nil {
		t.Fatalf("failed to decode list: %v", err)
	}

	if len(list) != 2 {
		t.Fatalf("expected 2 recently verified Sumbar destinations within 200km, got %d: %+v", len(list), list)
	}
	if list[0].ID != "dest-new-sumbar-1" || list[1].ID != "dest-new-sumbar-2" {
		t.Fatalf("expected newest verified_at desc order [dest-new-sumbar-1, dest-new-sumbar-2], got [%s, %s]", list[0].ID, list[1].ID)
	}
	for _, d := range list {
		if !d.IsNew {
			t.Fatalf("expected is_new == true for %s", d.ID)
		}
		if d.VerifiedAt == nil {
			t.Fatalf("expected verified_at != nil for %s", d.ID)
		}
	}
}

func TestCreateDestinationAdmin_NotifyNearbyOptions(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	spy := newSpyDestinationNotifier()
	svc := NewServiceWithNotifier(repo, spy, 200)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Admin creates destination with notify_nearby: false -> NO push
	bodyOptOut := []byte(`{
		"name": "Danau Singkarak Baru",
		"category": "Alam & Geopark",
		"city_regency": "Kab. Solok",
		"latitude": -0.6194,
		"longitude": 100.5417,
		"medan_indicator": {"vehicle_access":"Mobil Pribadi","trekking_level":"Datar / Mudah","cellular_signal":"4G Kuat","guide_need":"Mandiri"},
		"notify_nearby": false
	}`)
	reqOptOut := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBuffer(bodyOptOut))
	reqOptOut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqOptOut.Header.Set("Content-Type", "application/json")
	recOptOut := httptest.NewRecorder()
	r.ServeHTTP(recOptOut, reqOptOut)
	if recOptOut.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", recOptOut.Code, recOptOut.Body.String())
	}

	// 2. Admin creates destination with default notify_nearby (true) and notify_radius_km=800 (clamped to 500) -> 1 push
	bodyNotify := []byte(`{
		"name": "Puncak Mandeh Baru",
		"category": "Alam & Geopark",
		"city_regency": "Kab. Pesisir Selatan",
		"latitude": -1.2167,
		"longitude": 100.4167,
		"medan_indicator": {"vehicle_access":"Mobil Pribadi","trekking_level":"Datar / Mudah","cellular_signal":"4G Kuat","guide_need":"Mandiri"},
		"notify_radius_km": 800
	}`)
	reqNotify := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBuffer(bodyNotify))
	reqNotify.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqNotify.Header.Set("Content-Type", "application/json")
	recNotify := httptest.NewRecorder()
	r.ServeHTTP(recNotify, reqNotify)
	if recNotify.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", recNotify.Code, recNotify.Body.String())
	}

	select {
	case ev := <-spy.called:
		if ev.Name != "Puncak Mandeh Baru" {
			t.Fatalf("expected push for Puncak Mandeh Baru, got %s", ev.Name)
		}
		if ev.RadiusKm != 500 {
			t.Fatalf("expected clamped RadiusKm 500, got %v", ev.RadiusKm)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("timed out waiting for admin create push dispatch")
	}

	if waiter, ok := svc.(interface{ WaitPendingNotifications() }); ok {
		waiter.WaitPendingNotifications()
	}
	if got := spy.count(); got != 1 {
		t.Fatalf("expected exactly 1 push dispatch total, got %d", got)
	}
}

func TestGetDestinations_RejectsNaNInfAndInvalidGPS(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()

	now := time.Now()
	recent := now.Add(-1 * time.Hour)
	repo.CreateCMS(models.Destination{
		ID:                 "dest-nan-check-1",
		Name:               "Lembah Anai Baru",
		Category:           "Alam & Geopark",
		CityRegency:        "Kab. Tanah Datar",
		Latitude:           -0.4833,
		Longitude:          100.3333,
		VerificationStatus: "verified",
		VerifiedAt:         &recent,
	})

	svc := NewService(repo)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	queries := []string{
		"/api/v1/destinations?lat=NaN&lng=100&newly_approved=true&radius_km=200",
		"/api/v1/destinations?lat=Inf&lng=100&newly_approved=true&radius_km=200",
		"/api/v1/destinations?lat=-95&lng=100&newly_approved=true&radius_km=200",
		"/api/v1/destinations?lat=0&lng=0&newly_approved=true&radius_km=200",
	}
	for _, q := range queries {
		req := httptest.NewRequest(http.MethodGet, q, nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("query %s: expected 200 OK, got %d: %s", q, rec.Code, rec.Body.String())
		}
		var list []models.Destination
		if err := json.Unmarshal(rec.Body.Bytes(), &list); err != nil {
			t.Fatalf("query %s: expected valid JSON array, got error %v (body=%s)", q, err, rec.Body.String())
		}
		if len(list) == 0 {
			t.Fatalf("query %s: expected newly approved fallback list when GPS is invalid, got empty", q)
		}
	}

	// Verify radius_km > 0 is clamped to 10..500: Padang (-0.9471, 100.4172) to Lembah Anai (-0.4833, 100.3333) is ~52 km.
	// With radius_km=1 (clamped to 10 km), Lembah Anai (~52 km) must be excluded.
	reqSmall := httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&lat=-0.9471&lng=100.4172&radius_km=1", nil)
	recSmall := httptest.NewRecorder()
	r.ServeHTTP(recSmall, reqSmall)
	if recSmall.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for clamped small radius, got %d", recSmall.Code)
	}
	var smallList []models.Destination
	if err := json.Unmarshal(recSmall.Body.Bytes(), &smallList); err != nil {
		t.Fatalf("failed to decode smallList: %v", err)
	}
	if len(smallList) != 0 {
		t.Fatalf("expected 0 destinations within clamped 10km radius, got %d", len(smallList))
	}
}

func TestCreateHiddenGem_ValidationAndCategorySupport(t *testing.T) {
	r := setupTestRouter()

	postHiddenGem := func(body []byte) *httptest.ResponseRecorder {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(body))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		return rec
	}

	t.Run("rejects empty cover_image with 400", func(t *testing.T) {
		rec := postHiddenGem([]byte(`{
			"name": "Air Terjun Tanpa Foto",
			"city_regency": "Kab. Solok",
			"description": "Air terjun alami dengan suasana hutan tropis yang sejuk.",
			"latitude": -0.8050,
			"longitude": 100.6550
		}`))
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request for empty cover_image, got %d: %s", rec.Code, rec.Body.String())
		}
	})

	t.Run("rejects illegal mime prefix, corrupt base64, and oversized data URI with 400", func(t *testing.T) {
		invalidImages := []string{
			"data:text/plain;base64,SGVsbG8=",
			"data:image/png;base64,!!!not-base64!!!",
			"data:image/jpeg;base64," + strings.Repeat("A", common.DefaultMaxPhotoDataURILen+64),
		}
		for _, img := range invalidImages {
			payload, _ := json.Marshal(map[string]interface{}{
				"name":         "Spot Foto Tidak Valid",
				"city_regency": "Kab. Agam",
				"description":  "Deskripsi lengkap minimal sepuluh karakter di Sumbar.",
				"latitude":     -0.3100,
				"longitude":    100.2800,
				"cover_image":  img,
			})
			rec := postHiddenGem(payload)
			if rec.Code != http.StatusBadRequest {
				t.Fatalf("expected 400 Bad Request for invalid cover_image prefix/size, got %d: %s", rec.Code, rec.Body.String())
			}
		}
	})

	t.Run("rejects short description < 10 chars with 400", func(t *testing.T) {
		rec := postHiddenGem([]byte(`{
			"name": "Bukit Pendek",
			"city_regency": "Kab. Agam",
			"description": "Singkat",
			"latitude": -0.3100,
			"longitude": 100.2800,
			"cover_image": "https://example.com/bukit.jpg"
		}`))
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request for short description, got %d: %s", rec.Code, rec.Body.String())
		}
	})

	t.Run("rejects (0,0) and outside Indonesia coordinates with 400", func(t *testing.T) {
		badCoords := [][2]float64{
			{0, 0},
			{35.6762, 139.6503},
			{-15.0, 100.4},
		}
		for _, c := range badCoords {
			payload, _ := json.Marshal(map[string]interface{}{
				"name":         "Spot Koordinat Salah",
				"city_regency": "Kab. Pesisir Selatan",
				"description":  "Pemandangan pantai selatan dengan ombak tenang.",
				"latitude":     c[0],
				"longitude":    c[1],
				"cover_image":  "https://example.com/pantai.jpg",
			})
			rec := postHiddenGem(payload)
			if rec.Code != http.StatusBadRequest {
				t.Fatalf("expected 400 Bad Request for coords (%v,%v), got %d: %s", c[0], c[1], rec.Code, rec.Body.String())
			}
		}
	})

	t.Run("rejects negative estimated_cost with 400", func(t *testing.T) {
		rec := postHiddenGem([]byte(`{
			"name": "Spot Biaya Negatif",
			"city_regency": "Kab. Tanah Datar",
			"description": "Kawasan wisata budaya nagari yang masih asri.",
			"latitude": -0.4500,
			"longitude": 100.5500,
			"estimated_cost": -5000,
			"cover_image": "https://example.com/nagari.jpg"
		}`))
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request for negative estimated_cost, got %d: %s", rec.Code, rec.Body.String())
		}
	})

	t.Run("accepts category Budaya & Nagari and estimated_cost while keeping is_hidden_gem true", func(t *testing.T) {
		rec := postHiddenGem([]byte(`{
			"name": "Rumah Gadang Tersembunyi Nagari Sumpur",
			"category": "Budaya & Nagari",
			"city_regency": "Kab. Tanah Datar",
			"description": "Rumah gadang berusia ratusan tahun di pinggir danau Singkarak yang asri.",
			"latitude": -0.5200,
			"longitude": 100.5200,
			"estimated_cost": 12000,
			"cover_image": "https://example.com/budaya-gem.jpg",
			"vehicle_access": "Mobil Pribadi",
			"cellular_signal": "4G Kuat",
			"guide_need": "Mandiri"
		}`))
		if rec.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created, got %d: %s", rec.Code, rec.Body.String())
		}

		var res struct {
			Data models.Destination `json:"data"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to decode response: %v", err)
		}
		if !res.Data.IsHiddenGem {
			t.Fatal("expected IsHiddenGem to be true")
		}
		if res.Data.CategoryID != "cat-budaya-nagari" {
			t.Fatalf("expected CategoryID 'cat-budaya-nagari', got '%s'", res.Data.CategoryID)
		}
		if res.Data.Category != "Budaya & Nagari" {
			t.Fatalf("expected Category 'Budaya & Nagari', got '%s'", res.Data.Category)
		}
		if res.Data.EstimatedCost != 12000 {
			t.Fatalf("expected EstimatedCost 12000, got %v", res.Data.EstimatedCost)
		}
	})
}

func TestCreateHiddenGem_DuplicateNameAndRadiusConflict(t *testing.T) {
	r := setupTestRouter()

	postHiddenGem := func(body []byte) *httptest.ResponseRecorder {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(body))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		return rec
	}

	// 1. Submit initial hidden gem -> 201 Created
	recInit := postHiddenGem([]byte(`{
		"name": "Air Terjun Sarasah Indah",
		"category": "Hidden Gem",
		"city_regency": "Kab. Lima Puluh Kota",
		"description": "Air terjun alami tersembunyi di hutan Harau bagian utara.",
		"latitude": -0.2100,
		"longitude": 100.5100,
		"cover_image": "https://example.com/sarasah.jpg",
		"vehicle_access": "Motor",
		"cellular_signal": "Sinyal Lemah",
		"guide_need": "Disarankan",
		"trekking_level": "Sedang"
	}`))
	if recInit.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", recInit.Code, recInit.Body.String())
	}
	var initRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recInit.Body.Bytes(), &initRes)
	destID := initRes.Data.ID

	// 2. Duplicate name with different casing & punctuation at distant location -> 409 Conflict
	recDupName := postHiddenGem([]byte(`{
		"name": "  air terjun sarasah indah! ",
		"city_regency": "Kab. Solok",
		"description": "Nama sama tetapi beda lokasi jauh untuk menguji duplikat nama.",
		"latitude": -0.7500,
		"longitude": 100.7500,
		"cover_image": "https://example.com/sarasah2.jpg"
	}`))
	if recDupName.Code != http.StatusConflict {
		t.Fatalf("expected 409 Conflict for duplicate name, got %d: %s", recDupName.Code, recDupName.Body.String())
	}
	var conflictRes map[string]interface{}
	_ = json.Unmarshal(recDupName.Body.Bytes(), &conflictRes)
	if conflictRes["code"] != "DUPLICATE_DESTINATION" {
		t.Fatalf("expected code DUPLICATE_DESTINATION, got %v", conflictRes["code"])
	}
	if msg, _ := conflictRes["message"].(string); !strings.Contains(msg, "Air Terjun Sarasah Indah") {
		t.Fatalf("expected conflict message to mention 'Air Terjun Sarasah Indah', got %q", msg)
	}

	// 3. Different name within <= 200m of pending submission -> 409 Conflict
	recDupRadiusPending := postHiddenGem([]byte(`{
		"name": "Spot Dekat Sarasah Pending",
		"city_regency": "Kab. Lima Puluh Kota",
		"description": "Lokasi berdekatan dalam radius kurang dari 200 meter.",
		"latitude": -0.2105,
		"longitude": 100.5105,
		"cover_image": "https://example.com/sarasah3.jpg"
	}`))
	if recDupRadiusPending.Code != http.StatusConflict {
		t.Fatalf("expected 409 Conflict within 200m of pending destination, got %d: %s", recDupRadiusPending.Code, recDupRadiusPending.Body.String())
	}

	// 4. Different name within <= 200m of verified seeded dest-001 (-0.1023, 100.6728) -> 409 Conflict
	recDupRadiusVerified := postHiddenGem([]byte(`{
		"name": "Spot Dekat Lembah Harau Resmi",
		"city_regency": "Kab. Lima Puluh Kota",
		"description": "Lokasi sangat dekat dengan gerbang utama Lembah Harau.",
		"latitude": -0.1028,
		"longitude": 100.6730,
		"cover_image": "https://example.com/harau-near.jpg"
	}`))
	if recDupRadiusVerified.Code != http.StatusConflict {
		t.Fatalf("expected 409 Conflict within 200m of verified destination, got %d: %s", recDupRadiusVerified.Code, recDupRadiusVerified.Body.String())
	}

	// 5. Admin rejects initial submission -> 200 OK
	reqReject := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+destID+"/verify", bytes.NewBufferString(`{"status":"rejected","admin_notes":"Koordinat perlu diperbaiki"}`))
	reqReject.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqReject.Header.Set("Content-Type", "application/json")
	recReject := httptest.NewRecorder()
	r.ServeHTTP(recReject, reqReject)
	if recReject.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on reject, got %d: %s", recReject.Code, recReject.Body.String())
	}

	// 6. Re-submission at same name & coordinate after rejection -> 201 Created
	recResubmit := postHiddenGem([]byte(`{
		"name": "Air Terjun Sarasah Indah",
		"category": "Hidden Gem",
		"city_regency": "Kab. Lima Puluh Kota",
		"description": "Pengajuan ulang setelah perbaikan foto dan koordinat lapangan.",
		"latitude": -0.2100,
		"longitude": 100.5100,
		"cover_image": "https://example.com/sarasah-fixed.jpg",
		"vehicle_access": "Motor",
		"cellular_signal": "Sinyal Lemah",
		"guide_need": "Disarankan",
		"trekking_level": "Sedang"
	}`))
	if recResubmit.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created when resubmitting after rejected, got %d: %s", recResubmit.Code, recResubmit.Body.String())
	}
	var resubmitRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recResubmit.Body.Bytes(), &resubmitRes)
	if resubmitRes.Data.Slug == "" || strings.EqualFold(resubmitRes.Data.Slug, initRes.Data.Slug) {
		t.Fatalf("expected resubmitted destination to get a unique non-colliding slug distinct from rejected %q, got %q", initRes.Data.Slug, resubmitRes.Data.Slug)
	}
}

func TestVerifyDestination_RejectionAdminNotesAndMySubmissions(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	spy := newSpyDestinationNotifier()
	svc := NewServiceWithNotifier(repo, spy, 200)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Tourist submits with Bearer TokenTourist (user-tourist-01)
	reqSub1 := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBufferString(`{
		"name": "Ngarai Tersembunyi Agam",
		"category": "Hidden Gem",
		"city_regency": "Kab. Agam",
		"description": "Ngarai alami di pedalaman Agam dengan akses jalan setapak.",
		"latitude": -0.5500,
		"longitude": 100.6200,
		"cover_image": "https://example.com/ngarai.jpg",
		"vehicle_access": "Motor",
		"cellular_signal": "Sinyal Lemah",
		"guide_need": "Disarankan",
		"trekking_level": "Sedang"
	}`))
	reqSub1.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqSub1.Header.Set("Content-Type", "application/json")
	recSub1 := httptest.NewRecorder()
	r.ServeHTTP(recSub1, reqSub1)
	if recSub1.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", recSub1.Code, recSub1.Body.String())
	}
	var sub1Res struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recSub1.Body.Bytes(), &sub1Res)
	destID1 := sub1Res.Data.ID

	// 2. Admin rejects with admin_notes -> admin_notes persisted & NotifySubmissionStatus called
	reqReject := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+destID1+"/verify", bytes.NewBufferString(`{
		"status": "rejected",
		"admin_notes": "Akses longsor dan foto buram"
	}`))
	reqReject.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqReject.Header.Set("Content-Type", "application/json")
	recReject := httptest.NewRecorder()
	r.ServeHTTP(recReject, reqReject)
	if recReject.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on reject, got %d: %s", recReject.Code, recReject.Body.String())
	}

	var rejectRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recReject.Body.Bytes(), &rejectRes)
	if rejectRes.Data.VerificationStatus != "rejected" {
		t.Fatalf("expected verification_status 'rejected', got %q", rejectRes.Data.VerificationStatus)
	}
	if rejectRes.Data.AdminNotes != "Akses longsor dan foto buram" {
		t.Fatalf("expected admin_notes 'Akses longsor dan foto buram', got %q", rejectRes.Data.AdminNotes)
	}

	select {
	case ev := <-spy.statusCalled:
		if ev.Status != "rejected" || ev.DestinationID != destID1 || ev.UserID != "user-tourist-01" {
			t.Fatalf("unexpected rejected status event: %+v", ev)
		}
		if ev.AdminNotes != "Akses longsor dan foto buram" {
			t.Fatalf("expected AdminNotes in status event, got %q", ev.AdminNotes)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("timed out waiting for NotifySubmissionStatus on rejection")
	}

	// 3. GET /api/v1/destinations/my-submissions with Bearer TokenTourist
	reqMyBearer := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/my-submissions", nil)
	reqMyBearer.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	recMyBearer := httptest.NewRecorder()
	r.ServeHTTP(recMyBearer, reqMyBearer)
	if recMyBearer.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on /my-submissions with Bearer, got %d: %s", recMyBearer.Code, recMyBearer.Body.String())
	}
	var myBearerRes struct {
		Status       string               `json:"status"`
		Total        int                  `json:"total"`
		Destinations []models.Destination `json:"destinations"`
	}
	if err := json.Unmarshal(recMyBearer.Body.Bytes(), &myBearerRes); err != nil {
		t.Fatalf("failed to decode my-submissions response: %v", err)
	}
	if myBearerRes.Status != "success" || myBearerRes.Total != 1 || len(myBearerRes.Destinations) != 1 {
		t.Fatalf("expected 1 submission for TokenTourist, got %+v", myBearerRes)
	}
	if myBearerRes.Destinations[0].ID != destID1 || myBearerRes.Destinations[0].VerificationStatus != "rejected" || myBearerRes.Destinations[0].AdminNotes != "Akses longsor dan foto buram" {
		t.Fatalf("unexpected submission entry: %+v", myBearerRes.Destinations[0])
	}

	// 4. Submit second hidden gem with user_id=usr-001, verify it, check NotifySubmissionStatus & ?user_id=usr-001
	reqSub2 := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBufferString(`{
		"user_id": "usr-001",
		"name": "Puncak Sikabuk Indah",
		"category": "Hidden Gem",
		"city_regency": "Kab. Pesisir Selatan",
		"description": "Puncak bukit dengan panorama teluk biru di selatan Sumbar.",
		"latitude": -1.3500,
		"longitude": 100.5500,
		"cover_image": "https://example.com/sikabuk.jpg",
		"vehicle_access": "Motor",
		"cellular_signal": "Sinyal Lemah",
		"guide_need": "Disarankan",
		"trekking_level": "Sedang"
	}`))
	reqSub2.Header.Set("Content-Type", "application/json")
	recSub2 := httptest.NewRecorder()
	r.ServeHTTP(recSub2, reqSub2)
	if recSub2.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created for usr-001, got %d: %s", recSub2.Code, recSub2.Body.String())
	}
	var sub2Res struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recSub2.Body.Bytes(), &sub2Res)
	destID2 := sub2Res.Data.ID

	reqVerify2 := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+destID2+"/verify", bytes.NewBufferString(`{"status":"verified"}`))
	reqVerify2.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqVerify2.Header.Set("Content-Type", "application/json")
	recVerify2 := httptest.NewRecorder()
	r.ServeHTTP(recVerify2, reqVerify2)
	if recVerify2.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on verify, got %d: %s", recVerify2.Code, recVerify2.Body.String())
	}

	select {
	case ev := <-spy.statusCalled:
		if ev.Status != "verified" || ev.DestinationID != destID2 || ev.UserID != "usr-001" {
			t.Fatalf("unexpected verified status event: %+v", ev)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("timed out waiting for NotifySubmissionStatus on verification")
	}

	reqMyQuery := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/my-submissions?user_id=usr-001", nil)
	recMyQuery := httptest.NewRecorder()
	r.ServeHTTP(recMyQuery, reqMyQuery)
	if recMyQuery.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on /my-submissions?user_id=usr-001, got %d: %s", recMyQuery.Code, recMyQuery.Body.String())
	}
	var myQueryRes struct {
		Total        int                  `json:"total"`
		Destinations []models.Destination `json:"destinations"`
	}
	_ = json.Unmarshal(recMyQuery.Body.Bytes(), &myQueryRes)
	if myQueryRes.Total != 1 || myQueryRes.Destinations[0].ID != destID2 || myQueryRes.Destinations[0].VerificationStatus != "verified" {
		t.Fatalf("unexpected query my-submissions result: %+v", myQueryRes)
	}

	// 5. Missing user_id / token -> 400; invalid token -> 401
	recMissing := httptest.NewRecorder()
	r.ServeHTTP(recMissing, httptest.NewRequest(http.MethodGet, "/api/v1/destinations/my-submissions", nil))
	if recMissing.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 Bad Request when missing user_id/token, got %d", recMissing.Code)
	}

	reqInvalid := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/my-submissions", nil)
	reqInvalid.Header.Set("Authorization", "Bearer bad-token")
	recInvalid := httptest.NewRecorder()
	r.ServeHTTP(recInvalid, reqInvalid)
	if recInvalid.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 Unauthorized for invalid token, got %d", recInvalid.Code)
	}
}

func TestPostgresRepository_NilDBCreateCMSWithRelationsFallback(t *testing.T) {
	repo := NewPostgresRepository(nil)

	created := repo.CreateCMS(models.Destination{
		ID:                 "dest-nil-db-01",
		Name:               "Air Terjun Nil DB Safe",
		Category:           "Budaya & Nagari",
		CityRegency:        "Kab. Tanah Datar",
		Description:        "Pengujian fallback aman CreateCMS saat db bernilai nil.",
		Latitude:           -0.4600,
		Longitude:          100.5600,
		CoverImage:         "https://example.com/nil-db.jpg",
		IsHiddenGem:        true,
		VerificationStatus: "pending",
		SubmittedByUserID:  "usr-nil-db",
		ContributorName:    "Tester NilDB",
		MedanIndicator: &models.MedanIndicator{
			VehicleAccess:  "Hanya Motor",
			TrekkingLevel:  "Sedang",
			CellularSignal: "Blank Spot",
			Facilities:     "Belum Ada",
			GuideNeed:      "Disarankan",
		},
		Tips: []models.LocalTip{
			{
				ID:          "tip-nil-db-01",
				Title:       "Tips Kelestarian",
				Category:    "kelestarian_alam",
				Content:     "Jaga kebersihan sumber air.",
				IsImportant: true,
			},
		},
	})

	if created.ID != "dest-nil-db-01" {
		t.Fatalf("expected created ID 'dest-nil-db-01', got %q", created.ID)
	}
	if created.CategoryID != "cat-budaya-nagari" {
		t.Fatalf("expected CategoryID 'cat-budaya-nagari', got %q", created.CategoryID)
	}

	subs := repo.FindBySubmittedUser("usr-nil-db")
	if len(subs) != 1 || subs[0].ID != "dest-nil-db-01" || subs[0].MedanIndicator == nil || len(subs[0].Tips) != 1 {
		t.Fatalf("expected fallback submission with MedanIndicator & Tips, got %+v", subs)
	}
}

func TestGetDestinations_UsesAdminGlobalDiscoveryRadiusWhenOmitted(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	now := time.Now()
	repo.CreateCMS(models.Destination{
		ID:                 "dest-harau-newly",
		Name:               "Harau Global Radius",
		Category:           "Alam & Geopark",
		CityRegency:        "Kab. Lima Puluh Kota",
		Latitude:           -0.1023,
		Longitude:          100.6728,
		VerificationStatus: "verified",
		VerifiedAt:         &now,
	})

	pushSvc := push.NewService(push.NewRepository(), nil, 100)
	svc := NewServiceWithNotifier(repo, pushSvc, 100)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	handler := NewHandler(svc, cache)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Omitted radius_km uses default 100km -> Harau (~98km from Padang) is included
	rec100 := httptest.NewRecorder()
	r.ServeHTTP(rec100, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&lat=-0.9471&lng=100.4172", nil))
	var list100 []models.Destination
	_ = json.Unmarshal(rec100.Body.Bytes(), &list100)
	if len(list100) != 1 || list100[0].ID != "dest-harau-newly" {
		t.Fatalf("expected Harau within 100km global default, got %+v", list100)
	}

	// 2. Admin lowers global setting to 50km & flushes cache -> omitted radius_km excludes Harau (~98km)
	if _, err := pushSvc.SetDiscoveryRadiusKm(50); err != nil {
		t.Fatalf("SetDiscoveryRadiusKm(50) failed: %v", err)
	}
	cache.FlushAll()

	rec50 := httptest.NewRecorder()
	r.ServeHTTP(rec50, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&lat=-0.9471&lng=100.4172", nil))
	var list50 []models.Destination
	_ = json.Unmarshal(rec50.Body.Bytes(), &list50)
	if len(list50) != 0 {
		t.Fatalf("expected 0 destinations after global radius lowered to 50km, got %+v", list50)
	}

	// 3. Explicit radius_km=150 query override still works
	recExplicit := httptest.NewRecorder()
	r.ServeHTTP(recExplicit, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&lat=-0.9471&lng=100.4172&radius_km=150", nil))
	var listExplicit []models.Destination
	_ = json.Unmarshal(recExplicit.Body.Bytes(), &listExplicit)
	if len(listExplicit) != 1 || listExplicit[0].ID != "dest-harau-newly" {
		t.Fatalf("expected Harau with explicit radius_km=150 override, got %+v", listExplicit)
	}
}

func TestCMS_UpdateCoverImagePersistenceAndValidation(t *testing.T) {
	tmpUploadDir := t.TempDir()
	t.Setenv("PUBLIC_UPLOAD_DIR", tmpUploadDir)
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")

	r := setupTestRouter()

	const validWebPDataURI = "data:image/webp;base64,UklGRh4AAABXRUJQVlA4TBEAAAAvAAAAAAfQ//73v/+BiOh/AAA="

	// 1. Update cover_image with valid Base64 WebP Data URI auto-externalizes to file + short URL
	updatePayload, _ := json.Marshal(map[string]any{
		"cover_image": validWebPDataURI,
	})
	reqPut := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-001", bytes.NewBuffer(updatePayload))
	reqPut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqPut.Header.Set("Content-Type", "application/json")
	recPut := httptest.NewRecorder()
	r.ServeHTTP(recPut, reqPut)

	if recPut.Code != http.StatusOK {
		t.Fatalf("expected 200 OK updating cover_image, got %d: %s", recPut.Code, recPut.Body.String())
	}

	reqGet := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001", nil)
	recGet := httptest.NewRecorder()
	r.ServeHTTP(recGet, reqGet)
	if recGet.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on GET destination, got %d", recGet.Code)
	}
	var got models.Destination
	if err := json.Unmarshal(recGet.Body.Bytes(), &got); err != nil {
		t.Fatalf("failed to decode destination response: %v", err)
	}
	if !strings.HasPrefix(got.CoverImage, "/api/v1/uploads/destinations/") || !strings.HasSuffix(got.CoverImage, ".webp") {
		t.Fatalf("expected cover_image to externalize to /api/v1/uploads/destinations/*.webp, got %q", got.CoverImage)
	}

	// 1b. Direct multipart upload endpoint POST /api/v1/destinations/upload-photo returns short URL
	var mpBuf bytes.Buffer
	mpWriter := multipart.NewWriter(&mpBuf)
	part, err := mpWriter.CreateFormFile("file", "ruang_riang.png")
	if err != nil {
		t.Fatalf("failed to create multipart part: %v", err)
	}
	pngBytes, _ := base64.StdEncoding.DecodeString("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")
	_, _ = part.Write(pngBytes)
	_ = mpWriter.Close()
	reqUpload := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/upload-photo", &mpBuf)
	reqUpload.Header.Set("Content-Type", mpWriter.FormDataContentType())
	recUpload := httptest.NewRecorder()
	r.ServeHTTP(recUpload, reqUpload)
	if recUpload.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created from upload-photo, got %d: %s", recUpload.Code, recUpload.Body.String())
	}
	var upResp struct {
		Status string `json:"status"`
		Data   struct {
			URL     string `json:"url"`
			Storage string `json:"storage"`
		} `json:"data"`
	}
	if err := json.Unmarshal(recUpload.Body.Bytes(), &upResp); err != nil {
		t.Fatalf("failed to decode upload-photo response: %v", err)
	}
	if upResp.Status != "success" || !strings.HasPrefix(upResp.Data.URL, "/api/v1/uploads/destinations/") {
		t.Fatalf("unexpected upload-photo response: %+v", upResp)
	}

	// 2. Reject invalid cover_image formats on PUT and POST with 400 Bad Request
	for _, badCover := range []string{"javascript:alert(1)", "data:image/png;base64,!!!invalid!!!"} {
		badPutBody, _ := json.Marshal(map[string]any{"cover_image": badCover})
		reqBadPut := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-001", bytes.NewBuffer(badPutBody))
		reqBadPut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqBadPut.Header.Set("Content-Type", "application/json")
		recBadPut := httptest.NewRecorder()
		r.ServeHTTP(recBadPut, reqBadPut)
		if recBadPut.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request on PUT invalid cover_image %q, got %d: %s", badCover, recBadPut.Code, recBadPut.Body.String())
		}

		badPostBody, _ := json.Marshal(map[string]any{"name": "Destinasi Uji", "cover_image": badCover})
		reqBadPost := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBuffer(badPostBody))
		reqBadPost.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqBadPost.Header.Set("Content-Type", "application/json")
		recBadPost := httptest.NewRecorder()
		r.ServeHTTP(recBadPost, reqBadPost)
		if recBadPost.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request on POST invalid cover_image %q, got %d: %s", badCover, recBadPost.Code, recBadPost.Body.String())
		}
	}

	// 3. PostgresRepository with nil DB still updates fallback CoverImage without panicking
	pgRepo := NewPostgresRepository(nil)
	updated, err := pgRepo.UpdateCMS("dest-001", models.Destination{CoverImage: "https://example.com/updated-pg.jpg"})
	if err != nil {
		t.Fatalf("expected nil-DB UpdateCMS to succeed, got err: %v", err)
	}
	if updated.CoverImage != "https://example.com/updated-pg.jpg" {
		t.Fatalf("expected updated CoverImage on postgresRepository, got %q", updated.CoverImage)
	}

	// 4. Repeated CreateCMS with the same ID upserts without duplicate rows
	memRepo := NewRepository()
	beforeCount := len(memRepo.FindAllWithSpatial(SpatialFilterParams{IncludePending: true}))
	memRepo.CreateCMS(models.Destination{ID: "dest-dup-1", Name: "Pertama", CoverImage: "https://example.com/a.jpg"})
	memRepo.CreateCMS(models.Destination{ID: "dest-dup-1", Name: "Kedua", CoverImage: "https://example.com/b.jpg"})
	afterList := memRepo.FindAllWithSpatial(SpatialFilterParams{IncludePending: true})
	if len(afterList) != beforeCount+1 {
		t.Fatalf("expected CreateCMS upsert to add 1 row, got delta %d", len(afterList)-beforeCount)
	}
}

func TestGetDestinations_NewlyApprovedWithoutGPS_FiltersByAdminRadius(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	now := time.Now()

	repo.CreateCMS(models.Destination{
		ID:                 "dest-no-gps-far",
		Name:               "eww",
		CityRegency:        "Kota Padang",
		Latitude:           0.503396,
		Longitude:          101.420685,
		DistanceKm:         258.9,
		VerificationStatus: "verified",
		VerifiedAt:         &now,
	})
	repo.CreateCMS(models.Destination{
		ID:                 "dest-no-gps-near",
		Name:               "aw",
		CityRegency:        "Kota Bukittinggi",
		Latitude:           -0.3056,
		Longitude:          100.3692,
		DistanceKm:         94.4,
		VerificationStatus: "verified",
		VerifiedAt:         &now,
	})

	pushSvc := push.NewService(push.NewRepository(), nil, 100)
	svc := NewServiceWithNotifier(repo, pushSvc, 100)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	handler := NewHandler(svc, cache)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Default 100km without GPS excludes distance_km=258.9 and keeps 94.4
	rec100 := httptest.NewRecorder()
	r.ServeHTTP(rec100, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&recent_days=14", nil))
	var list100 []models.Destination
	_ = json.Unmarshal(rec100.Body.Bytes(), &list100)
	if len(list100) != 1 || list100[0].ID != "dest-no-gps-near" {
		t.Fatalf("expected only dest-no-gps-near within 100km without GPS, got %+v", list100)
	}

	// 2. Lowering admin radius to 50km excludes 94.4km as well
	if _, err := pushSvc.SetDiscoveryRadiusKm(50); err != nil {
		t.Fatalf("SetDiscoveryRadiusKm(50) failed: %v", err)
	}
	cache.FlushAll()

	rec50 := httptest.NewRecorder()
	r.ServeHTTP(rec50, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&recent_days=14", nil))
	var list50 []models.Destination
	_ = json.Unmarshal(rec50.Body.Bytes(), &list50)
	if len(list50) != 0 {
		t.Fatalf("expected 0 destinations within 50km without GPS, got %+v", list50)
	}
}

func TestCMS_UpdateCoordinatesAndDistancePersistence(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	now := time.Now()

	repo.CreateCMS(models.Destination{
		ID:                 "dest-edit-gps",
		Name:               "Spot Awal Jauh",
		CityRegency:        "Kota Padang",
		Latitude:           0.503396,
		Longitude:          101.420685,
		DistanceKm:         258.9,
		VerificationStatus: "verified",
		VerifiedAt:         &now,
	})

	svc := NewService(repo)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	handler := NewHandler(svc, cache)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// Invalid coordinates must be rejected with 400
	badBody, _ := json.Marshal(map[string]any{"latitude": 120.0, "longitude": 100.4})
	reqBad := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-edit-gps", bytes.NewBuffer(badBody))
	reqBad.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqBad.Header.Set("Content-Type", "application/json")
	recBad := httptest.NewRecorder()
	r.ServeHTTP(recBad, reqBad)
	if recBad.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 Bad Request for invalid latitude, got %d: %s", recBad.Code, recBad.Body.String())
	}

	// Update coordinates to near Padang (-0.95, 100.37) -> newly_approved with Padang GPS now includes it
	editBody, _ := json.Marshal(map[string]any{
		"latitude":        -0.95,
		"longitude":       100.37,
		"distance_km":     6.8,
		"travel_time_min": 18,
	})
	reqEdit := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-edit-gps", bytes.NewBuffer(editBody))
	reqEdit.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqEdit.Header.Set("Content-Type", "application/json")
	recEdit := httptest.NewRecorder()
	r.ServeHTTP(recEdit, reqEdit)
	if recEdit.Code != http.StatusOK {
		t.Fatalf("expected 200 OK updating coordinates, got %d: %s", recEdit.Code, recEdit.Body.String())
	}

	recNear := httptest.NewRecorder()
	r.ServeHTTP(recNear, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&recent_days=14&lat=-0.9471&lng=100.4172", nil))
	var nearList []models.Destination
	_ = json.Unmarshal(recNear.Body.Bytes(), &nearList)
	if len(nearList) != 1 || nearList[0].ID != "dest-edit-gps" {
		t.Fatalf("expected edited destination to match Padang radius after coordinate update, got %+v", nearList)
	}
}

func TestResolveGoogleMapsURL_RejectsNonGoogleAndUnauthenticated(t *testing.T) {
	r := setupTestRouter()

	// 1. Unauthenticated rejected with 401
	reqUnauth := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations/resolve-maps-url", bytes.NewBufferString(`{"url":"https://maps.app.goo.gl/test"}`))
	reqUnauth.Header.Set("Content-Type", "application/json")
	recUnauth := httptest.NewRecorder()
	r.ServeHTTP(recUnauth, reqUnauth)
	if recUnauth.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 Unauthorized, got %d", recUnauth.Code)
	}

	// 2. Non-Google / SSRF hosts rejected with 400
	for _, badURL := range []string{"http://127.0.0.1:8080/health", "https://evil.example.com/maps", "javascript:alert(1)"} {
		body, _ := json.Marshal(map[string]string{"url": badURL})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations/resolve-maps-url", bytes.NewBuffer(body))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("expected 400 Bad Request for non-Google URL %q, got %d: %s", badURL, rec.Code, rec.Body.String())
		}
	}
}

func TestAdminDestinationSubmissions_HistoryCountsSortingAndAuth(t *testing.T) {
	r := setupTestRouter()

	// 1. Auth guard: 401 unauthenticated, 403 tourist
	reqUnauth := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/submissions", nil)
	recUnauth := httptest.NewRecorder()
	r.ServeHTTP(recUnauth, reqUnauth)
	if recUnauth.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 Unauthorized, got %d", recUnauth.Code)
	}

	reqTourist := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/submissions", nil)
	reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	recTourist := httptest.NewRecorder()
	r.ServeHTTP(recTourist, reqTourist)
	if recTourist.Code != http.StatusForbidden {
		t.Fatalf("expected 403 Forbidden for tourist, got %d", recTourist.Code)
	}

	// 2. Invalid status filter -> 400 Bad Request
	reqBadStatus := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/submissions?status=bogus", nil)
	reqBadStatus.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	recBadStatus := httptest.NewRecorder()
	r.ServeHTTP(recBadStatus, reqBadStatus)
	if recBadStatus.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 Bad Request for invalid status, got %d: %s", recBadStatus.Code, recBadStatus.Body.String())
	}

	// 3. Admin-created destination must NOT appear in tourist submission history
	adminCreateBody, _ := json.Marshal(map[string]any{
		"name":         "Destinasi Resmi Dinas",
		"category":     "Budaya & Nagari",
		"city_regency": "Kota Padang",
		"description":  "Destinasi resmi yang dibuat langsung oleh admin dinas pariwisata.",
		"latitude":     -0.9100,
		"longitude":    100.3800,
		"cover_image":  "https://example.com/admin-official.jpg",
		"medan_indicator": map[string]any{
			"vehicle_access":  "Mobil Pribadi",
			"cellular_signal": "4G Kuat",
			"guide_need":      "Mandiri",
		},
	})
	reqAdminCreate := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBuffer(adminCreateBody))
	reqAdminCreate.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqAdminCreate.Header.Set("Content-Type", "application/json")
	recAdminCreate := httptest.NewRecorder()
	r.ServeHTTP(recAdminCreate, reqAdminCreate)
	if recAdminCreate.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created for admin destination, got %d: %s", recAdminCreate.Code, recAdminCreate.Body.String())
	}

	// 4. Create 3 tourist submissions: pending, verified, rejected
	submitGem := func(name, userID, contributor string, lat, lng float64) string {
		payload, _ := json.Marshal(map[string]any{
			"user_id":      userID,
			"contributor":  contributor,
			"name":         name,
			"category":     "Hidden Gem",
			"city_regency": "Kab. Agam",
			"description":  "Air terjun tersembunyi yang sangat asri dan alami.",
			"latitude":     lat,
			"longitude":    lng,
			"cover_image":     "https://example.com/gem.jpg",
			"tips_menjaga":    "Jangan membuang sampah sembarangan di area air terjun.",
			"vehicle_access":  "Motor",
			"cellular_signal": "Sinyal Lemah",
			"guide_need":      "Disarankan",
			"trekking_level":  "Sedang",
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(payload))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		if rec.Code != http.StatusCreated {
			t.Fatalf("failed to submit %s: %d %s", name, rec.Code, rec.Body.String())
		}
		var res struct {
			Data models.Destination `json:"data"`
		}
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		return res.Data.ID
	}

	idPending := submitGem("Gem Pending Satu", "usr-101", "Budi Santoso", -0.2100, 100.2100)
	time.Sleep(5 * time.Millisecond)
	idVerified := submitGem("Gem Verified Dua", "usr-102", "Sari Minang", -0.2500, 100.2500)
	time.Sleep(5 * time.Millisecond)
	idRejected := submitGem("Gem Rejected Tiga", "usr-103", "Andi Rantau", -0.2900, 100.2900)

	// Verify second, reject third (third becomes newest activity)
	time.Sleep(5 * time.Millisecond)
	reqVer := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+idVerified+"/verify", bytes.NewBufferString(`{"status":"verified"}`))
	reqVer.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqVer.Header.Set("Content-Type", "application/json")
	recVer := httptest.NewRecorder()
	r.ServeHTTP(recVer, reqVer)
	if recVer.Code != http.StatusOK {
		t.Fatalf("failed to verify %s: %d", idVerified, recVer.Code)
	}

	time.Sleep(5 * time.Millisecond)
	reqRej := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+idRejected+"/verify", bytes.NewBufferString(`{"status":"rejected","admin_notes":"Foto kurang jelas"}`))
	reqRej.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	reqRej.Header.Set("Content-Type", "application/json")
	recRej := httptest.NewRecorder()
	r.ServeHTTP(recRej, reqRej)
	if recRej.Code != http.StatusOK {
		t.Fatalf("failed to reject %s: %d", idRejected, recRej.Code)
	}

	// 5. Query all submissions (Pokdarwis & Admin both allowed) -> excludes seeded & admin-created
	reqAll := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/submissions?status=all", nil)
	reqAll.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	recAll := httptest.NewRecorder()
	r.ServeHTTP(recAll, reqAll)
	if recAll.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for pokdarwis submissions, got %d: %s", recAll.Code, recAll.Body.String())
	}

	var allRes AdminSubmissionsResponse
	if err := json.Unmarshal(recAll.Body.Bytes(), &allRes); err != nil {
		t.Fatalf("failed to decode AdminSubmissionsResponse: %v", err)
	}
	if allRes.Total != 3 || len(allRes.Destinations) != 3 {
		t.Fatalf("expected 3 tourist submissions (excluding 20 seeded + admin-created), got total=%d len=%d", allRes.Total, len(allRes.Destinations))
	}
	if allRes.Counts.All != 3 || allRes.Counts.Pending != 1 || allRes.Counts.Verified != 1 || allRes.Counts.Rejected != 1 {
		t.Fatalf("unexpected counts: %+v", allRes.Counts)
	}
	if allRes.Destinations[0].ID != idRejected || allRes.Destinations[1].ID != idVerified || allRes.Destinations[2].ID != idPending {
		t.Fatalf("expected newest-first order [%s, %s, %s], got [%s, %s, %s]",
			idRejected, idVerified, idPending,
			allRes.Destinations[0].ID, allRes.Destinations[1].ID, allRes.Destinations[2].ID)
	}

	// 6. Query filtered statuses: counts stay full-breakdown while destinations are filtered
	for _, tc := range []struct {
		query      string
		expectedID string
	}{
		{"?status=pending", idPending},
		{"?status=verified", idVerified},
		{"?status=approved", idVerified},
		{"?status=rejected", idRejected},
	} {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/submissions"+tc.query, nil)
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("query %s expected 200, got %d", tc.query, rec.Code)
		}
		var res AdminSubmissionsResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.Total != 1 || len(res.Destinations) != 1 || res.Destinations[0].ID != tc.expectedID {
			t.Fatalf("query %s expected [%s], got %+v", tc.query, tc.expectedID, res.Destinations)
		}
		if res.Counts.All != 3 || res.Counts.Pending != 1 || res.Counts.Verified != 1 || res.Counts.Rejected != 1 {
			t.Fatalf("query %s expected full counts {3,1,1,1}, got %+v", tc.query, res.Counts)
		}
	}
}

func TestAdminDestinationSubmissions_EditReapproveAndDeleteLifecycle(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	spy := newSpyDestinationNotifier()
	svc := NewServiceWithNotifier(repo, spy, 100)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	handler := NewHandler(svc, cache)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Submit a pending hidden gem with cellular_signal
	subBody, _ := json.Marshal(map[string]any{
		"user_id":         "usr-edit-test",
		"contributor":     "Rani Kontributor",
		"name":            "Sarasah Uji Edit",
		"category":        "Hidden Gem",
		"city_regency":    "Kab. Lima Puluh Kota",
		"description":     "Sarasah jernih yang belum terdata lengkap.",
		"latitude":        -0.1120,
		"longitude":       100.6750,
		"estimated_cost":  5000,
		"cover_image":     "https://example.com/sarasah-edit.jpg",
		"tips_menjaga":    "Bawa pulang sampah pribadi.",
		"vehicle_access":  "Hanya Motor",
		"trekking_level":  "Sedang",
		"cellular_signal": "Blank Spot",
		"facilities":      "Belum Ada",
		"guide_need":      "Disarankan",
	})
	reqSub := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(subBody))
	reqSub.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqSub.Header.Set("Content-Type", "application/json")
	recSub := httptest.NewRecorder()
	r.ServeHTTP(recSub, reqSub)
	if recSub.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created, got %d: %s", recSub.Code, recSub.Body.String())
	}
	var subRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recSub.Body.Bytes(), &subRes)
	subID := subRes.Data.ID

	// 2. Edit pending submission via PUT (without cellular_signal) -> persists fields, preserves cellular_signal & status 'pending', stays out of /destinations
	editPendingBody, _ := json.Marshal(map[string]any{
		"name":           "Sarasah Uji Edit (Revisi Admin)",
		"estimated_cost": 12000,
		"opening_hours":  "07.00 - 17.00 WIB",
		"elevation_m":    610,
		"medan_indicator": map[string]any{
			"vehicle_access": "Mobil OK",
			"trekking_level": "Mudah (Datar)",
			"facilities":     "Toilet & Parkir Ada",
			"guide_need":     "Mandiri",
		},
		"tips": []map[string]any{
			{
				"id":          "tip-rev-1",
				"category_id": "cat-rule-lingkungan",
				"title":       "Jaga Kebersihan",
				"content":     "Dilarang membuang plastik ke aliran sungai.",
			},
		},
	})
	reqPutPending := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/"+subID, bytes.NewBuffer(editPendingBody))
	reqPutPending.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqPutPending.Header.Set("Content-Type", "application/json")
	recPutPending := httptest.NewRecorder()
	r.ServeHTTP(recPutPending, reqPutPending)
	if recPutPending.Code != http.StatusOK {
		t.Fatalf("expected 200 OK editing pending submission, got %d: %s", recPutPending.Code, recPutPending.Body.String())
	}
	var editedPending models.Destination
	_ = json.Unmarshal(recPutPending.Body.Bytes(), &editedPending)
	if editedPending.VerificationStatus != "pending" {
		t.Fatalf("editing pending submission must keep status 'pending', got %q", editedPending.VerificationStatus)
	}
	if editedPending.EstimatedCost != 12000 || editedPending.OpeningHours != "07.00 - 17.00 WIB" || editedPending.ElevationM != 610 {
		t.Fatalf("expected updated metadata to persist, got cost=%v hours=%q elev=%d", editedPending.EstimatedCost, editedPending.OpeningHours, editedPending.ElevationM)
	}
	if editedPending.MedanIndicator == nil || editedPending.MedanIndicator.VehicleAccess != "Mobil OK" || editedPending.MedanIndicator.CellularSignal != "Blank Spot" {
		t.Fatalf("expected updated medan_indicator while preserving CellularSignal 'Blank Spot', got %+v", editedPending.MedanIndicator)
	}
	if len(editedPending.Tips) != 1 || editedPending.Tips[0].Content != "Dilarang membuang plastik ke aliran sungai." {
		t.Fatalf("expected updated tips to persist, got %+v", editedPending.Tips)
	}

	// Confirm still excluded from public GET /destinations
	recPubBefore := httptest.NewRecorder()
	r.ServeHTTP(recPubBefore, httptest.NewRequest(http.MethodGet, "/api/v1/destinations", nil))
	var pubBefore []models.Destination
	_ = json.Unmarshal(recPubBefore.Body.Bytes(), &pubBefore)
	for _, d := range pubBefore {
		if d.ID == subID {
			t.Fatalf("pending edited submission %s must NOT appear in public /destinations", subID)
		}
	}

	// 3. Reject, edit rejected (status remains rejected), then re-approve -> clears admin_notes & publishes + pushes
	reqReject := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+subID+"/verify", bytes.NewBufferString(`{"status":"rejected","admin_notes":"Koordinat perlu diperjelas"}`))
	reqReject.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqReject.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(httptest.NewRecorder(), reqReject)

	reqPutRej := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/"+subID, bytes.NewBufferString(`{"description":"Deskripsi sudah diperbaiki oleh admin sebelum disetujui ulang."}`))
	reqPutRej.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqPutRej.Header.Set("Content-Type", "application/json")
	recPutRej := httptest.NewRecorder()
	r.ServeHTTP(recPutRej, reqPutRej)
	var editedRej models.Destination
	_ = json.Unmarshal(recPutRej.Body.Bytes(), &editedRej)
	if editedRej.VerificationStatus != "rejected" {
		t.Fatalf("editing rejected submission must keep status 'rejected', got %q", editedRej.VerificationStatus)
	}

	reqReapprove := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/destinations/"+subID+"/verify", bytes.NewBufferString(`{"status":"verified"}`))
	reqReapprove.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqReapprove.Header.Set("Content-Type", "application/json")
	recReapprove := httptest.NewRecorder()
	r.ServeHTTP(recReapprove, reqReapprove)
	if recReapprove.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on re-approve, got %d: %s", recReapprove.Code, recReapprove.Body.String())
	}
	if waiter, ok := svc.(interface{ WaitPendingNotifications() }); ok {
		waiter.WaitPendingNotifications()
	}

	var reapproveRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recReapprove.Body.Bytes(), &reapproveRes)
	if reapproveRes.Data.VerificationStatus != "verified" || reapproveRes.Data.AdminNotes != "" || reapproveRes.Data.VerifiedAt == nil {
		t.Fatalf("expected re-approve to set verified, clear admin_notes, and set verified_at, got %+v", reapproveRes.Data)
	}
	if spy.count() != 1 {
		t.Fatalf("expected 1 push dispatch on re-approve, got %d", spy.count())
	}

	// Confirm visible in public /destinations now
	recPubAfter := httptest.NewRecorder()
	r.ServeHTTP(recPubAfter, httptest.NewRequest(http.MethodGet, "/api/v1/destinations", nil))
	var pubAfter []models.Destination
	_ = json.Unmarshal(recPubAfter.Body.Bytes(), &pubAfter)
	foundInPub := false
	for _, d := range pubAfter {
		if d.ID == subID {
			foundInPub = true
			break
		}
	}
	if !foundInPub {
		t.Fatalf("expected re-approved submission %s to appear in public /destinations", subID)
	}

	// 4. Delete permanently removes from both /admin/destinations/submissions and /destinations
	reqDel := httptest.NewRequest(http.MethodDelete, "/api/v1/admin/destinations/"+subID, nil)
	reqDel.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	recDel := httptest.NewRecorder()
	r.ServeHTTP(recDel, reqDel)
	if recDel.Code != http.StatusOK {
		t.Fatalf("expected 200 OK deleting submission, got %d: %s", recDel.Code, recDel.Body.String())
	}

	reqSubAfterDel := httptest.NewRequest(http.MethodGet, "/api/v1/admin/destinations/submissions?status=all", nil)
	reqSubAfterDel.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	recSubAfterDel := httptest.NewRecorder()
	r.ServeHTTP(recSubAfterDel, reqSubAfterDel)
	var afterDelRes AdminSubmissionsResponse
	_ = json.Unmarshal(recSubAfterDel.Body.Bytes(), &afterDelRes)
	if afterDelRes.Total != 0 {
		t.Fatalf("expected 0 submissions after permanent delete, got %d", afterDelRes.Total)
	}
}

func TestApproveAndMergeNewTours_SetsVerifiedAtAndDispatchesRadiusPush(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	spy := newSpyDestinationNotifier()
	svc := NewServiceWithNotifier(repo, spy, 100)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	created, err := svc.CreateNewTour(models.NewTour{
		ID:          "nt-test-radius-01",
		UserID:      "usr-tour-01",
		Name:        "Air Terjun Ngalau Test",
		CityRegency: "Kab. Lima Puluh Kota",
		Latitude:    -0.1132,
		Longitude:   100.6721,
	})
	if err != nil {
		t.Fatalf("CreateNewTour failed: %v", err)
	}

	req := httptest.NewRequest(http.MethodPut, "/api/v1/admin/new-tours/"+created.ID+"/approve", nil)
	req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on approve new_tour, got %d: %s", rec.Code, rec.Body.String())
	}

	svc.(interface{ WaitPendingNotifications() }).WaitPendingNotifications()

	if len(spy.events) != 1 {
		t.Fatalf("expected 1 NotifyNewDestination event, got %d", len(spy.events))
	}
	if spy.events[0].RadiusKm != 100 {
		t.Fatalf("expected RadiusKm=100, got %v", spy.events[0].RadiusKm)
	}

	// Idempotent re-approve harus mengembalikan destinasi yang sama dan tidak mengirim push kedua
	reqSecond := httptest.NewRequest(http.MethodPut, "/api/v1/admin/new-tours/"+created.ID+"/approve", nil)
	reqSecond.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	recSecond := httptest.NewRecorder()
	r.ServeHTTP(recSecond, reqSecond)
	if recSecond.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on idempotent re-approve, got %d: %s", recSecond.Code, recSecond.Body.String())
	}
	svc.(interface{ WaitPendingNotifications() }).WaitPendingNotifications()
	if len(spy.events) != 1 {
		t.Fatalf("expected idempotent re-approve to keep NotifyNewDestination count at 1, got %d", len(spy.events))
	}

	recNewly := httptest.NewRecorder()
	r.ServeHTTP(recNewly, httptest.NewRequest(http.MethodGet, "/api/v1/destinations?newly_approved=true&recent_days=14&lat=-0.1132&lng=100.6721", nil))
	var list []models.Destination
	_ = json.Unmarshal(recNewly.Body.Bytes(), &list)
	found := false
	for _, d := range list {
		if d.ID == spy.events[0].DestinationID && d.IsNew && d.VerifiedAt != nil {
			found = true
		}
	}
	if !found {
		t.Fatalf("expected approved new_tour in newly_approved query with is_new=true and verified_at!=nil, got %+v", list)
	}
}

func TestMergeNewTours_HydratesFromSubmissionsAndSetsVerifiedAt(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	spy := newSpyDestinationNotifier()
	svc := NewServiceWithNotifier(repo, spy, 120)
	handler := NewHandler(svc, nil)
	handler.RegisterRoutes(r.Group("/api/v1"))

	mergePayload := []byte(`{
		"submission_ids": ["nt-ephemeral-01"],
		"submissions": [{
			"id": "nt-ephemeral-01",
			"user_id": "usr-01",
			"name": "Puncak Batu Kapur",
			"city_regency": "Kab. Solok",
			"description": "Pemandangan bukit kapur",
			"latitude": -0.7891,
			"longitude": 100.6542
		}]
	}`)
	req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/new-tours/merge", bytes.NewBuffer(mergePayload))
	req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	req.Header.Set("Content-Type", "application/json")
	rec := httptest.NewRecorder()
	r.ServeHTTP(rec, req)
	if rec.Code != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
	}

	svc.(interface{ WaitPendingNotifications() }).WaitPendingNotifications()
	if len(spy.events) != 1 || spy.events[0].RadiusKm != 120 {
		t.Fatalf("expected 1 push event with RadiusKm=120, got %+v", spy.events)
	}
	spy.mu.Lock()
	gotStatusCount := len(spy.statusEvents)
	spy.mu.Unlock()
	if gotStatusCount != 1 {
		t.Fatalf("expected 1 submission status push event for contributor, got %d", gotStatusCount)
	}
}

func TestCategoryRequiresTrekkingAndAdminCRUD(t *testing.T) {
	r := setupTestRouter()

	// 1. GET /api/v1/categories mengembalikan flag requires_trekking akurat
	recCats := httptest.NewRecorder()
	r.ServeHTTP(recCats, httptest.NewRequest(http.MethodGet, "/api/v1/categories", nil))
	if recCats.Code != http.StatusOK {
		t.Fatalf("expected 200 OK, got %d", recCats.Code)
	}
	var catResp CategoriesResponse
	if err := json.Unmarshal(recCats.Body.Bytes(), &catResp); err != nil {
		t.Fatalf("decode categories failed: %v", err)
	}
	reqMap := make(map[string]bool)
	for _, c := range catResp.Categories {
		reqMap[c.ID] = c.RequiresTrekking
	}
	if !reqMap["cat-alam-geopark"] || !reqMap["cat-hidden-gem"] {
		t.Fatalf("expected Alam & Geopark and Hidden Gem to require trekking, got %+v", reqMap)
	}
	if reqMap["cat-kuliner"] || reqMap["cat-religi"] || reqMap["cat-budaya-nagari"] {
		t.Fatalf("expected Kuliner, Religi, Budaya to NOT require trekking, got %+v", reqMap)
	}

	// 2. RBAC: POST /api/v1/admin/categories ditolak untuk anon (401) & tourist (403)
	catBody := []byte(`{"name":"Gunung & Pendakian","description":"Jalur pendakian gunung Sumbar","requires_trekking":true}`)
	recAnon := httptest.NewRecorder()
	r.ServeHTTP(recAnon, httptest.NewRequest(http.MethodPost, "/api/v1/admin/categories", bytes.NewReader(catBody)))
	if recAnon.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 for anon, got %d", recAnon.Code)
	}
	reqTour := httptest.NewRequest(http.MethodPost, "/api/v1/admin/categories", bytes.NewReader(catBody))
	reqTour.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	recTour := httptest.NewRecorder()
	r.ServeHTTP(recTour, reqTour)
	if recTour.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for tourist, got %d", recTour.Code)
	}

	// 3. Admin menambah kategori baru "Gunung & Pendakian" (requires_trekking=true) -> 201
	reqAdd := httptest.NewRequest(http.MethodPost, "/api/v1/admin/categories", bytes.NewReader(catBody))
	reqAdd.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqAdd.Header.Set("Content-Type", "application/json")
	recAdd := httptest.NewRecorder()
	r.ServeHTTP(recAdd, reqAdd)
	if recAdd.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created for admin category, got %d: %s", recAdd.Code, recAdd.Body.String())
	}

	// 4. Usul destinasi kategori "Gunung & Pendakian" TANPA trekking_level -> 400 Bad Request
	reqMissingTrek := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBufferString(`{
		"name": "Puncak Gunung Marapi Utara",
		"category": "Gunung & Pendakian",
		"city_regency": "Kab. Agam",
		"description": "Jalur pendakian puncak gunung berapi aktif Sumatera Barat.",
		"latitude": -0.3810,
		"longitude": 100.4740,
		"cover_image": "https://example.com/marapi.jpg"
	}`))
	reqMissingTrek.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqMissingTrek.Header.Set("Content-Type", "application/json")
	recMissingTrek := httptest.NewRecorder()
	r.ServeHTTP(recMissingTrek, reqMissingTrek)
	if recMissingTrek.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 when trekking_level missing on requires_trekking category, got %d: %s", recMissingTrek.Code, recMissingTrek.Body.String())
	}

	// 5. Usul destinasi kategori "Gunung & Pendakian" DENGAN trekking_level -> 201 Created
	reqWithTrek := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBufferString(`{
		"name": "Puncak Gunung Marapi Utara",
		"category": "Gunung & Pendakian",
		"city_regency": "Kab. Agam",
		"description": "Jalur pendakian puncak gunung berapi aktif Sumatera Barat.",
		"latitude": -0.3810,
		"longitude": 100.4740,
		"cover_image": "https://example.com/marapi.jpg",
		"vehicle_access": "Motor",
		"cellular_signal": "Sinyal Lemah",
		"guide_need": "Wajib Pemandu",
		"trekking_level": "Ekstrem (Curam)"
	}`))
	reqWithTrek.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqWithTrek.Header.Set("Content-Type", "application/json")
	recWithTrek := httptest.NewRecorder()
	r.ServeHTTP(recWithTrek, reqWithTrek)
	if recWithTrek.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created with valid trekking_level, got %d: %s", recWithTrek.Code, recWithTrek.Body.String())
	}
	var trekRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recWithTrek.Body.Bytes(), &trekRes)
	if trekRes.Data.MedanIndicator == nil || trekRes.Data.MedanIndicator.TrekkingLevel != "Curam / Ekstrem" {
		t.Fatalf("expected normalized 'Curam / Ekstrem', got %+v", trekRes.Data.MedanIndicator)
	}

	// 6. Usul destinasi kategori "Kuliner" TANPA trekking_level -> 201 Created dengan trekking_level == "" (BUKAN "Sedang")
	reqKuliner := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBufferString(`{
		"name": "Kedai Sate Mak Syukur Baru",
		"category": "Kuliner",
		"city_regency": "Kota Padang Panjang",
		"description": "Kedai sate padang legendaris di pusat kota Padang Panjang.",
		"latitude": -0.4640,
		"longitude": 100.4050,
		"cover_image": "https://example.com/sate.jpg",
		"vehicle_access": "Mobil Pribadi",
		"cellular_signal": "4G Kuat",
		"guide_need": "Mandiri"
	}`))
	reqKuliner.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqKuliner.Header.Set("Content-Type", "application/json")
	recKuliner := httptest.NewRecorder()
	r.ServeHTTP(recKuliner, reqKuliner)
	if recKuliner.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created for Kuliner without trekking_level, got %d: %s", recKuliner.Code, recKuliner.Body.String())
	}
	var kulRes struct {
		Data models.Destination `json:"data"`
	}
	_ = json.Unmarshal(recKuliner.Body.Bytes(), &kulRes)
	if kulRes.Data.MedanIndicator == nil || kulRes.Data.MedanIndicator.TrekkingLevel != "" {
		t.Fatalf("expected empty trekking_level for Kuliner, got %+v", kulRes.Data.MedanIndicator)
	}

	// 7. Admin toggle requires_trekking=false lalu soft-delete kategori custom
	reqToggle := httptest.NewRequest(http.MethodPut, "/api/v1/admin/categories/cat-gunung-pendakian", bytes.NewBufferString(`{"requires_trekking":false}`))
	reqToggle.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqToggle.Header.Set("Content-Type", "application/json")
	recToggle := httptest.NewRecorder()
	r.ServeHTTP(recToggle, reqToggle)
	if recToggle.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on PUT category, got %d: %s", recToggle.Code, recToggle.Body.String())
	}

	reqDel := httptest.NewRequest(http.MethodDelete, "/api/v1/admin/categories/cat-gunung-pendakian", nil)
	reqDel.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	recDel := httptest.NewRecorder()
	r.ServeHTTP(recDel, reqDel)
	if recDel.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on DELETE category, got %d: %s", recDel.Code, recDel.Body.String())
	}

	recCatsAfter := httptest.NewRecorder()
	r.ServeHTTP(recCatsAfter, httptest.NewRequest(http.MethodGet, "/api/v1/categories", nil))
	var catRespAfter CategoriesResponse
	_ = json.Unmarshal(recCatsAfter.Body.Bytes(), &catRespAfter)
	if catRespAfter.Total != 5 {
		t.Fatalf("expected 5 active public categories after soft-delete, got %d", catRespAfter.Total)
	}
}

type spyScene360Creator struct {
	scenes []models.Scene360
}

func (s *spyScene360Creator) AddScene360CMS(scene models.Scene360) models.Scene360 {
	s.scenes = append(s.scenes, scene)
	return scene
}

func TestHiddenGem_UploadPanorama360AndAutoCreateScene(t *testing.T) {
	tmpDir := t.TempDir()
	t.Setenv("PUBLIC_UPLOAD_DIR", tmpDir)
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")

	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	svc := NewService(repo)
	spyScenes := &spyScene360Creator{}
	AttachScene360Creator(svc, spyScenes)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	handler := NewHandler(svc, cache)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Upload valid panorama 360° image -> 201 Created
	var mpBuf bytes.Buffer
	mpWriter := multipart.NewWriter(&mpBuf)
	part, err := mpWriter.CreateFormFile("file", "museum_360.png")
	if err != nil {
		t.Fatalf("failed to create multipart form file: %v", err)
	}
	pngBytes, _ := base64.StdEncoding.DecodeString("iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mP8z8BQDwAEhQGAhKmMIQAAAABJRU5ErkJggg==")
	_, _ = part.Write(pngBytes)
	_ = mpWriter.Close()

	reqPano := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/upload-panorama-360", &mpBuf)
	reqPano.Header.Set("Content-Type", mpWriter.FormDataContentType())
	recPano := httptest.NewRecorder()
	r.ServeHTTP(recPano, reqPano)
	if recPano.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created from upload-panorama-360, got %d: %s", recPano.Code, recPano.Body.String())
	}
	var panoResp struct {
		Status string `json:"status"`
		Data   struct {
			URL string `json:"url"`
		} `json:"data"`
	}
	if err := json.Unmarshal(recPano.Body.Bytes(), &panoResp); err != nil {
		t.Fatalf("failed to decode upload-panorama-360 response: %v", err)
	}
	if panoResp.Status != "success" || !strings.HasPrefix(panoResp.Data.URL, "/api/v1/uploads/scenes-360/") {
		t.Fatalf("unexpected upload-panorama-360 response: %+v", panoResp)
	}

	// 2. Reject non-image SVG payload on upload-panorama-360 -> 400 Bad Request
	var badBuf bytes.Buffer
	badWriter := multipart.NewWriter(&badBuf)
	badPart, _ := badWriter.CreateFormFile("file", "xss.svg")
	_, _ = badPart.Write([]byte(`<svg xmlns="http://www.w3.org/2000/svg"><script>alert(1)</script></svg>`))
	_ = badWriter.Close()
	reqBad := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/upload-panorama-360", &badBuf)
	reqBad.Header.Set("Content-Type", badWriter.FormDataContentType())
	recBad := httptest.NewRecorder()
	r.ServeHTTP(recBad, reqBad)
	if recBad.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 Bad Request for non-image panorama upload, got %d: %s", recBad.Code, recBad.Body.String())
	}

	// 3. Submit hidden gem with distinct cover_image & panorama_360_url -> auto-creates Scene360
	payload, _ := json.Marshal(map[string]any{
		"name":             "Museum Goedang Ransoem Uji 360",
		"city_regency":     "Kota Sawahlunto",
		"category":         "Sejarah & Budaya",
		"description":      "Museum dapur umum bersejarah peninggalan kolonial di Sawahlunto dengan koleksi asli.",
		"latitude":         -0.67896,
		"longitude":        100.78103,
		"cover_image":      "https://example.com/cover-museum.jpg",
		"panorama_360_url": panoResp.Data.URL,
		"tips_menjaga":     "Jaga kebersihan area museum dan tidak menyentuh artefak.",
		"vehicle_access":   "Mobil & Motor",
		"cellular_signal":  "4G Kuat",
		"guide_need":       "Opsional",
		"contributor":      "Jeny",
	})
	reqSub := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewBuffer(payload))
	reqSub.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqSub.Header.Set("Content-Type", "application/json")
	recSub := httptest.NewRecorder()
	r.ServeHTTP(recSub, reqSub)
	if recSub.Code != http.StatusCreated {
		t.Fatalf("expected 201 Created for hidden gem with panorama_360_url, got %d: %s", recSub.Code, recSub.Body.String())
	}
	if len(spyScenes.scenes) != 1 {
		t.Fatalf("expected 1 auto-created Scene360, got %d", len(spyScenes.scenes))
	}
	sc := spyScenes.scenes[0]
	if sc.PanoramaURL != panoResp.Data.URL {
		t.Fatalf("expected Scene360 PanoramaURL %q, got %q", panoResp.Data.URL, sc.PanoramaURL)
	}
	if sc.Type != "ground" || !sc.IsDefaultScene {
		t.Fatalf("expected Scene360 type=ground and is_default_scene=true, got %+v", sc)
	}
}

func TestCreateDestination_RejectsMissingMandatorySelectionFields(t *testing.T) {
	r := setupTestRouter()

	hiddenGemCases := []struct {
		name    string
		payload map[string]any
	}{
		{
			name: "missing city_regency",
			payload: map[string]any{
				"name": "Spot Tanpa Wilayah", "category": "Kuliner", "description": "Deskripsi lengkap minimal sepuluh karakter.",
				"latitude": -0.6100, "longitude": 100.4100, "cover_image": "https://example.com/a.jpg",
				"vehicle_access": "Motor", "cellular_signal": "4G Kuat", "guide_need": "Mandiri",
			},
		},
		{
			name: "missing category",
			payload: map[string]any{
				"name": "Spot Tanpa Kategori", "city_regency": "Kota Padang", "description": "Deskripsi lengkap minimal sepuluh karakter.",
				"latitude": -0.6200, "longitude": 100.4200, "cover_image": "https://example.com/a.jpg",
				"vehicle_access": "Motor", "cellular_signal": "4G Kuat", "guide_need": "Mandiri",
			},
		},
		{
			name: "missing vehicle_access",
			payload: map[string]any{
				"name": "Spot Tanpa Akses", "category": "Kuliner", "city_regency": "Kota Padang", "description": "Deskripsi lengkap minimal sepuluh karakter.",
				"latitude": -0.6300, "longitude": 100.4300, "cover_image": "https://example.com/a.jpg",
				"cellular_signal": "4G Kuat", "guide_need": "Mandiri",
			},
		},
		{
			name: "missing cellular_signal",
			payload: map[string]any{
				"name": "Spot Tanpa Sinyal", "category": "Kuliner", "city_regency": "Kota Padang", "description": "Deskripsi lengkap minimal sepuluh karakter.",
				"latitude": -0.6400, "longitude": 100.4400, "cover_image": "https://example.com/a.jpg",
				"vehicle_access": "Motor", "guide_need": "Mandiri",
			},
		},
		{
			name: "missing guide_need",
			payload: map[string]any{
				"name": "Spot Tanpa Pemandu", "category": "Kuliner", "city_regency": "Kota Padang", "description": "Deskripsi lengkap minimal sepuluh karakter.",
				"latitude": -0.6500, "longitude": 100.4500, "cover_image": "https://example.com/a.jpg",
				"vehicle_access": "Motor", "cellular_signal": "4G Kuat",
			},
		},
	}

	for _, tc := range hiddenGemCases {
		t.Run("hidden-gem_"+tc.name, func(t *testing.T) {
			b, _ := json.Marshal(tc.payload)
			req := httptest.NewRequest(http.MethodPost, "/api/v1/destinations/hidden-gem", bytes.NewReader(b))
			req.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
			req.Header.Set("Content-Type", "application/json")
			rec := httptest.NewRecorder()
			r.ServeHTTP(rec, req)
			if rec.Code != http.StatusBadRequest {
				t.Fatalf("expected 400 for %s, got %d: %s", tc.name, rec.Code, rec.Body.String())
			}
		})
	}

	// Admin POST /admin/destinations menolak bila medan_indicator atau city_regency/category kosong
	adminBadPayloads := []string{
		`{"name":"Admin Tanpa Wilayah","category":"Kuliner","medan_indicator":{"vehicle_access":"Motor","cellular_signal":"4G Kuat","guide_need":"Mandiri"}}`,
		`{"name":"Admin Tanpa Kategori","city_regency":"Kota Padang","medan_indicator":{"vehicle_access":"Motor","cellular_signal":"4G Kuat","guide_need":"Mandiri"}}`,
		`{"name":"Admin Tanpa Medan","category":"Kuliner","city_regency":"Kota Padang"}`,
		`{"name":"Admin Tanpa Sinyal","category":"Kuliner","city_regency":"Kota Padang","medan_indicator":{"vehicle_access":"Motor","guide_need":"Mandiri"}}`,
	}
	for i, body := range adminBadPayloads {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/destinations", bytes.NewBufferString(body))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		if rec.Code != http.StatusBadRequest {
			t.Fatalf("admin case %d expected 400, got %d: %s", i, rec.Code, rec.Body.String())
		}
	}

	// PUT parsial tetap 200 OK tanpa memaksa kirim ulang seluruh medan_indicator
	reqPut := httptest.NewRequest(http.MethodPut, "/api/v1/admin/destinations/dest-001", bytes.NewBufferString(`{"taken_by":"Fotografer Parsial"}`))
	reqPut.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqPut.Header.Set("Content-Type", "application/json")
	recPut := httptest.NewRecorder()
	r.ServeHTTP(recPut, reqPut)
	if recPut.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for partial PUT, got %d: %s", recPut.Code, recPut.Body.String())
	}
}
