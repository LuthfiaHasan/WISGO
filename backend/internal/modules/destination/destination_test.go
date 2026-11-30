package destination

import (
	"bytes"
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"sync"
	"testing"
	"time"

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
}

type spyDestinationNotifier struct {
	mu     sync.Mutex
	events []push.NewDestinationEvent
	called chan push.NewDestinationEvent
}

func newSpyDestinationNotifier() *spyDestinationNotifier {
	return &spyDestinationNotifier{
		called: make(chan push.NewDestinationEvent, 10),
	}
}

func (s *spyDestinationNotifier) NotifyNewDestination(_ context.Context, ev push.NewDestinationEvent) push.BroadcastResult {
	s.mu.Lock()
	s.events = append(s.events, ev)
	s.mu.Unlock()
	s.called <- ev
	return push.BroadcastResult{TargetCount: 1, SentCount: 1, RadiusKm: ev.RadiusKm}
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
		"city_regency": "Kab. Lima Puluh Kota",
		"description": "Air terjun baru di kawasan Harau.",
		"latitude": -0.1023,
		"longitude": 100.6728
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
