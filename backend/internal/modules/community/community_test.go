package community

import (
	"bytes"
	"encoding/json"
	"errors"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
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

func TestCreateCommunityPlace_SensitiveWithMasking(t *testing.T) {
	r, _ := setupTestRouter()

	body, _ := json.Marshal(CreateCommunityPlaceRequest{
		UserID:      "usr-001",
		Name:        "Lembah Taruko Hidden Paradise",
		Category:    "Hidden Gem",
		CityRegency: "Kabupaten Agam",
		Description: "Lembah tenang di balik Ngarai Sianok",
		Latitude:    -0.3120,
		Longitude:   100.3550,
		TipsMenjaga: "Wajib membawa kantong sampah sendiri, dilarang menyalakan api unggun sembarangan",
		IsSensitive: true,
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/community/places", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created, got %d. Body: %s", w.Code, w.Body.String())
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(w.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})

	if data["masking_applied"] != true {
		t.Fatalf("Expected masking_applied to be true for sensitive spot")
	}

	place := data["place"].(map[string]interface{})
	if place["status"] != "PENDING_CURATION" {
		t.Fatalf("Expected status PENDING_CURATION, got %v", place["status"])
	}

	// Verify latitude was masked by +0.0075
	expectedLat := -0.3120 + 0.0075
	actualLat := place["latitude"].(float64)
	if actualLat < expectedLat-0.0001 || actualLat > expectedLat+0.0001 {
		t.Fatalf("Expected masked latitude around %f, got %f", expectedLat, actualLat)
	}
}

func TestCreateCommunityPlace_MandatoryTipsMenjaga_Validation(t *testing.T) {
	r, _ := setupTestRouter()

	// Missing tips_menjaga
	body, _ := json.Marshal(map[string]interface{}{
		"name":         "Bukit Paralayang Lintau",
		"category":     "Alam",
		"city_regency": "Tanah Datar",
		"latitude":     -0.45,
		"longitude":    100.55,
		"is_sensitive": false,
		// tips_menjaga is deliberately omitted
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/community/places", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request when tips_menjaga is empty, got %d", w.Code)
	}
}

func TestGetCommunityPlaces_List(t *testing.T) {
	r, _ := setupTestRouter()

	req := httptest.NewRequest(http.MethodGet, "/api/v1/community/places", nil)
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK, got %d", w.Code)
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(w.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})

	places := data["places"].([]interface{})
	if len(places) == 0 {
		t.Fatalf("Expected at least 1 community place from seeder, got 0")
	}
}

func TestCreateAndGetSharedTrips(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Create Shared Trip
	body, _ := json.Marshal(CreateSharedTripRequest{
		UserID:           "usr-003",
		Title:            "Cari Barengan Sewa HiAce: Wisata Mandeh One Day Tour",
		DestinationRoute: "Padang -> Dermaga Tarusan -> Pulau Mandeh PP",
		DepartureDate:    "2026-11-20",
		AvailableSeats:   4,
		CostPerPerson:    60000.0,
		ContactWA:        "6281299887766",
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created on CreateSharedTrip, got %d. Body: %s", w.Code, w.Body.String())
	}

	// 2. Get Shared Trips List — publik anonim hanya melihat trip APPROVED (1 seed),
	// sedangkan Host (usr-003) melihat seed + trip PENDING_ADMIN miliknya sendiri (>= 2).
	pubReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips", nil)
	pubW := httptest.NewRecorder()
	r.ServeHTTP(pubW, pubReq)
	if pubW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on public GetSharedTrips, got %d", pubW.Code)
	}
	var pubResp common.ResponseStandar
	_ = json.Unmarshal(pubW.Body.Bytes(), &pubResp)
	pubTrips := pubResp.Data.(map[string]interface{})["trips"].([]interface{})
	if len(pubTrips) != 1 {
		t.Fatalf("Expected only 1 APPROVED seed trip for anonymous public feed, got %d", len(pubTrips))
	}

	getReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips?user_id=usr-003", nil)
	getW := httptest.NewRecorder()
	r.ServeHTTP(getW, getReq)

	if getW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GetSharedTrips for host, got %d", getW.Code)
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(getW.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})
	trips := data["trips"].([]interface{})

	if len(trips) < 2 {
		t.Fatalf("Expected at least 2 shared trips for host (1 seed + 1 created PENDING_ADMIN), got %d", len(trips))
	}
}

type mockDestinationLookup struct {
	items []models.Destination
}

func (m *mockDestinationLookup) FindByID(idOrSlugOrQR string, hasUserGPS bool, userLat, userLng float64) (*models.Destination, error) {
	q := strings.ToLower(strings.TrimSpace(idOrSlugOrQR))
	for i := range m.items {
		d := m.items[i]
		if strings.ToLower(d.ID) == q || strings.ToLower(d.Slug) == q {
			return &d, nil
		}
	}
	return nil, errors.New("destination not found")
}

func setupTestRouterWithDestinations() *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	destLookup := &mockDestinationLookup{
		items: []models.Destination{
			{
				ID:       "dst-harau",
				Slug:     "lembah-harau",
				Name:     "Lembah Harau",
				Category: "Alam",
			},
			{
				ID:       "dst-pagaruyung",
				Slug:     "istano-basa-pagaruyung",
				Name:     "Istano Basa Pagaruyung",
				Category: "Budaya",
			},
		},
	}
	service := NewServiceWithDestinations(repo, destLookup)
	handler := NewHandler(service)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)
	return r
}

func TestCreateSharedTrip_WithDestinationID_AutoCategoryAndRoute(t *testing.T) {
	r := setupTestRouterWithDestinations()

	// 1. Lookup menggunakan ID destinasi BE-1, tanpa destination_route & tanpa user_id
	body, _ := json.Marshal(CreateSharedTripRequest{
		Title:          "Open Trip Santai Lembah Harau",
		DestinationID:  "dst-harau",
		DepartureDate:  "2026-12-01",
		AvailableSeats: 5,
		CostPerPerson:  85000,
		ContactWA:      "6281234567899",
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created, got %d. Body: %s", w.Code, w.Body.String())
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(w.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})
	trip := data["trip"].(map[string]interface{})

	if trip["destination_id"] != "dst-harau" {
		t.Fatalf("Expected destination_id 'dst-harau', got %v", trip["destination_id"])
	}
	if trip["category"] != "Alam" {
		t.Fatalf("Expected auto category 'Alam', got %v", trip["category"])
	}
	if trip["destination_route"] != "Lembah Harau" {
		t.Fatalf("Expected auto destination_route 'Lembah Harau', got %v", trip["destination_route"])
	}
	if trip["user_id"] != "usr-001" {
		t.Fatalf("Expected fallback user_id 'usr-001', got %v", trip["user_id"])
	}

	// 2. Lookup menggunakan slug destinasi BE-1 dengan custom destination_route
	slugBody, _ := json.Marshal(CreateSharedTripRequest{
		UserID:           "usr-099",
		Title:            "Wisata Sejarah Minangkabau",
		DestinationID:    "istano-basa-pagaruyung",
		DestinationRoute: "Padang -> Batusangkar -> Istano Basa Pagaruyung",
		DepartureDate:    "2026-12-05",
		AvailableSeats:   3,
		CostPerPerson:    70000,
		ContactWA:        "6281200011122",
	})
	slugReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(slugBody))
	slugReq.Header.Set("Content-Type", "application/json")
	slugW := httptest.NewRecorder()
	r.ServeHTTP(slugW, slugReq)

	if slugW.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created on slug lookup, got %d. Body: %s", slugW.Code, slugW.Body.String())
	}

	var slugResp common.ResponseStandar
	_ = json.Unmarshal(slugW.Body.Bytes(), &slugResp)
	slugTrip := slugResp.Data.(map[string]interface{})["trip"].(map[string]interface{})
	if slugTrip["destination_id"] != "dst-pagaruyung" {
		t.Fatalf("Expected canonical destination_id 'dst-pagaruyung', got %v", slugTrip["destination_id"])
	}
	if slugTrip["category"] != "Budaya" {
		t.Fatalf("Expected auto category 'Budaya', got %v", slugTrip["category"])
	}
	if slugTrip["destination_route"] != "Padang -> Batusangkar -> Istano Basa Pagaruyung" {
		t.Fatalf("Expected custom destination_route to be preserved, got %v", slugTrip["destination_route"])
	}
}

func TestCreateSharedTrip_BackwardCompatible_RouteOnly(t *testing.T) {
	r := setupTestRouterWithDestinations()

	body, _ := json.Marshal(CreateSharedTripRequest{
		UserID:           "usr-007",
		Title:            "Barengan Ke Kelok 9",
		DestinationRoute: "Bukittinggi -> Payakumbuh -> Kelok 9",
		DepartureDate:    "2026-12-10",
		AvailableSeats:   2,
		CostPerPerson:    50000,
		ContactWA:        "6281211112222",
	})
	req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	w := httptest.NewRecorder()
	r.ServeHTTP(w, req)

	if w.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created for route-only backward compatibility, got %d. Body: %s", w.Code, w.Body.String())
	}
}

func TestCreateSharedTrip_ValidationErrors(t *testing.T) {
	r := setupTestRouterWithDestinations()

	cases := []struct {
		name    string
		payload map[string]interface{}
	}{
		{
			name: "empty title",
			payload: map[string]interface{}{
				"title":          "",
				"destination_id": "dst-harau",
			},
		},
		{
			name: "both destination_id and destination_route empty",
			payload: map[string]interface{}{
				"title":             "Trip Tanpa Tujuan",
				"destination_id":    "",
				"destination_route": "",
			},
		},
		{
			name: "unknown destination_id",
			payload: map[string]interface{}{
				"title":          "Trip Destinasi Tidak Ada",
				"destination_id": "dst-tidak-ada-999",
			},
		},
	}

	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			body, _ := json.Marshal(tc.payload)
			req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(body))
			req.Header.Set("Content-Type", "application/json")
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)

			if w.Code != http.StatusBadRequest {
				t.Fatalf("[%s] Expected 400 Bad Request, got %d. Body: %s", tc.name, w.Code, w.Body.String())
			}
		})
	}
}

func joinTripViaPayment(t *testing.T, r *gin.Engine, tripID, userID, fullName, phone string) {
	t.Helper()
	seats := 1
	createBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           userID,
		FullName:         fullName,
		PhoneNumber:      phone,
		EmergencyContact: "Keluarga (081299990000)",
		Seats:            &seats,
		PaymentMethod:    PaymentMethodQRIS,
	})
	createReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments", bytes.NewReader(createBody))
	createReq.Header.Set("Content-Type", "application/json")
	createW := httptest.NewRecorder()
	r.ServeHTTP(createW, createReq)
	if createW.Code != http.StatusCreated {
		t.Fatalf("joinTripViaPayment create failed (%d): %s", createW.Code, createW.Body.String())
	}
	var createResp common.ResponseStandar
	_ = json.Unmarshal(createW.Body.Bytes(), &createResp)
	payMap := createResp.Data.(map[string]interface{})["payment"].(map[string]interface{})
	paymentID := payMap["id"].(string)

	confirmBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: userID})
	confirmReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments/"+paymentID+"/confirm", bytes.NewReader(confirmBody))
	confirmReq.Header.Set("Content-Type", "application/json")
	confirmW := httptest.NewRecorder()
	r.ServeHTTP(confirmW, confirmReq)
	if confirmW.Code != http.StatusOK {
		t.Fatalf("joinTripViaPayment confirm failed (%d): %s", confirmW.Code, confirmW.Body.String())
	}
}

func TestUnifiedPaymentJoin_RemovedJoinRouteAndHardening(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Endpoint lama /join sudah dihapus -> 404 Not Found
	t.Run("legacy /join endpoint returns 404", func(t *testing.T) {
		body, _ := json.Marshal(map[string]string{"user_id": "usr-010"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/join", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 for removed /join route, got %d: %s", w.Code, w.Body.String())
		}
	})

	// 2. Trip baru berstatus PENDING_ADMIN tidak muncul di feed publik & ditolak 400 saat dibayar
	t.Run("pending trip hidden from public feed and blocked from payment", func(t *testing.T) {
		createTripBody, _ := json.Marshal(CreateSharedTripRequest{
			UserID:           "usr-host-pending",
			Title:            "Trip Menunggu ACC",
			DestinationRoute: "Lembah Harau",
			AvailableSeats:   5,
			CostPerPerson:    100000,
			ContactWA:        "6281200001111",
		})
		reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(createTripBody))
		reqCreate.Header.Set("Content-Type", "application/json")
		wCreate := httptest.NewRecorder()
		r.ServeHTTP(wCreate, reqCreate)
		if wCreate.Code != http.StatusCreated {
			t.Fatalf("Expected 201 create trip, got %d: %s", wCreate.Code, wCreate.Body.String())
		}
		var createResp struct {
			Data struct {
				Trip models.SharedTrip `json:"trip"`
			} `json:"data"`
		}
		_ = json.Unmarshal(wCreate.Body.Bytes(), &createResp)
		pendingTripID := createResp.Data.Trip.ID

		// Feed publik tanpa user_id -> tidak menampilkan trip PENDING_ADMIN
		wPub := httptest.NewRecorder()
		r.ServeHTTP(wPub, httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips", nil))
		if strings.Contains(wPub.Body.String(), pendingTripID) {
			t.Fatalf("Expected PENDING_ADMIN trip %s to be hidden from public feed", pendingTripID)
		}

		// Feed untuk Host sendiri -> tetap menampilkan trip PENDING_ADMIN miliknya
		wHost := httptest.NewRecorder()
		r.ServeHTTP(wHost, httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips?user_id=usr-host-pending", nil))
		if !strings.Contains(wHost.Body.String(), pendingTripID) {
			t.Fatalf("Expected Host to see own PENDING_ADMIN trip %s", pendingTripID)
		}

		// Peserta mencoba bayar trip PENDING_ADMIN -> 400 ErrTripNotApproved
		payBody, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-peserta-x", PaymentMethod: PaymentMethodQRIS})
		reqPay := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+pendingTripID+"/payments", bytes.NewReader(payBody))
		reqPay.Header.Set("Content-Type", "application/json")
		wPay := httptest.NewRecorder()
		r.ServeHTTP(wPay, reqPay)
		if wPay.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when paying PENDING_ADMIN trip, got %d: %s", wPay.Code, wPay.Body.String())
		}
	})

	// 3. Anti-IDOR Bearer token pada POST /payments -> 403 Forbidden bila user_id body bentrok
	t.Run("payment enforces Bearer user_id Anti-IDOR", func(t *testing.T) {
		tok, err := middleware.SignHMACToken(map[string]interface{}{
			"sub":     "usr-asli",
			"user_id": "usr-asli",
			"role":    "tourist",
			"exp":     time.Now().Add(time.Hour).Unix(),
		}, "")
		if err != nil {
			t.Fatalf("SignHMACToken failed: %v", err)
		}
		spoofBody, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-korban", PaymentMethod: PaymentMethodQRIS})
		reqSpoof := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(spoofBody))
		reqSpoof.Header.Set("Content-Type", "application/json")
		reqSpoof.Header.Set("Authorization", "Bearer "+tok)
		wSpoof := httptest.NewRecorder()
		r.ServeHTTP(wSpoof, reqSpoof)
		if wSpoof.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 Forbidden on spoofed user_id, got %d: %s", wSpoof.Code, wSpoof.Body.String())
		}
	})

	// 4. Reuse transaksi PENDING + akurasi quota_max & quota_filled setelah confirm
	t.Run("reuses PENDING payment and updates quota_max/quota_filled accurately", func(t *testing.T) {
		seats1 := 1
		body1, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-reuse", EmergencyContact: "Ibu (081299990011)", Seats: &seats1, PaymentMethod: PaymentMethodQRIS})
		req1 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body1))
		req1.Header.Set("Content-Type", "application/json")
		w1 := httptest.NewRecorder()
		r.ServeHTTP(w1, req1)
		if w1.Code != http.StatusCreated {
			t.Fatalf("Expected 201 on first PENDING payment, got %d: %s", w1.Code, w1.Body.String())
		}
		var r1 common.ResponseStandar
		_ = json.Unmarshal(w1.Body.Bytes(), &r1)
		payID1 := r1.Data.(map[string]interface{})["payment"].(map[string]interface{})["id"].(string)

		// Buat lagi dengan 2 kursi -> harus me-reuse payID1 yang sama
		seats2 := 2
		body2, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-reuse", EmergencyContact: "Ibu (081299990011)", Seats: &seats2, PaymentMethod: PaymentMethodWisgoPay})
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body2))
		req2.Header.Set("Content-Type", "application/json")
		w2 := httptest.NewRecorder()
		r.ServeHTTP(w2, req2)
		if w2.Code != http.StatusCreated {
			t.Fatalf("Expected 201 on reused PENDING payment, got %d: %s", w2.Code, w2.Body.String())
		}
		var r2 common.ResponseStandar
		_ = json.Unmarshal(w2.Body.Bytes(), &r2)
		pay2 := r2.Data.(map[string]interface{})["payment"].(map[string]interface{})
		if pay2["id"].(string) != payID1 {
			t.Fatalf("Expected reused payment ID %s, got %s", payID1, pay2["id"].(string))
		}
		if int(pay2["seats"].(float64)) != 2 {
			t.Fatalf("Expected updated seats=2, got %v", pay2["seats"])
		}

		// Confirm -> quota_max=3, available_seats=1, quota_filled=2
		cBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-reuse"})
		cReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+payID1+"/confirm", bytes.NewReader(cBody))
		cReq.Header.Set("Content-Type", "application/json")
		cW := httptest.NewRecorder()
		r.ServeHTTP(cW, cReq)
		if cW.Code != http.StatusOK {
			t.Fatalf("Expected 200 on confirm, got %d: %s", cW.Code, cW.Body.String())
		}
		var cResp common.ResponseStandar
		_ = json.Unmarshal(cW.Body.Bytes(), &cResp)
		trip := cResp.Data.(map[string]interface{})["trip"].(map[string]interface{})
		if int(trip["quota_max"].(float64)) != 3 || int(trip["quota_filled"].(float64)) != 2 || int(trip["available_seats"].(float64)) != 1 {
			t.Fatalf("Unexpected quota fields: max=%v filled=%v avail=%v", trip["quota_max"], trip["quota_filled"], trip["available_seats"])
		}
	})
}

func TestDeleteSharedTrip_AuthorizationAndRemoval(t *testing.T) {
	r, _ := setupTestRouter()

	// Seed trip st-001 dimiliki oleh host "usr-002"

	// 1. Gagal jika user_id kosong -> 400
	t.Run("empty user_id returns 400", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodDelete, "/api/v1/community/shared-trips/st-001", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 Bad Request, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "user_id wajib diisi untuk menghapus Open Trip" {
			t.Fatalf("Unexpected message: %s", resp.Message)
		}
	})

	// 2. Gagal jika trip tidak ada -> 404
	t.Run("trip not found returns 404", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodDelete, "/api/v1/community/shared-trips/st-tidak-ada?user_id=usr-002", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 Not Found, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "Open Trip tidak ditemukan" {
			t.Fatalf("Unexpected message: %s", resp.Message)
		}
	})

	// 3. Gagal jika bukan host -> 403 Forbidden
	t.Run("non-host delete returns 403", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodDelete, "/api/v1/community/shared-trips/st-001?user_id=usr-bukan-host", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 Forbidden, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "Hanya pembuat (host) yang dapat menghapus Open Trip ini" {
			t.Fatalf("Unexpected message: %s", resp.Message)
		}
	})

	// 4. Berhasil jika host menghapus -> 200 OK & trip hilang dari GetSharedTrips (uji JSON body)
	t.Run("host delete succeeds and removes trip from list", func(t *testing.T) {
		body, _ := json.Marshal(map[string]string{"user_id": "usr-002"})
		req := httptest.NewRequest(http.MethodDelete, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "Open Trip berhasil dihapus" {
			t.Fatalf("Unexpected message: %s", resp.Message)
		}
		data := resp.Data.(map[string]interface{})
		if data["deleted_id"] != "st-001" {
			t.Fatalf("Expected deleted_id 'st-001', got %v", data["deleted_id"])
		}

		// Verifikasi trip hilang dari GetSharedTrips
		getReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips", nil)
		getW := httptest.NewRecorder()
		r.ServeHTTP(getW, getReq)
		if getW.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on GetSharedTrips, got %d", getW.Code)
		}
		var listResp common.ResponseStandar
		_ = json.Unmarshal(getW.Body.Bytes(), &listResp)
		trips := listResp.Data.(map[string]interface{})["trips"].([]interface{})
		for _, item := range trips {
			tripMap := item.(map[string]interface{})
			if tripMap["id"] == "st-001" {
				t.Fatalf("Expected trip st-001 to be removed from GetSharedTrips")
			}
		}
	})
}

func TestJoinSharedTrip_DuplicateAndParticipantRecorded(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. User bergabung pertama kali lewat jalur tunggal /payments + /confirm
	joinTripViaPayment(t, r, "st-001", "usr-peserta-1", "Siti Rahma", "6281233344455")

	// 2. User yang sama mencoba checkout kedua kali -> 400 ErrAlreadyJoined
	dupBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:        "usr-peserta-1",
		FullName:      "Siti Rahma",
		PhoneNumber:   "6281233344455",
		PaymentMethod: PaymentMethodQRIS,
	})
	req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(dupBody))
	req2.Header.Set("Content-Type", "application/json")
	w2 := httptest.NewRecorder()
	r.ServeHTTP(w2, req2)

	if w2.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 Bad Request on duplicate join, got %d. Body: %s", w2.Code, w2.Body.String())
	}
	var dupResp common.ResponseStandar
	_ = json.Unmarshal(w2.Body.Bytes(), &dupResp)
	if dupResp.Message != "Anda sudah terdaftar pada Open Trip ini" {
		t.Fatalf("Unexpected duplicate join message: %s", dupResp.Message)
	}

	// 3. Verifikasi peserta tercatat di GET /rundown
	getReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/rundown", nil)
	getW := httptest.NewRecorder()
	r.ServeHTTP(getW, getReq)
	if getW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on GET rundown, got %d. Body: %s", getW.Code, getW.Body.String())
	}

	var rdResp common.ResponseStandar
	_ = json.Unmarshal(getW.Body.Bytes(), &rdResp)
	data := rdResp.Data.(map[string]interface{})
	participants := data["participants"].([]interface{})
	if len(participants) != 1 {
		t.Fatalf("Expected 1 participant recorded, got %d", len(participants))
	}
	p := participants[0].(map[string]interface{})
	if p["user_id"] != "usr-peserta-1" || p["full_name"] != "Siti Rahma" || p["phone_number"] != "6281233344455" {
		t.Fatalf("Unexpected participant payload: %+v", p)
	}
	if _, ok := p["joined_at"]; !ok {
		t.Fatalf("Expected joined_at field in participant payload")
	}
}

func TestGetSharedTripRundown_SuccessAndNotFound(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Trip tidak ditemukan -> 404
	req404 := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-tidak-ada/rundown", nil)
	w404 := httptest.NewRecorder()
	r.ServeHTTP(w404, req404)
	if w404.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 Not Found, got %d. Body: %s", w404.Code, w404.Body.String())
	}

	// 2. Trip ditemukan -> 200 dengan array kosong [] bukan null
	req200 := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/rundown", nil)
	w200 := httptest.NewRecorder()
	r.ServeHTTP(w200, req200)
	if w200.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK, got %d. Body: %s", w200.Code, w200.Body.String())
	}

	// Pastikan tidak ada "null" pada array rundown/proposals/participants
	raw := w200.Body.String()
	if strings.Contains(raw, `"rundown":null`) || strings.Contains(raw, `"proposals":null`) || strings.Contains(raw, `"participants":null`) {
		t.Fatalf("Expected empty JSON arrays [] instead of null, got: %s", raw)
	}

	var resp common.ResponseStandar
	_ = json.Unmarshal(w200.Body.Bytes(), &resp)
	data := resp.Data.(map[string]interface{})
	if data["trip_id"] != "st-001" {
		t.Fatalf("Expected trip_id st-001, got %v", data["trip_id"])
	}
	if data["host_user_id"] != "usr-002" {
		t.Fatalf("Expected host_user_id usr-002, got %v", data["host_user_id"])
	}
	if len(data["rundown"].([]interface{})) != 0 || len(data["proposals"].([]interface{})) != 0 || len(data["participants"].([]interface{})) != 0 {
		t.Fatalf("Expected empty slices initially")
	}
}

func TestUpdateSharedTripRundown_HostOnlyAndValidations(t *testing.T) {
	r, _ := setupTestRouter()

	// Daftarkan 1 peserta agar dapat menguji peserta tidak bisa PUT rundown
	joinTripViaPayment(t, r, "st-001", "usr-peserta", "Budi", "")

	// 1. user_id kosong -> 400
	t.Run("empty user_id returns 400", func(t *testing.T) {
		body, _ := json.Marshal(UpdateRundownRequest{
			UserID:  " ",
			Rundown: []RundownItemInput{{Time: "08:00", Activity: "Kumpul"}},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 2. Trip tidak ada -> 404
	t.Run("trip not found returns 404", func(t *testing.T) {
		body, _ := json.Marshal(UpdateRundownRequest{
			UserID:  "usr-002",
			Rundown: []RundownItemInput{{Time: "08:00", Activity: "Kumpul"}},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-404/rundown", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusNotFound {
			t.Fatalf("Expected 404, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 3. Peserta terdaftar mencoba ubah rundown -> 403 Forbidden
	t.Run("participant cannot update rundown returns 403", func(t *testing.T) {
		body, _ := json.Marshal(UpdateRundownRequest{
			UserID:  "usr-peserta",
			Rundown: []RundownItemInput{{Time: "08:00", Activity: "Kumpul"}},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Fatalf("Expected 403, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "Hanya Host yang dapat mengubah rundown Open Trip ini" {
			t.Fatalf("Unexpected 403 message: %s", resp.Message)
		}
	})

	// 4. Tamu / Non-peserta mencoba ubah rundown -> 403 Forbidden
	t.Run("guest cannot update rundown returns 403", func(t *testing.T) {
		body, _ := json.Marshal(UpdateRundownRequest{
			UserID:  "usr-tamu",
			Rundown: []RundownItemInput{{Time: "08:00", Activity: "Kumpul"}},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Fatalf("Expected 403, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 5. Activity kosong pada item -> 400
	t.Run("empty activity in rundown item returns 400", func(t *testing.T) {
		body, _ := json.Marshal(UpdateRundownRequest{
			UserID:  "usr-002",
			Rundown: []RundownItemInput{{Time: "08:00", Activity: "   "}},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 6. Host berhasil memperbarui rundown -> 200 OK & sort_order terjaga
	t.Run("host updates rundown succeeds and preserves sort_order", func(t *testing.T) {
		body, _ := json.Marshal(UpdateRundownRequest{
			UserID: "usr-002",
			Rundown: []RundownItemInput{
				{
					ID:       "rd-custom-1",
					Time:     "07:00",
					Activity: "Titik Kumpul Bandara BIM",
					Location: "Bandara Internasional Minangkabau",
					Notes:    "Sarapan lontong sayur bersama",
					Status:   "Selesai",
				},
				{
					Time:     "10:30",
					Activity: "Foto di Lembah Harau",
					Location: "Lembah Harau, Lima Puluh Kota",
					Notes:    "Bawa topi dan air minum",
				},
			},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		rundown := resp.Data.(map[string]interface{})["rundown"].([]interface{})
		if len(rundown) != 2 {
			t.Fatalf("Expected 2 rundown items, got %d", len(rundown))
		}
		item1 := rundown[0].(map[string]interface{})
		item2 := rundown[1].(map[string]interface{})
		if item1["id"] != "rd-custom-1" || item1["time"] != "07:00" || int(item1["sort_order"].(float64)) != 1 || item1["status"] != "Selesai" {
			t.Fatalf("Unexpected item1: %+v", item1)
		}
		if item2["id"] == "" || item2["time"] != "10:30" || int(item2["sort_order"].(float64)) != 2 || item2["status"] != "Akan Datang" {
			t.Fatalf("Unexpected item2: %+v", item2)
		}
	})
}

func TestRundownProposals_SubmitAndHostReviewWorkflow(t *testing.T) {
	r, _ := setupTestRouter()

	// Setup: Host (usr-002) isi 1 rundown awal, lalu usr-peserta bergabung ke st-001
	initRundown, _ := json.Marshal(UpdateRundownRequest{
		UserID: "usr-002",
		Rundown: []RundownItemInput{
			{Time: "07:30", Activity: "Berangkat dari Padang", Location: "Masjid Raya Sumbar"},
		},
	})
	initReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", bytes.NewReader(initRundown))
	initReq.Header.Set("Content-Type", "application/json")
	initW := httptest.NewRecorder()
	r.ServeHTTP(initW, initReq)
	if initW.Code != http.StatusOK {
		t.Fatalf("Setup rundown failed: %d", initW.Code)
	}

	joinTripViaPayment(t, r, "st-001", "usr-peserta", "Randi Pratama", "6281377778888")

	// 1. Validasi 400 jika user_id atau activity kosong
	t.Run("propose with missing user_id or activity returns 400", func(t *testing.T) {
		body, _ := json.Marshal(CreateRundownProposalRequest{UserID: "usr-peserta", Time: "12:00", Activity: ""})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 2. Validasi 404 jika trip tidak ada
	t.Run("propose on nonexistent trip returns 404", func(t *testing.T) {
		body, _ := json.Marshal(CreateRundownProposalRequest{UserID: "usr-peserta", Time: "12:00", Activity: "Makan Siang"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-404/rundown/proposals", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusNotFound {
			t.Fatalf("Expected 404, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 3. Validasi 400 jika Host mencoba mengajukan proposal
	t.Run("host proposing rundown returns 400", func(t *testing.T) {
		body, _ := json.Marshal(CreateRundownProposalRequest{UserID: "usr-002", Time: "12:00", Activity: "Singgah Sate Mak Syukur"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "Host dapat langsung menambahkan rundown tanpa perlu mengajukan usulan" {
			t.Fatalf("Unexpected message: %s", resp.Message)
		}
	})

	// 4. Validasi 403 jika Non-Peserta / Tamu mengajukan proposal
	t.Run("non-participant proposing rundown returns 403", func(t *testing.T) {
		body, _ := json.Marshal(CreateRundownProposalRequest{UserID: "usr-tamu", Time: "12:00", Activity: "Singgah Kelok 9"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Fatalf("Expected 403, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		if resp.Message != "Hanya peserta yang sudah bergabung ke Open Trip ini yang dapat mengajukan usulan rundown" {
			t.Fatalf("Unexpected message: %s", resp.Message)
		}
	})

	// 5. Peserta terdaftar mengajukan 2 proposal -> 201 Created
	var proposalApproveID, proposalRejectID string
	t.Run("registered participant creates 2 proposals returns 201", func(t *testing.T) {
		body1, _ := json.Marshal(CreateRundownProposalRequest{
			UserID:   "usr-peserta",
			Time:     "12:30",
			Activity: "Makan Siang Sate Mak Syukur",
			Location: "Padang Panjang",
			Notes:    "Rekomendasi kuliner legendaris searah rute",
		})
		req1 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals", bytes.NewReader(body1))
		req1.Header.Set("Content-Type", "application/json")
		w1 := httptest.NewRecorder()
		r.ServeHTTP(w1, req1)
		if w1.Code != http.StatusCreated {
			t.Fatalf("Expected 201 Created, got %d. Body: %s", w1.Code, w1.Body.String())
		}
		var resp1 common.ResponseStandar
		_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
		p1 := resp1.Data.(map[string]interface{})["proposal"].(map[string]interface{})
		proposalApproveID = p1["id"].(string)
		if p1["status"] != "PENDING" || p1["proposer_name"] != "Randi Pratama" || p1["time"] != "12:30" {
			t.Fatalf("Unexpected proposal 1: %+v", p1)
		}

		body2, _ := json.Marshal(CreateRundownProposalRequest{
			UserID:       "usr-peserta",
			ProposerName: "Randi P.",
			Time:         "17:00",
			Activity:     "Singgah Beli Oleh-oleh Keripik Balado",
			Location:     "Bukittinggi",
			Notes:        "Opsional bila waktu cukup",
		})
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals", bytes.NewReader(body2))
		req2.Header.Set("Content-Type", "application/json")
		w2 := httptest.NewRecorder()
		r.ServeHTTP(w2, req2)
		if w2.Code != http.StatusCreated {
			t.Fatalf("Expected 201 Created, got %d. Body: %s", w2.Code, w2.Body.String())
		}
		var resp2 common.ResponseStandar
		_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
		p2 := resp2.Data.(map[string]interface{})["proposal"].(map[string]interface{})
		proposalRejectID = p2["id"].(string)
		if p2["proposer_name"] != "Randi P." {
			t.Fatalf("Expected explicit proposer_name 'Randi P.', got %v", p2["proposer_name"])
		}
	})

	// 6. Validasi Review: 400 (action invalid / user_id kosong), 403 (bukan host), 404 (trip/proposal tidak ada)
	t.Run("review validation errors 400, 403, 404", func(t *testing.T) {
		// Invalid action -> 400
		badAct, _ := json.Marshal(ReviewRundownProposalRequest{UserID: "usr-002", Action: "pending"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/"+proposalApproveID+"/review", bytes.NewReader(badAct))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 on invalid action, got %d", w.Code)
		}

		// Empty user_id -> 400
		noUser, _ := json.Marshal(ReviewRundownProposalRequest{UserID: "", Action: "approve"})
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/"+proposalApproveID+"/review", bytes.NewReader(noUser))
		req2.Header.Set("Content-Type", "application/json")
		w2 := httptest.NewRecorder()
		r.ServeHTTP(w2, req2)
		if w2.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 on empty user_id, got %d", w2.Code)
		}

		// Non-host review -> 403
		nonHost, _ := json.Marshal(ReviewRundownProposalRequest{UserID: "usr-peserta", Action: "approve"})
		req3 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/"+proposalApproveID+"/review", bytes.NewReader(nonHost))
		req3.Header.Set("Content-Type", "application/json")
		w3 := httptest.NewRecorder()
		r.ServeHTTP(w3, req3)
		if w3.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 on non-host review, got %d", w3.Code)
		}

		// Trip not found -> 404
		hostAct, _ := json.Marshal(ReviewRundownProposalRequest{UserID: "usr-002", Action: "approve"})
		req4 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-404/rundown/proposals/"+proposalApproveID+"/review", bytes.NewReader(hostAct))
		req4.Header.Set("Content-Type", "application/json")
		w4 := httptest.NewRecorder()
		r.ServeHTTP(w4, req4)
		if w4.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 on missing trip, got %d", w4.Code)
		}

		// Proposal not found -> 404
		req5 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/prp-404/review", bytes.NewReader(hostAct))
		req5.Header.Set("Content-Type", "application/json")
		w5 := httptest.NewRecorder()
		r.ServeHTTP(w5, req5)
		if w5.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 on missing proposal, got %d", w5.Code)
		}
	})

	// 7. Host APPROVE proposal #1 -> status APPROVED & otomatis masuk ke rundown terakhir (sort_order=2)
	t.Run("host approves proposal and appends it to official rundown", func(t *testing.T) {
		body, _ := json.Marshal(ReviewRundownProposalRequest{UserID: "usr-002", Action: "approve"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/"+proposalApproveID+"/review", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on approve, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		prop := data["proposal"].(map[string]interface{})
		rundown := data["rundown"].([]interface{})

		if prop["status"] != "APPROVED" {
			t.Fatalf("Expected proposal status APPROVED, got %v", prop["status"])
		}
		if len(rundown) != 2 {
			t.Fatalf("Expected rundown length 2 after approval, got %d", len(rundown))
		}
		added := rundown[1].(map[string]interface{})
		if added["activity"] != "Makan Siang Sate Mak Syukur" || added["time"] != "12:30" || added["status"] != "Akan Datang" || int(added["sort_order"].(float64)) != 2 {
			t.Fatalf("Unexpected appended rundown item: %+v", added)
		}

		// Coba review ulang proposal yang sudah APPROVED -> 400
		reqAgain := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/"+proposalApproveID+"/review", bytes.NewReader(body))
		reqAgain.Header.Set("Content-Type", "application/json")
		wAgain := httptest.NewRecorder()
		r.ServeHTTP(wAgain, reqAgain)
		if wAgain.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 on re-reviewing proposal, got %d", wAgain.Code)
		}
	})

	// 8. Host REJECT proposal #2 -> status REJECTED & TIDAK ditambahkan ke rundown
	t.Run("host rejects proposal without adding to rundown", func(t *testing.T) {
		body, _ := json.Marshal(ReviewRundownProposalRequest{UserID: "usr-002", Action: "reject"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/"+proposalRejectID+"/review", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on reject, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		prop := data["proposal"].(map[string]interface{})
		rundown := data["rundown"].([]interface{})

		if prop["status"] != "REJECTED" {
			t.Fatalf("Expected proposal status REJECTED, got %v", prop["status"])
		}
		if len(rundown) != 2 {
			t.Fatalf("Expected rundown length to stay 2 after rejection, got %d", len(rundown))
		}
	})
}

func TestGetSharedTripDetail_WithParticipants(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. 404 untuk ID tidak ditemukan
	t.Run("nonexistent trip returns 404", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-404", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusNotFound {
			t.Fatalf("Expected 404, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 2. 200 OK sebelum ada peserta -> participants berupa [] dan total_participants == 0
	t.Run("existing trip without participants returns empty slice", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
		}

		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		trip := data["trip"].(map[string]interface{})
		parts := data["participants"].([]interface{})
		total := int(data["total_participants"].(float64))

		if trip["id"] != "st-001" {
			t.Fatalf("Expected trip id st-001, got %v", trip["id"])
		}
		if len(parts) != 0 || total != 0 {
			t.Fatalf("Expected 0 participants, got len=%d total=%d", len(parts), total)
		}
	})

	// 3. Setelah 1 peserta bergabung -> participants berisi data peserta & total_participants == 1
	joinTripViaPayment(t, r, "st-001", "usr-peserta-detail", "Budi Santoso", "628122222222")

	t.Run("existing trip after join returns participant list", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
		}

		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		parts := data["participants"].([]interface{})
		total := int(data["total_participants"].(float64))

		if len(parts) != 1 || total != 1 {
			t.Fatalf("Expected 1 participant, got len=%d total=%d", len(parts), total)
		}
		first := parts[0].(map[string]interface{})
		if first["user_id"] != "usr-peserta-detail" || first["full_name"] != "Budi Santoso" {
			t.Fatalf("Unexpected participant payload: %v", first)
		}
		// Non-host / anonim tidak boleh melihat PII maupun status/ID pembayaran peserta lain
		for _, hiddenKey := range []string{"phone_number", "emergency_contact", "special_notes", "payment_id", "payment_status", "booking_code", "qr_ticket_code", "payment_method"} {
			if val, exists := first[hiddenKey]; exists && val != "" {
				t.Fatalf("Expected %s to be stripped for non-host viewer, got %v", hiddenKey, val)
			}
		}
		if paid, exists := first["total_paid"]; exists && paid.(float64) != 0 {
			t.Fatalf("Expected total_paid to be 0 for non-host viewer, got %v", paid)
		}
	})

	t.Run("host viewer receives participant payment status and contact info", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001?user_id=usr-002", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK for host viewer, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		parts := data["participants"].([]interface{})
		first := parts[0].(map[string]interface{})
		if first["payment_status"] != PaymentStatusEscrowLocked {
			t.Fatalf("Expected host to see payment_status ESCROW_LOCKED, got %v", first["payment_status"])
		}
		if first["phone_number"] != "628122222222" {
			t.Fatalf("Expected host to see participant phone_number, got %v", first["phone_number"])
		}
	})
}

func TestUpdateSharedTrip_HostOnlyAndAutoCategory(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	lookup := &mockDestinationLookup{
		items: []models.Destination{
			{
				ID:       "dest-005",
				Slug:     "kawasan-mandeh",
				Name:     "Kawasan Wisata Bahari Terpadu Mandeh",
				Category: "Pantai & Bahari",
			},
		},
	}
	svc := NewServiceWithDestinations(repo, lookup)
	handler := NewHandler(svc)
	handler.RegisterRoutes(r.Group("/api/v1"))

	negSeats := -1
	validSeats := 5
	validCost := 225000.0

	// 1. 400 jika user_id kosong
	t.Run("missing user_id returns 400", func(t *testing.T) {
		body, _ := json.Marshal(UpdateSharedTripRequest{Title: "Judul Baru"})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 2. 400 jika title kosong atau available_seats negatif
	t.Run("invalid title or negative seats returns 400", func(t *testing.T) {
		body, _ := json.Marshal(UpdateSharedTripRequest{UserID: "usr-002", Title: "Valid", AvailableSeats: &negSeats})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for negative seats, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 3. 404 jika trip tidak ditemukan
	t.Run("nonexistent trip returns 404", func(t *testing.T) {
		body, _ := json.Marshal(UpdateSharedTripRequest{UserID: "usr-002", Title: "Judul Baru"})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-404", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusNotFound {
			t.Fatalf("Expected 404, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 4. 403 jika bukan Host
	t.Run("non-host update returns 403", func(t *testing.T) {
		body, _ := json.Marshal(UpdateSharedTripRequest{UserID: "usr-bukan-host", Title: "Judul Bajakan"})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Fatalf("Expected 403, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 5. 200 OK oleh Host + ganti destination_id otomatis memperbarui category & destination_route dari BE-1
	t.Run("host updates all fields with auto-category from BE-1", func(t *testing.T) {
		body, _ := json.Marshal(UpdateSharedTripRequest{
			UserID:         "usr-002",
			Title:          "Eksplor Mandeh Island Hopping",
			DestinationID:  "dest-005",
			DepartureDate:  "2026-12-22T07:00:00Z",
			AvailableSeats: &validSeats,
			CostPerPerson:  &validCost,
			ContactWA:      "081299998888",
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
		}

		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		trip := data["trip"].(map[string]interface{})

		if trip["title"] != "Eksplor Mandeh Island Hopping" {
			t.Fatalf("Expected updated title, got %v", trip["title"])
		}
		if trip["destination_id"] != "dest-005" {
			t.Fatalf("Expected destination_id dest-005, got %v", trip["destination_id"])
		}
		if trip["category"] != "Pantai & Bahari" {
			t.Fatalf("Expected auto-category 'Pantai & Bahari', got %v", trip["category"])
		}
		if trip["destination_route"] != "Kawasan Wisata Bahari Terpadu Mandeh" {
			t.Fatalf("Expected auto destination_route from BE-1, got %v", trip["destination_route"])
		}
		if int(trip["available_seats"].(float64)) != 5 {
			t.Fatalf("Expected available_seats 5, got %v", trip["available_seats"])
		}
		if trip["contact_wa"] != "081299998888" {
			t.Fatalf("Expected contact_wa 081299998888, got %v", trip["contact_wa"])
		}
	})

	// 6. Anti-IDOR Bearer token mismatch -> 403 Forbidden & invalid token -> 401 Unauthorized
	t.Run("bearer token anti-IDOR enforced on update", func(t *testing.T) {
		body, _ := json.Marshal(UpdateSharedTripRequest{UserID: "usr-002", Title: "Hijack Attempt"})
		reqBadTok := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		reqBadTok.Header.Set("Content-Type", "application/json")
		reqBadTok.Header.Set("Authorization", "Bearer invalid.jwt.token")
		wBadTok := httptest.NewRecorder()
		r.ServeHTTP(wBadTok, reqBadTok)
		if wBadTok.Code != http.StatusUnauthorized {
			t.Fatalf("Expected 401 for invalid Bearer token, got %d: %s", wBadTok.Code, wBadTok.Body.String())
		}

		otherTok, _ := middleware.SignHMACToken(map[string]interface{}{
			"sub":  "usr-penyerang-99",
			"role": "tourist",
			"iat":  time.Now().Unix(),
			"exp":  time.Now().Add(1 * time.Hour).Unix(),
		}, "")
		reqMismatch := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(body))
		reqMismatch.Header.Set("Content-Type", "application/json")
		reqMismatch.Header.Set("Authorization", "Bearer "+otherTok) // sub = usr-penyerang-99 != usr-002
		wMismatch := httptest.NewRecorder()
		r.ServeHTTP(wMismatch, reqMismatch)
		if wMismatch.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 for Bearer user_id mismatch, got %d: %s", wMismatch.Code, wMismatch.Body.String())
		}
	})

	// 7. Escrow guard + Quota preservation: setelah ada peserta bayar, biaya & destinasi terkunci, dan edit judul/sisa kuota tidak me-reset quota_filled
	t.Run("escrow guard locks cost and destination and preserves quota_filled", func(t *testing.T) {
		joinTripViaPayment(t, r, "st-001", "usr-peserta-edit-1", "Peserta Satu", "6281200001111")

		// Ubah harga setelah ada peserta -> 400 Bad Request
		newCost := 999000.0
		bodyCost, _ := json.Marshal(UpdateSharedTripRequest{
			UserID:        "usr-002",
			Title:         "Ubah Harga Ilegal",
			CostPerPerson: &newCost,
		})
		reqCost := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(bodyCost))
		reqCost.Header.Set("Content-Type", "application/json")
		wCost := httptest.NewRecorder()
		r.ServeHTTP(wCost, reqCost)
		if wCost.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when changing cost with paid participants, got %d: %s", wCost.Code, wCost.Body.String())
		}

		// Ubah destinasi setelah ada peserta -> 400 Bad Request
		bodyDest, _ := json.Marshal(UpdateSharedTripRequest{
			UserID:        "usr-002",
			Title:         "Ubah Destinasi Ilegal",
			DestinationID: "dest-999",
		})
		reqDest := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(bodyDest))
		reqDest.Header.Set("Content-Type", "application/json")
		wDest := httptest.NewRecorder()
		r.ServeHTTP(wDest, reqDest)
		if wDest.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when changing destination with paid participants, got %d: %s", wDest.Code, wDest.Body.String())
		}

		// Edit judul, durasi, difficulty, includes, excludes, dan sisa kuota tetap -> 200 OK & quota_filled terjaga >= 1
		keepSeats := 4
		dur := "2 Hari 1 Malam"
		diff := "Hard"
		incs := []string{"Transport PP", "Makan Siang"}
		excs := []string{"Pengeluaran Pribadi"}
		bodyOk, _ := json.Marshal(UpdateSharedTripRequest{
			UserID:          "usr-002",
			Title:           "Eksplor Mandeh Revisi Resmi",
			AvailableSeats:  &keepSeats,
			Duration:        &dur,
			DifficultyLevel: &diff,
			Includes:        &incs,
			Excludes:        &excs,
		})
		reqOk := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001", bytes.NewReader(bodyOk))
		reqOk.Header.Set("Content-Type", "application/json")
		wOk := httptest.NewRecorder()
		r.ServeHTTP(wOk, reqOk)
		if wOk.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on valid edit with participants, got %d: %s", wOk.Code, wOk.Body.String())
		}
		var okResp common.ResponseStandar
		_ = json.Unmarshal(wOk.Body.Bytes(), &okResp)
		trip := okResp.Data.(map[string]interface{})["trip"].(map[string]interface{})
		if int(trip["quota_filled"].(float64)) < 1 {
			t.Fatalf("Expected quota_filled >= 1 preserved, got %v (quota_max=%v available=%v)", trip["quota_filled"], trip["quota_max"], trip["available_seats"])
		}
		if trip["duration"] != "2 Hari 1 Malam" || trip["difficulty_level"] != "Hard" {
			t.Fatalf("Expected duration & difficulty updated, got duration=%v diff=%v", trip["duration"], trip["difficulty_level"])
		}
	})

	// 8. Revisi trip berstatus REJECTED otomatis mengembalikan status ke PENDING_ADMIN & menghapus alasan penolakan
	t.Run("editing rejected trip resets verification_status to PENDING_ADMIN", func(t *testing.T) {
		created, err := svc.CreateSharedTrip(CreateSharedTripRequest{
			UserID:           "usr-host-rej",
			Title:            "Trip Awal Ditolak",
			DestinationRoute: "Lembah Harau",
			AvailableSeats:   6,
			CostPerPerson:    150000,
			ContactWA:        "081233334444",
		})
		if err != nil {
			t.Fatalf("CreateSharedTrip failed: %v", err)
		}
		if _, _, err := svc.VerifyOpenTrip(created.ID, VerifyOpenTripRequest{
			Action:          "reject",
			RejectionReason: "Titik kumpul belum jelas",
			AdminID:         "admin-1",
		}); err != nil {
			t.Fatalf("VerifyOpenTrip reject failed: %v", err)
		}

		mp := "Masjid Raya Sumbar"
		bodyFix, _ := json.Marshal(UpdateSharedTripRequest{
			UserID:           "usr-host-rej",
			Title:            "Trip Revisi Lengkap",
			MeetingPointName: &mp,
		})
		reqFix := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+created.ID, bytes.NewReader(bodyFix))
		reqFix.Header.Set("Content-Type", "application/json")
		wFix := httptest.NewRecorder()
		r.ServeHTTP(wFix, reqFix)
		if wFix.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on rejected trip revision, got %d: %s", wFix.Code, wFix.Body.String())
		}
		var fixResp common.ResponseStandar
		_ = json.Unmarshal(wFix.Body.Bytes(), &fixResp)
		trip := fixResp.Data.(map[string]interface{})["trip"].(map[string]interface{})
		if trip["verification_status"] != VerificationStatusPendingAdmin {
			t.Fatalf("Expected verification_status reset to PENDING_ADMIN, got %v", trip["verification_status"])
		}
		if reason, _ := trip["admin_rejection_reason"].(string); reason != "" {
			t.Fatalf("Expected admin_rejection_reason cleared, got %q", reason)
		}
	})
}

func intPtr(v int) *int {
	return &v
}

func TestOpenTripPayments_FullEscrowLifecycleAndRedeem(t *testing.T) {
	r, _ := setupTestRouter()
	// Seed trip st-001: Host = "usr-002", AvailableSeats = 3, CostPerPerson = 75000.0

	// 1. Validasi Checkout (400 & 404)
	t.Run("checkout validation errors", func(t *testing.T) {
		// user_id kosong -> 400
		body1, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: " ", Seats: intPtr(1)})
		req1 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body1))
		req1.Header.Set("Content-Type", "application/json")
		w1 := httptest.NewRecorder()
		r.ServeHTTP(w1, req1)
		if w1.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for empty user_id, got %d. Body: %s", w1.Code, w1.Body.String())
		}

		// seats < 1 -> 400
		body2, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-p1", Seats: intPtr(0)})
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body2))
		req2.Header.Set("Content-Type", "application/json")
		w2 := httptest.NewRecorder()
		r.ServeHTTP(w2, req2)
		if w2.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for seats < 1, got %d. Body: %s", w2.Code, w2.Body.String())
		}

		// payment_method invalid -> 400
		body3, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-p1", Seats: intPtr(1), PaymentMethod: "CRYPTO"})
		req3 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body3))
		req3.Header.Set("Content-Type", "application/json")
		w3 := httptest.NewRecorder()
		r.ServeHTTP(w3, req3)
		if w3.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for invalid payment_method, got %d. Body: %s", w3.Code, w3.Body.String())
		}

		// trip tidak ada -> 404
		body4, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-p1", Seats: intPtr(1)})
		req4 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-404/payments", bytes.NewReader(body4))
		req4.Header.Set("Content-Type", "application/json")
		w4 := httptest.NewRecorder()
		r.ServeHTTP(w4, req4)
		if w4.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 for nonexistent trip, got %d. Body: %s", w4.Code, w4.Body.String())
		}

		// Host bayar sendiri -> 400
		body5, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-002", Seats: intPtr(1)})
		req5 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body5))
		req5.Header.Set("Content-Type", "application/json")
		w5 := httptest.NewRecorder()
		r.ServeHTTP(w5, req5)
		if w5.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when host pays own trip, got %d. Body: %s", w5.Code, w5.Body.String())
		}

		// seats > available_seats -> 400 ErrSharedTripFull
		body6, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-p1", Seats: intPtr(4)})
		req6 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body6))
		req6.Header.Set("Content-Type", "application/json")
		w6 := httptest.NewRecorder()
		r.ServeHTTP(w6, req6)
		if w6.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when seats > available_seats, got %d. Body: %s", w6.Code, w6.Body.String())
		}
	})

	// 2. Checkout multi-kursi (2 kursi) -> PENDING_PAYMENT, kursi BELUM berkurang
	var paymentID, bookingCode, qrTicketCode string
	t.Run("checkout 2 seats creates PENDING_PAYMENT without reducing seats", func(t *testing.T) {
		body, _ := json.Marshal(CreateOpenTripPaymentRequest{
			UserID:           "usr-peserta-pay",
			FullName:         "Andi Saputra",
			PhoneNumber:      "628123450001",
			EmergencyContact: "Ayah Andi (081234500099)",
			Seats:            intPtr(2),
			PaymentMethod:    "WISGO_PAY",
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)

		if w.Code != http.StatusCreated {
			t.Fatalf("Expected 201 Created, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		pay := resp.Data.(map[string]interface{})["payment"].(map[string]interface{})

		paymentID = pay["id"].(string)
		bookingCode = pay["booking_code"].(string)

		if !strings.HasPrefix(paymentID, "pay-") {
			t.Fatalf("Expected id with prefix pay-, got %s", paymentID)
		}
		if !strings.HasPrefix(bookingCode, "WISGO-OT-") {
			t.Fatalf("Expected booking_code with prefix WISGO-OT-, got %s", bookingCode)
		}
		if pay["status"] != PaymentStatusPending {
			t.Fatalf("Expected status PENDING_PAYMENT, got %v", pay["status"])
		}
		if int(pay["seats"].(float64)) != 2 {
			t.Fatalf("Expected seats 2, got %v", pay["seats"])
		}
		if pay["amount"].(float64) != 150000.0 {
			t.Fatalf("Expected amount 150000, got %v", pay["amount"])
		}
		if pay["payment_method"] != PaymentMethodWisgoPay {
			t.Fatalf("Expected payment_method WISGO_PAY, got %v", pay["payment_method"])
		}

		// Pastikan kursi trip st-001 masih 3 dan belum ada peserta
		detReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001", nil)
		detW := httptest.NewRecorder()
		r.ServeHTTP(detW, detReq)
		var detResp common.ResponseStandar
		_ = json.Unmarshal(detW.Body.Bytes(), &detResp)
		detData := detResp.Data.(map[string]interface{})
		trip := detData["trip"].(map[string]interface{})
		if int(trip["available_seats"].(float64)) != 3 {
			t.Fatalf("Expected available_seats still 3 before confirm, got %v", trip["available_seats"])
		}
		if int(detData["total_participants"].(float64)) != 0 {
			t.Fatalf("Expected 0 participants before confirm, got %v", detData["total_participants"])
		}
	})

	// 3. Confirm gagal oleh user lain (403) -> lalu Confirm sukses oleh pemilik -> ESCROW_LOCKED
	t.Run("confirm payment transitions to ESCROW_LOCKED, deducts 2 seats, adds participant, issues QR", func(t *testing.T) {
		// User lain -> 403
		otherBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-lain"})
		otherReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/confirm", bytes.NewReader(otherBody))
		otherReq.Header.Set("Content-Type", "application/json")
		otherW := httptest.NewRecorder()
		r.ServeHTTP(otherW, otherReq)
		if otherW.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 for non-owner confirm, got %d. Body: %s", otherW.Code, otherW.Body.String())
		}

		// Pemilik confirm -> 200 OK
		okBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-peserta-pay"})
		okReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/confirm", bytes.NewReader(okBody))
		okReq.Header.Set("Content-Type", "application/json")
		okW := httptest.NewRecorder()
		r.ServeHTTP(okW, okReq)
		if okW.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on confirm, got %d. Body: %s", okW.Code, okW.Body.String())
		}

		var resp common.ResponseStandar
		_ = json.Unmarshal(okW.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		pay := data["payment"].(map[string]interface{})
		trip := data["trip"].(map[string]interface{})

		if pay["status"] != PaymentStatusEscrowLocked {
			t.Fatalf("Expected status ESCROW_LOCKED, got %v", pay["status"])
		}
		expectedQR := "WISGO-QR-ST-001-" + strings.ToUpper(bookingCode)
		qrTicketCode = pay["qr_ticket_code"].(string)
		if qrTicketCode != expectedQR {
			t.Fatalf("Expected qr_ticket_code %s, got %s", expectedQR, qrTicketCode)
		}
		if pay["paid_at"] == nil {
			t.Fatalf("Expected paid_at to be set")
		}
		if int(trip["available_seats"].(float64)) != 1 {
			t.Fatalf("Expected available_seats 1 (3 - 2), got %v", trip["available_seats"])
		}

		// Cek peserta masuk ke open_trip_participants
		detReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001", nil)
		detW := httptest.NewRecorder()
		r.ServeHTTP(detW, detReq)
		var detResp common.ResponseStandar
		_ = json.Unmarshal(detW.Body.Bytes(), &detResp)
		detData := detResp.Data.(map[string]interface{})
		if int(detData["total_participants"].(float64)) != 1 {
			t.Fatalf("Expected 1 participant after confirm, got %v", detData["total_participants"])
		}

		// Confirm ulang -> 400 "Pembayaran ini sudah diproses sebelumnya"
		dupReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/confirm", bytes.NewReader(okBody))
		dupReq.Header.Set("Content-Type", "application/json")
		dupW := httptest.NewRecorder()
		r.ServeHTTP(dupW, dupReq)
		if dupW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 on double confirm, got %d. Body: %s", dupW.Code, dupW.Body.String())
		}
		var dupResp common.ResponseStandar
		_ = json.Unmarshal(dupW.Body.Bytes(), &dupResp)
		if dupResp.Message != "Pembayaran ini sudah diproses sebelumnya" {
			t.Fatalf("Unexpected double confirm message: %s", dupResp.Message)
		}

		// User sudah ESCROW_LOCKED mencoba checkout lagi -> 400 ErrAlreadyJoined
		reCheckout, _ := json.Marshal(CreateOpenTripPaymentRequest{UserID: "usr-peserta-pay", Seats: intPtr(1)})
		reReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(reCheckout))
		reReq.Header.Set("Content-Type", "application/json")
		reW := httptest.NewRecorder()
		r.ServeHTTP(reW, reReq)
		if reW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 ErrAlreadyJoined when user already ESCROW_LOCKED, got %d. Body: %s", reW.Code, reW.Body.String())
		}
	})

	// 4. Redeem: gagal oleh non-host (403) & QR salah (400) -> sukses oleh Host (RELEASED) -> Refund gagal setelah RELEASED (400)
	t.Run("redeem by host releases escrow and blocks subsequent refund", func(t *testing.T) {
		// Non-host redeem -> 403
		nonHostBody, _ := json.Marshal(RedeemOpenTripEscrowRequest{UserID: "usr-peserta-pay", QRTicketCode: qrTicketCode})
		req1 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/redeem", bytes.NewReader(nonHostBody))
		req1.Header.Set("Content-Type", "application/json")
		w1 := httptest.NewRecorder()
		r.ServeHTTP(w1, req1)
		if w1.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 for non-host redeem, got %d. Body: %s", w1.Code, w1.Body.String())
		}
		var resp1 common.ResponseStandar
		_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
		if resp1.Message != "Hanya Host yang dapat memvalidasi E-Ticket dan mencairkan Escrow" {
			t.Fatalf("Unexpected 403 message: %s", resp1.Message)
		}

		// QR salah -> 400
		badQRBody, _ := json.Marshal(RedeemOpenTripEscrowRequest{UserID: "usr-002", QRTicketCode: "WISGO-QR-SALAH"})
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/redeem", bytes.NewReader(badQRBody))
		req2.Header.Set("Content-Type", "application/json")
		w2 := httptest.NewRecorder()
		r.ServeHTTP(w2, req2)
		if w2.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for wrong QR, got %d. Body: %s", w2.Code, w2.Body.String())
		}
		var resp2 common.ResponseStandar
		_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
		if resp2.Message != "Kode E-Ticket QR tidak cocok" {
			t.Fatalf("Unexpected wrong QR message: %s", resp2.Message)
		}

		// Host redeem dengan QR valid (termasuk trim spasi) -> 200 OK RELEASED
		okBody, _ := json.Marshal(RedeemOpenTripEscrowRequest{UserID: "usr-002", QRTicketCode: "  " + qrTicketCode + "  "})
		req3 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/redeem", bytes.NewReader(okBody))
		req3.Header.Set("Content-Type", "application/json")
		w3 := httptest.NewRecorder()
		r.ServeHTTP(w3, req3)
		if w3.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on host redeem, got %d. Body: %s", w3.Code, w3.Body.String())
		}
		var resp3 common.ResponseStandar
		_ = json.Unmarshal(w3.Body.Bytes(), &resp3)
		pay := resp3.Data.(map[string]interface{})["payment"].(map[string]interface{})
		if pay["status"] != PaymentStatusReleased {
			t.Fatalf("Expected status RELEASED, got %v", pay["status"])
		}
		if pay["redeemed_at"] == nil {
			t.Fatalf("Expected redeemed_at to be set")
		}

		// Refund setelah RELEASED -> 400
		refundBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: "usr-peserta-pay", Reason: "Batal mendadak"})
		req4 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/refund", bytes.NewReader(refundBody))
		req4.Header.Set("Content-Type", "application/json")
		w4 := httptest.NewRecorder()
		r.ServeHTTP(w4, req4)
		if w4.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when refunding RELEASED payment, got %d. Body: %s", w4.Code, w4.Body.String())
		}
		var resp4 common.ResponseStandar
		_ = json.Unmarshal(w4.Body.Bytes(), &resp4)
		if resp4.Message != "Pembayaran yang sudah cair atau sudah di-refund tidak dapat dibatalkan" {
			t.Fatalf("Unexpected refund error message: %s", resp4.Message)
		}
	})
}

func TestOpenTripPayments_RefundFromEscrowLockedAndListFiltering(t *testing.T) {
	r, _ := setupTestRouter()
	// Seed trip st-001: Host = "usr-002", AvailableSeats = 3, CostPerPerson = 75000.0

	// 1. GET payments sebelum ada transaksi -> array kosong [] non-null, dan 404 untuk trip hilang
	t.Run("list payments empty non-null and 404 for unknown trip", func(t *testing.T) {
		req404 := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-404/payments", nil)
		w404 := httptest.NewRecorder()
		r.ServeHTTP(w404, req404)
		if w404.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 for missing trip, got %d", w404.Code)
		}

		req200 := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/payments?user_id=usr-002", nil)
		w200 := httptest.NewRecorder()
		r.ServeHTTP(w200, req200)
		if w200.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w200.Code, w200.Body.String())
		}
		if strings.Contains(w200.Body.String(), `"payments":null`) {
			t.Fatalf("Expected non-null payments slice [], got: %s", w200.Body.String())
		}
	})

	// 2. Peserta A checkout 2 kursi & confirm -> ESCROW_LOCKED (kursi 3 -> 1), lalu peserta A refund -> kursi 1 -> 3 & terhapus dari participants
	var payAID string
	t.Run("participant refunds ESCROW_LOCKED payment restores 2 seats and removes participant", func(t *testing.T) {
		// Checkout 2 kursi
		checkoutBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
			UserID:           "usr-peserta-A",
			FullName:         "Dina Rahmawati",
			PhoneNumber:      "6281211122233",
			EmergencyContact: "Ibu Dina (081211122299)",
			Seats:            intPtr(2),
		})
		req1 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(checkoutBody))
		req1.Header.Set("Content-Type", "application/json")
		w1 := httptest.NewRecorder()
		r.ServeHTTP(w1, req1)
		if w1.Code != http.StatusCreated {
			t.Fatalf("Expected 201 Created, got %d. Body: %s", w1.Code, w1.Body.String())
		}
		var resp1 common.ResponseStandar
		_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
		payA := resp1.Data.(map[string]interface{})["payment"].(map[string]interface{})
		payAID = payA["id"].(string)
		if payA["payment_method"] != PaymentMethodQRIS {
			t.Fatalf("Expected default payment_method QRIS, got %v", payA["payment_method"])
		}

		// Confirm via query param fallback user_id
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+payAID+"/confirm?user_id=usr-peserta-A", nil)
		w2 := httptest.NewRecorder()
		r.ServeHTTP(w2, req2)
		if w2.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on confirm, got %d. Body: %s", w2.Code, w2.Body.String())
		}

		// Pihak ketiga (bukan pemilik & bukan Host) mencoba refund -> 403
		unauthBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: "usr-penyusup"})
		reqUnauth := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+payAID+"/refund", bytes.NewReader(unauthBody))
		reqUnauth.Header.Set("Content-Type", "application/json")
		wUnauth := httptest.NewRecorder()
		r.ServeHTTP(wUnauth, reqUnauth)
		if wUnauth.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 for unauthorized refund, got %d. Body: %s", wUnauth.Code, wUnauth.Body.String())
		}

		// Peserta A refund -> 200 OK REFUNDED, kursi kembali 3, participants kosong
		refundBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: "usr-peserta-A", Reason: "Jadwal bentrok"})
		req3 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+payAID+"/refund", bytes.NewReader(refundBody))
		req3.Header.Set("Content-Type", "application/json")
		w3 := httptest.NewRecorder()
		r.ServeHTTP(w3, req3)
		if w3.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on refund, got %d. Body: %s", w3.Code, w3.Body.String())
		}

		var resp3 common.ResponseStandar
		_ = json.Unmarshal(w3.Body.Bytes(), &resp3)
		data3 := resp3.Data.(map[string]interface{})
		pay := data3["payment"].(map[string]interface{})
		trip := data3["trip"].(map[string]interface{})

		if pay["status"] != PaymentStatusRefunded {
			t.Fatalf("Expected status REFUNDED, got %v", pay["status"])
		}
		if pay["refunded_at"] == nil {
			t.Fatalf("Expected refunded_at to be set")
		}
		if int(trip["available_seats"].(float64)) != 3 {
			t.Fatalf("Expected available_seats restored to 3, got %v", trip["available_seats"])
		}

		// Verifikasi peserta terhapus dari participants
		detReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001", nil)
		detW := httptest.NewRecorder()
		r.ServeHTTP(detW, detReq)
		var detResp common.ResponseStandar
		_ = json.Unmarshal(detW.Body.Bytes(), &detResp)
		detData := detResp.Data.(map[string]interface{})
		if int(detData["total_participants"].(float64)) != 0 {
			t.Fatalf("Expected 0 participants after refund, got %v", detData["total_participants"])
		}

		// Refund ulang -> 400
		req4 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+payAID+"/refund", bytes.NewReader(refundBody))
		req4.Header.Set("Content-Type", "application/json")
		w4 := httptest.NewRecorder()
		r.ServeHTTP(w4, req4)
		if w4.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 on double refund, got %d", w4.Code)
		}
	})

	// 3. Peserta B checkout 1 kursi (default) -> uji filter GET /payments (Peserta B vs Host vs tanpa user_id)
	t.Run("list payments filters by participant vs host", func(t *testing.T) {
		checkoutB, _ := json.Marshal(CreateOpenTripPaymentRequest{
			UserID:           "usr-peserta-B",
			FullName:         "Fajar Nugraha",
			EmergencyContact: "Kakak Fajar (081244455566)",
			PaymentMethod:    "VIRTUAL_ACCOUNT",
		})
		reqB := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(checkoutB))
		reqB.Header.Set("Content-Type", "application/json")
		wB := httptest.NewRecorder()
		r.ServeHTTP(wB, reqB)
		if wB.Code != http.StatusCreated {
			t.Fatalf("Expected 201 Created for peserta B, got %d. Body: %s", wB.Code, wB.Body.String())
		}

		// Filter oleh peserta B -> hanya 1 (milik B)
		listBReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/payments?user_id=usr-peserta-B", nil)
		listBW := httptest.NewRecorder()
		r.ServeHTTP(listBW, listBReq)
		var listBResp common.ResponseStandar
		_ = json.Unmarshal(listBW.Body.Bytes(), &listBResp)
		dataB := listBResp.Data.(map[string]interface{})
		if int(dataB["total"].(float64)) != 1 {
			t.Fatalf("Expected total 1 for peserta B filter, got %v", dataB["total"])
		}

		// Filter oleh Host (usr-002) -> dapat melihat semua (2 transaksi: A & B)
		listHostReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/payments?user_id=usr-002", nil)
		listHostW := httptest.NewRecorder()
		r.ServeHTTP(listHostW, listHostReq)
		var listHostResp common.ResponseStandar
		_ = json.Unmarshal(listHostW.Body.Bytes(), &listHostResp)
		dataHost := listHostResp.Data.(map[string]interface{})
		if int(dataHost["total"].(float64)) != 2 {
			t.Fatalf("Expected total 2 for host view, got %v", dataHost["total"])
		}
	})
}

func TestGetSharedTrips_WithUserID_ReturnsJoinedAndActivePayments(t *testing.T) {
	r, _ := setupTestRouter()
	// Seed trip st-001: Host = "usr-002", AvailableSeats = 3, CostPerPerson = 75000.0
	const testUserID = "usr-sync-test"

	fetchSharedTrips := func(query string) (string, map[string]interface{}) {
		t.Helper()
		req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips"+query, nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on GET shared-trips%s, got %d. Body: %s", query, w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil {
			t.Fatalf("Failed to decode response: %v", err)
		}
		return w.Body.String(), resp.Data.(map[string]interface{})
	}

	// 0. Backward compatible: tanpa user_id hanya mengembalikan total & trips
	_, noUserData := fetchSharedTrips("")
	if _, hasJoined := noUserData["joined_trip_ids"]; hasJoined {
		t.Fatalf("Expected joined_trip_ids to be omitted when user_id is absent")
	}
	if _, hasPayments := noUserData["user_payments"]; hasPayments {
		t.Fatalf("Expected user_payments to be omitted when user_id is absent")
	}

	// 1. Sebelum bayar: joined_trip_ids = [], user_payments = [] (non-null)
	rawBefore, dataBefore := fetchSharedTrips("?user_id=" + testUserID)
	if strings.Contains(rawBefore, `"joined_trip_ids":null`) || strings.Contains(rawBefore, `"user_payments":null`) {
		t.Fatalf("Expected empty JSON arrays [] instead of null before payment, got: %s", rawBefore)
	}
	if len(dataBefore["joined_trip_ids"].([]interface{})) != 0 {
		t.Fatalf("Expected joined_trip_ids [] before payment, got %v", dataBefore["joined_trip_ids"])
	}
	if len(dataBefore["user_payments"].([]interface{})) != 0 {
		t.Fatalf("Expected user_payments [] before payment, got %v", dataBefore["user_payments"])
	}

	// 2. Setelah checkout (PENDING_PAYMENT): belum masuk joined_trip_ids / user_payments
	checkoutBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           testUserID,
		FullName:         "Rani Oktavia",
		PhoneNumber:      "6281277788899",
		EmergencyContact: "Ibu Rani (081277788800)",
		Seats:            intPtr(1),
		PaymentMethod:    PaymentMethodQRIS,
	})
	checkoutReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(checkoutBody))
	checkoutReq.Header.Set("Content-Type", "application/json")
	checkoutW := httptest.NewRecorder()
	r.ServeHTTP(checkoutW, checkoutReq)
	if checkoutW.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created on checkout, got %d. Body: %s", checkoutW.Code, checkoutW.Body.String())
	}
	var checkoutResp common.ResponseStandar
	_ = json.Unmarshal(checkoutW.Body.Bytes(), &checkoutResp)
	createdPay := checkoutResp.Data.(map[string]interface{})["payment"].(map[string]interface{})
	paymentID := createdPay["id"].(string)
	bookingCode := createdPay["booking_code"].(string)
	if createdPay["status"] != PaymentStatusPending {
		t.Fatalf("Expected status PENDING_PAYMENT, got %v", createdPay["status"])
	}

	_, dataPending := fetchSharedTrips("?user_id=" + testUserID)
	if len(dataPending["joined_trip_ids"].([]interface{})) != 0 {
		t.Fatalf("Expected joined_trip_ids [] while PENDING_PAYMENT, got %v", dataPending["joined_trip_ids"])
	}
	if len(dataPending["user_payments"].([]interface{})) != 0 {
		t.Fatalf("Expected user_payments [] while PENDING_PAYMENT, got %v", dataPending["user_payments"])
	}

	// 3. Setelah confirm (ESCROW_LOCKED): joined_trip_ids memuat st-001 & user_payments memuat payment dengan booking_code, qr_ticket_code, status ESCROW_LOCKED
	confirmBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: testUserID})
	confirmReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/confirm", bytes.NewReader(confirmBody))
	confirmReq.Header.Set("Content-Type", "application/json")
	confirmW := httptest.NewRecorder()
	r.ServeHTTP(confirmW, confirmReq)
	if confirmW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on confirm, got %d. Body: %s", confirmW.Code, confirmW.Body.String())
	}
	var confirmResp common.ResponseStandar
	_ = json.Unmarshal(confirmW.Body.Bytes(), &confirmResp)
	confirmedPay := confirmResp.Data.(map[string]interface{})["payment"].(map[string]interface{})
	expectedQR := confirmedPay["qr_ticket_code"].(string)

	_, dataLocked := fetchSharedTrips("?user_id=" + testUserID)
	joinedLocked := dataLocked["joined_trip_ids"].([]interface{})
	if len(joinedLocked) != 1 || joinedLocked[0].(string) != "st-001" {
		t.Fatalf("Expected joined_trip_ids [st-001] after confirm, got %v", joinedLocked)
	}
	paymentsLocked := dataLocked["user_payments"].([]interface{})
	if len(paymentsLocked) != 1 {
		t.Fatalf("Expected 1 active payment after confirm, got %d", len(paymentsLocked))
	}
	activePay := paymentsLocked[0].(map[string]interface{})
	if activePay["id"] != paymentID {
		t.Fatalf("Expected payment id %s, got %v", paymentID, activePay["id"])
	}
	if activePay["booking_code"] != bookingCode {
		t.Fatalf("Expected booking_code %s, got %v", bookingCode, activePay["booking_code"])
	}
	if activePay["qr_ticket_code"] != expectedQR || expectedQR == "" {
		t.Fatalf("Expected qr_ticket_code %s, got %v", expectedQR, activePay["qr_ticket_code"])
	}
	if activePay["status"] != PaymentStatusEscrowLocked {
		t.Fatalf("Expected status ESCROW_LOCKED, got %v", activePay["status"])
	}

	// 4. Setelah refund (REFUNDED): st-001 hilang kembali dari joined_trip_ids & user_payments
	refundBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: testUserID, Reason: "Batal ikut"})
	refundReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+paymentID+"/refund", bytes.NewReader(refundBody))
	refundReq.Header.Set("Content-Type", "application/json")
	refundW := httptest.NewRecorder()
	r.ServeHTTP(refundW, refundReq)
	if refundW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on refund, got %d. Body: %s", refundW.Code, refundW.Body.String())
	}

	rawRefunded, dataRefunded := fetchSharedTrips("?user_id=" + testUserID)
	if strings.Contains(rawRefunded, `"joined_trip_ids":null`) || strings.Contains(rawRefunded, `"user_payments":null`) {
		t.Fatalf("Expected empty JSON arrays [] instead of null after refund, got: %s", rawRefunded)
	}
	if len(dataRefunded["joined_trip_ids"].([]interface{})) != 0 {
		t.Fatalf("Expected joined_trip_ids [] after refund, got %v", dataRefunded["joined_trip_ids"])
	}
	if len(dataRefunded["user_payments"].([]interface{})) != 0 {
		t.Fatalf("Expected user_payments [] after refund, got %v", dataRefunded["user_payments"])
	}
}

func float64Ptr(v float64) *float64 {
	return &v
}

func TestHostArrivalAndParticipantConfirm_FullEscrowReleaseLifecycle(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	repo := NewRepository()
	// Destinasi BE-1 Lembah Harau (-0.1167, 100.6667)
	destLookup := &mockDestinationLookup{
		items: []models.Destination{
			{
				ID:        "dst-harau",
				Slug:      "lembah-harau",
				Name:      "Lembah Harau",
				Category:  "Alam",
				Latitude:  -0.1167,
				Longitude: 100.6667,
			},
		},
	}
	svc := NewServiceWithDestinations(repo, destLookup)
	handler := NewHandler(svc)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// Buat trip dengan destination_id dst-harau, CostPerPerson = 150000, AvailableSeats = 5
	createTripBody, _ := json.Marshal(CreateSharedTripRequest{
		UserID:         "usr-host-harau",
		Title:          "Open Trip Lembah Harau Sunrise",
		DestinationID:  "dst-harau",
		DepartureDate:  "2026-12-25",
		AvailableSeats: 5,
		CostPerPerson:  150000,
		ContactWA:      "6281200009999",
	})
	createTripReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(createTripBody))
	createTripReq.Header.Set("Content-Type", "application/json")
	createTripW := httptest.NewRecorder()
	r.ServeHTTP(createTripW, createTripReq)
	if createTripW.Code != http.StatusCreated {
		t.Fatalf("Setup create trip failed: %d %s", createTripW.Code, createTripW.Body.String())
	}
	var createTripResp common.ResponseStandar
	_ = json.Unmarshal(createTripW.Body.Bytes(), &createTripResp)
	tripID := createTripResp.Data.(map[string]interface{})["trip"].(map[string]interface{})["id"].(string)

	// Approve trip oleh Admin agar siap menerima pembayaran Escrow peserta
	verifyBody := []byte(`{"action":"approve"}`)
	verifyReq := httptest.NewRequest(http.MethodPost, "/api/v1/admin/community/shared-trips/"+tripID+"/verify", bytes.NewReader(verifyBody))
	verifyReq.Header.Set("Content-Type", "application/json")
	verifyReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	verifyW := httptest.NewRecorder()
	r.ServeHTTP(verifyW, verifyReq)
	if verifyW.Code != http.StatusOK {
		t.Fatalf("Admin approve trip failed: %d %s", verifyW.Code, verifyW.Body.String())
	}

	// Helper checkout + confirm payment
	makeEscrowLockedPayment := func(userID, fullName string, seats int) string {
		t.Helper()
		coBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
			UserID:        userID,
			FullName:      fullName,
			PhoneNumber:   "62812000111",
			EmergencyContact: "Keluarga (081299998888)",
			Seats:            intPtr(seats),
			PaymentMethod:    PaymentMethodQRIS,
		})
		coReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments", bytes.NewReader(coBody))
		coReq.Header.Set("Content-Type", "application/json")
		coW := httptest.NewRecorder()
		r.ServeHTTP(coW, coReq)
		if coW.Code != http.StatusCreated {
			t.Fatalf("Checkout failed for %s: %d %s", userID, coW.Code, coW.Body.String())
		}
		var coResp common.ResponseStandar
		_ = json.Unmarshal(coW.Body.Bytes(), &coResp)
		payID := coResp.Data.(map[string]interface{})["payment"].(map[string]interface{})["id"].(string)

		cfBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: userID})
		cfReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments/"+payID+"/confirm", bytes.NewReader(cfBody))
		cfReq.Header.Set("Content-Type", "application/json")
		cfW := httptest.NewRecorder()
		r.ServeHTTP(cfW, cfReq)
		if cfW.Code != http.StatusOK {
			t.Fatalf("Confirm payment failed for %s: %d %s", userID, cfW.Code, cfW.Body.String())
		}
		return payID
	}

	// Peserta 1 bayar 1 kursi = Rp 150.000
	pay1ID := makeEscrowLockedPayment("usr-p1", "Siti Nurbaya", 1)
	// Peserta 2 bayar 2 kursi = Rp 300.000
	pay2ID := makeEscrowLockedPayment("usr-p2", "Malin Kundang", 2)

	// Peserta 3 checkout tapi masih PENDING_PAYMENT (belum bayar)
	coPendingBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID: "usr-pending", FullName: "Belum Bayar", EmergencyContact: "Keluarga (081299997777)", Seats: intPtr(1), PaymentMethod: PaymentMethodQRIS,
	})
	coPendingReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments", bytes.NewReader(coPendingBody))
	coPendingReq.Header.Set("Content-Type", "application/json")
	coPendingW := httptest.NewRecorder()
	r.ServeHTTP(coPendingW, coPendingReq)
	if coPendingW.Code != http.StatusCreated {
		t.Fatalf("Checkout pending failed: %d", coPendingW.Code)
	}

	// 0. GET /host-arrival sebelum Host melapor -> 200 dengan arrival_report: null dan ringkasan escrow 2 / 450000
	t.Run("GET host-arrival before report returns null report and escrow summary", func(t *testing.T) {
		req404 := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-404/host-arrival", nil)
		w404 := httptest.NewRecorder()
		r.ServeHTTP(w404, req404)
		if w404.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 for unknown trip, got %d", w404.Code)
		}

		req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", nil)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		if data["arrival_report"] != nil {
			t.Fatalf("Expected arrival_report nil before report, got %v", data["arrival_report"])
		}
		if data["target_name"] != "Lembah Harau" || data["target_latitude"].(float64) != -0.1167 {
			t.Fatalf("Unexpected target info: %+v", data)
		}
		if int(data["escrow_locked_count"].(float64)) != 2 || data["escrow_locked_amount"].(float64) != 450000 {
			t.Fatalf("Expected escrow_locked 2 / 450000, got count=%v amount=%v", data["escrow_locked_count"], data["escrow_locked_amount"])
		}
	})

	// 0b. Peserta konfirmasi sebelum Host melapor -> 400 Bad Request
	t.Run("participant cannot confirm before host submits arrival", func(t *testing.T) {
		body, _ := json.Marshal(ConfirmHostArrivalRequest{UserID: "usr-p1"})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/confirm-host-arrival", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 before host reports, got %d. Body: %s", w.Code, w.Body.String())
		}
	})

	// 1. Host lapor lokasi > 200m -> 400; non-host -> 403; payload kosong -> 400; trip hilang -> 404
	t.Run("host arrival validations and geofence > 200m", func(t *testing.T) {
		// Payload kosong -> 400
		badBody, _ := json.Marshal(SubmitHostArrivalRequest{UserID: "usr-host-harau", Latitude: float64Ptr(-0.1167), Longitude: float64Ptr(100.6667), Notes: "  "})
		badReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", bytes.NewReader(badBody))
		badReq.Header.Set("Content-Type", "application/json")
		badW := httptest.NewRecorder()
		r.ServeHTTP(badW, badReq)
		if badW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for empty notes, got %d. Body: %s", badW.Code, badW.Body.String())
		}

		// Trip not found -> 404
		nfBody, _ := json.Marshal(SubmitHostArrivalRequest{UserID: "usr-host-harau", Latitude: float64Ptr(-0.1167), Longitude: float64Ptr(100.6667), Notes: "Tiba"})
		nfReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-404/host-arrival", bytes.NewReader(nfBody))
		nfReq.Header.Set("Content-Type", "application/json")
		nfW := httptest.NewRecorder()
		r.ServeHTTP(nfW, nfReq)
		if nfW.Code != http.StatusNotFound {
			t.Fatalf("Expected 404 for unknown trip, got %d", nfW.Code)
		}

		// Non-host lapor -> 403 Forbidden
		nonHostBody, _ := json.Marshal(SubmitHostArrivalRequest{UserID: "usr-p1", Latitude: float64Ptr(-0.1167), Longitude: float64Ptr(100.6667), Notes: "Ngaku host"})
		nonHostReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", bytes.NewReader(nonHostBody))
		nonHostReq.Header.Set("Content-Type", "application/json")
		nonHostW := httptest.NewRecorder()
		r.ServeHTTP(nonHostW, nonHostReq)
		if nonHostW.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 for non-host arrival report, got %d. Body: %s", nonHostW.Code, nonHostW.Body.String())
		}

		// Lokasi > 200m (~1.1 km dari Lembah Harau) -> 400 Bad Request
		farBody, _ := json.Marshal(SubmitHostArrivalRequest{
			UserID:    "usr-host-harau",
			Latitude:  float64Ptr(-0.1267),
			Longitude: float64Ptr(100.6667),
			Notes:     "Masih di jalan raya",
		})
		farReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", bytes.NewReader(farBody))
		farReq.Header.Set("Content-Type", "application/json")
		farW := httptest.NewRecorder()
		r.ServeHTTP(farW, farReq)
		if farW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for > 200m geofence, got %d. Body: %s", farW.Code, farW.Body.String())
		}
		var farResp common.ResponseStandar
		_ = json.Unmarshal(farW.Body.Bytes(), &farResp)
		if !strings.Contains(farResp.Message, "radius <= 200 meter") || !strings.Contains(farResp.Message, "Lembah Harau") {
			t.Fatalf("Unexpected geofence message: %s", farResp.Message)
		}
	})

	// 2. Host lapor lokasi <= 200m -> 200 OK (PENDING_PARTICIPANT_CONFIRM)
	t.Run("host arrival within 200m succeeds with PENDING_PARTICIPANT_CONFIRM", func(t *testing.T) {
		nearBody, _ := json.Marshal(SubmitHostArrivalRequest{
			UserID:    "usr-host-harau",
			Latitude:  float64Ptr(-0.1170), // ~33 meter dari -0.1167, 100.6667
			Longitude: float64Ptr(100.6668),
			Notes:     "Sudah tiba di gerbang utama Lembah Harau, mobil Avanza BA 1234 XX",
			PhotoURL:  "https://cdn.wisgo.id/arrival/harau-01.jpg",
		})
		nearReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", bytes.NewReader(nearBody))
		nearReq.Header.Set("Content-Type", "application/json")
		nearW := httptest.NewRecorder()
		r.ServeHTTP(nearW, nearReq)
		if nearW.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK for <= 200m arrival, got %d. Body: %s", nearW.Code, nearW.Body.String())
		}

		var resp common.ResponseStandar
		_ = json.Unmarshal(nearW.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		rep := data["arrival_report"].(map[string]interface{})
		if rep["status"] != ArrivalStatusPendingConfirm {
			t.Fatalf("Expected status PENDING_PARTICIPANT_CONFIRM, got %v", rep["status"])
		}
		if rep["distance_meters"].(float64) <= 0 || rep["distance_meters"].(float64) > 200 {
			t.Fatalf("Expected distance_meters in (0, 200], got %v", rep["distance_meters"])
		}
		if data["target_latitude"].(float64) != -0.1167 || data["target_longitude"].(float64) != 100.6667 {
			t.Fatalf("Unexpected target coordinates: %+v", data)
		}
	})

	// 3. Non-peserta / peserta belum bayar / Host konfirmasi sendiri -> 403
	t.Run("unauthorized confirm returns 403", func(t *testing.T) {
		cases := []struct {
			name   string
			userID string
		}{
			{name: "host cannot confirm own arrival", userID: "usr-host-harau"},
			{name: "non-participant cannot confirm", userID: "usr-orang-asing"},
			{name: "pending payment participant cannot confirm", userID: "usr-pending"},
		}
		for _, tc := range cases {
			body, _ := json.Marshal(ConfirmHostArrivalRequest{UserID: tc.userID})
			req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/confirm-host-arrival", bytes.NewReader(body))
			req.Header.Set("Content-Type", "application/json")
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)
			if w.Code != http.StatusForbidden {
				t.Fatalf("[%s] Expected 403 Forbidden, got %d. Body: %s", tc.name, w.Code, w.Body.String())
			}
		}

		// Empty user_id -> 400
		emptyBody, _ := json.Marshal(ConfirmHostArrivalRequest{UserID: " "})
		emptyReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/confirm-host-arrival", bytes.NewReader(emptyBody))
		emptyReq.Header.Set("Content-Type", "application/json")
		emptyW := httptest.NewRecorder()
		r.ServeHTTP(emptyW, emptyReq)
		if emptyW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 for empty user_id, got %d", emptyW.Code)
		}
	})

	// 4. Peserta ESCROW_LOCKED ke-1 mengonfirmasi kehadiran Host -> 200 RELEASED untuk 100% semua pembayaran (Rp 150rb + Rp 300rb = Rp 450rb)
	t.Run("first ESCROW_LOCKED participant confirms and releases 100% of all locked payments", func(t *testing.T) {
		cfBody, _ := json.Marshal(ConfirmHostArrivalRequest{UserID: "usr-p1"})
		cfReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/confirm-host-arrival", bytes.NewReader(cfBody))
		cfReq.Header.Set("Content-Type", "application/json")
		cfW := httptest.NewRecorder()
		r.ServeHTTP(cfW, cfReq)
		if cfW.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on confirm-host-arrival, got %d. Body: %s", cfW.Code, cfW.Body.String())
		}

		var resp common.ResponseStandar
		_ = json.Unmarshal(cfW.Body.Bytes(), &resp)
		data := resp.Data.(map[string]interface{})
		if int(data["released_count"].(float64)) != 2 {
			t.Fatalf("Expected released_count == 2, got %v", data["released_count"])
		}
		if data["released_amount"].(float64) != 450000 {
			t.Fatalf("Expected released_amount == 450000, got %v", data["released_amount"])
		}

		rep := data["arrival_report"].(map[string]interface{})
		if rep["status"] != ArrivalStatusReleased {
			t.Fatalf("Expected arrival_report status RELEASED, got %v", rep["status"])
		}
		if rep["confirmed_by_user_id"] != "usr-p1" || rep["confirmed_by_name"] != "Siti Nurbaya" {
			t.Fatalf("Unexpected confirmer info: %+v", rep)
		}
		if rep["confirmed_at"] == nil {
			t.Fatalf("Expected confirmed_at to be set")
		}

		payments := data["payments"].([]interface{})
		if len(payments) != 2 {
			t.Fatalf("Expected 2 released payments returned, got %d", len(payments))
		}
		for _, item := range payments {
			pm := item.(map[string]interface{})
			if pm["status"] != PaymentStatusReleased || pm["redeemed_at"] == nil {
				t.Fatalf("Expected payment status RELEASED and redeemed_at set, got %+v", pm)
			}
		}

		// Peserta ke-2 mencoba konfirmasi ulang -> 400 (sudah cair)
		dupBody, _ := json.Marshal(ConfirmHostArrivalRequest{UserID: "usr-p2"})
		dupReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/confirm-host-arrival", bytes.NewReader(dupBody))
		dupReq.Header.Set("Content-Type", "application/json")
		dupW := httptest.NewRecorder()
		r.ServeHTTP(dupW, dupReq)
		if dupW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when confirming already RELEASED arrival, got %d. Body: %s", dupW.Code, dupW.Body.String())
		}

		// Host mencoba submit arrival ulang setelah RELEASED -> 400
		reSubmitBody, _ := json.Marshal(SubmitHostArrivalRequest{
			UserID: "usr-host-harau", Latitude: float64Ptr(-0.1167), Longitude: float64Ptr(100.6667), Notes: "Ulang",
		})
		reSubmitReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", bytes.NewReader(reSubmitBody))
		reSubmitReq.Header.Set("Content-Type", "application/json")
		reSubmitW := httptest.NewRecorder()
		r.ServeHTTP(reSubmitW, reSubmitReq)
		if reSubmitW.Code != http.StatusBadRequest {
			t.Fatalf("Expected 400 when host re-submits after RELEASED, got %d. Body: %s", reSubmitW.Code, reSubmitW.Body.String())
		}

		// Kedua peserta (p1 & p2) tidak bisa Refund lagi setelah RELEASED -> 400
		for _, pair := range []struct {
			uid string
			pid string
		}{
			{uid: "usr-p1", pid: pay1ID},
			{uid: "usr-p2", pid: pay2ID},
		} {
			refBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: pair.uid, Reason: "Minta refund setelah cair"})
			refReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments/"+pair.pid+"/refund", bytes.NewReader(refBody))
			refReq.Header.Set("Content-Type", "application/json")
			refW := httptest.NewRecorder()
			r.ServeHTTP(refW, refReq)
			if refW.Code != http.StatusBadRequest {
				t.Fatalf("Expected 400 refund blocked after RELEASED for %s, got %d. Body: %s", pair.uid, refW.Code, refW.Body.String())
			}
		}

		// Verifikasi GET /host-arrival sesudah RELEASED
		getReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID+"/host-arrival", nil)
		getW := httptest.NewRecorder()
		r.ServeHTTP(getW, getReq)
		if getW.Code != http.StatusOK {
			t.Fatalf("Expected 200 OK on GET host-arrival after release, got %d", getW.Code)
		}
		var getResp common.ResponseStandar
		_ = json.Unmarshal(getW.Body.Bytes(), &getResp)
		getData := getResp.Data.(map[string]interface{})
		if int(getData["escrow_locked_count"].(float64)) != 0 || getData["escrow_locked_amount"].(float64) != 0 {
			t.Fatalf("Expected escrow_locked 0/0 after release, got %+v", getData)
		}
		if int(getData["released_count"].(float64)) != 2 || getData["released_amount"].(float64) != 450000 {
			t.Fatalf("Expected released 2/450000 after release, got %+v", getData)
		}
	})
}

func TestHostArrival_LegacyTripWithoutDestinationLookup(t *testing.T) {
	r, _ := setupTestRouter()
	// Seed trip st-001 (usr-002) tidak punya destination_id -> legacy fallback

	// Koordinat (0, 0) pada trip legacy -> ditolak 400
	zeroBody, _ := json.Marshal(SubmitHostArrivalRequest{
		UserID: "usr-002", Latitude: float64Ptr(0), Longitude: float64Ptr(0), Notes: "Tiba",
	})
	zeroReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/host-arrival", bytes.NewReader(zeroBody))
	zeroReq.Header.Set("Content-Type", "application/json")
	zeroW := httptest.NewRecorder()
	r.ServeHTTP(zeroW, zeroReq)
	if zeroW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for (0,0) coordinates on legacy trip, got %d. Body: %s", zeroW.Code, zeroW.Body.String())
	}

	// Koordinat valid non-zero -> 200 OK dengan distance_meters == 0
	okBody, _ := json.Marshal(SubmitHostArrivalRequest{
		UserID: "usr-002", Latitude: float64Ptr(-0.9471), Longitude: float64Ptr(100.4172), Notes: "Tiba di titik kumpul Padang",
	})
	okReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/host-arrival", bytes.NewReader(okBody))
	okReq.Header.Set("Content-Type", "application/json")
	okW := httptest.NewRecorder()
	r.ServeHTTP(okW, okReq)
	if okW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK for valid coordinates on legacy trip, got %d. Body: %s", okW.Code, okW.Body.String())
	}
	var resp common.ResponseStandar
	_ = json.Unmarshal(okW.Body.Bytes(), &resp)
	rep := resp.Data.(map[string]interface{})["arrival_report"].(map[string]interface{})
	if rep["distance_meters"].(float64) != 0 {
		t.Fatalf("Expected distance_meters == 0 on legacy trip, got %v", rep["distance_meters"])
	}
}

func TestRepositoryReadinessLifecycle(t *testing.T) {
	repo := NewRepository()
	trip := models.SharedTrip{
		ID:               "st-readiness-01",
		UserID:           "usr-host-01",
		Title:            "Open Trip Kesiapan Harau",
		DestinationRoute: "Lembah Harau",
		AvailableSeats:   4,
		CostPerPerson:    100000,
	}
	if err := repo.SaveSharedTrip(trip); err != nil {
		t.Fatalf("SaveSharedTrip failed: %v", err)
	}

	// 1. GetSharedTripReadiness pada trip valid -> slice kosong non-nil & summary 0/0/0
	initial, err := repo.GetSharedTripReadiness(trip.ID)
	if err != nil {
		t.Fatalf("Expected nil error on valid trip, got %v", err)
	}
	if initial == nil {
		t.Fatal("Expected non-nil response")
	}
	if initial.Readiness == nil {
		t.Fatal("Expected non-nil empty Readiness slice, got nil")
	}
	if len(initial.Readiness) != 0 {
		t.Fatalf("Expected 0 items, got %d", len(initial.Readiness))
	}
	if initial.Summary != (ReadinessSummary{DoneCount: 0, TotalCount: 0, Percent: 0}) {
		t.Fatalf("Expected 0/0/0 summary, got %+v", initial.Summary)
	}

	// 2. GetSharedTripReadiness pada trip tidak dikenal -> ErrSharedTripNotFound
	if _, err := repo.GetSharedTripReadiness("st-unknown-999"); !errors.Is(err, ErrSharedTripNotFound) {
		t.Fatalf("Expected ErrSharedTripNotFound, got %v", err)
	}

	// 3. ReplaceSharedTripReadiness oleh Host menyimpan SortOrder 0..n-1, IsDone, Category
	saved, err := repo.ReplaceSharedTripReadiness(trip.ID, "usr-host-01", []models.OpenTripReadinessItem{
		{
			Title:       "Booking Armada Hiace",
			Description: "DP lunas ke PO Padang",
			Category:    "Transportasi",
			IsDone:      true,
		},
		{
			Title:       "Izin Pokdarwis Nagari",
			Description: "Surat pemberitahuan rombongan",
			Category:    "Perizinan",
			IsDone:      false,
		},
	})
	if err != nil {
		t.Fatalf("Expected nil error on Host ReplaceSharedTripReadiness, got %v", err)
	}
	if len(saved) != 2 {
		t.Fatalf("Expected 2 saved items, got %d", len(saved))
	}
	if saved[0].SortOrder != 0 || saved[1].SortOrder != 1 {
		t.Fatalf("Expected SortOrder 0..1, got %d and %d", saved[0].SortOrder, saved[1].SortOrder)
	}
	if !saved[0].IsDone || saved[0].Category != "Transportasi" || saved[0].ID == "" {
		t.Fatalf("Unexpected first item: %+v", saved[0])
	}
	if saved[1].IsDone || saved[1].Category != "Perizinan" || saved[1].ID == "" {
		t.Fatalf("Unexpected second item: %+v", saved[1])
	}

	afterSave, err := repo.GetSharedTripReadiness(trip.ID)
	if err != nil {
		t.Fatalf("GetSharedTripReadiness after save failed: %v", err)
	}
	if afterSave.Summary != (ReadinessSummary{DoneCount: 1, TotalCount: 2, Percent: 50}) {
		t.Fatalf("Expected summary 1/2/50, got %+v", afterSave.Summary)
	}

	// 4. ReplaceSharedTripReadiness oleh Non-Host -> ErrUnauthorizedReadiness & data tidak berubah
	_, err = repo.ReplaceSharedTripReadiness(trip.ID, "usr-intruder-99", []models.OpenTripReadinessItem{
		{Title: "Item Bajakan", Category: "Logistik", IsDone: true},
	})
	if !errors.Is(err, ErrUnauthorizedReadiness) {
		t.Fatalf("Expected ErrUnauthorizedReadiness for non-host, got %v", err)
	}
	unchanged, err := repo.GetSharedTripReadiness(trip.ID)
	if err != nil {
		t.Fatalf("GetSharedTripReadiness after unauthorized attempt failed: %v", err)
	}
	if len(unchanged.Readiness) != 2 || unchanged.Readiness[0].Title != "Booking Armada Hiace" {
		t.Fatalf("Expected stored data unchanged after non-host attempt, got %+v", unchanged.Readiness)
	}

	// 5. ReplaceSharedTripReadiness dengan slice kosong [] menghapus seluruh item tanpa error
	cleared, err := repo.ReplaceSharedTripReadiness(trip.ID, "usr-host-01", []models.OpenTripReadinessItem{})
	if err != nil {
		t.Fatalf("Expected nil error when clearing readiness items, got %v", err)
	}
	if cleared == nil || len(cleared) != 0 {
		t.Fatalf("Expected non-nil empty slice on clear, got %+v", cleared)
	}
	afterClear, err := repo.GetSharedTripReadiness(trip.ID)
	if err != nil {
		t.Fatalf("GetSharedTripReadiness after clear failed: %v", err)
	}
	if afterClear.Readiness == nil || len(afterClear.Readiness) != 0 {
		t.Fatalf("Expected non-nil empty Readiness slice after clear, got %+v", afterClear.Readiness)
	}
	if afterClear.Summary != (ReadinessSummary{DoneCount: 0, TotalCount: 0, Percent: 0}) {
		t.Fatalf("Expected 0/0/0 summary after clear, got %+v", afterClear.Summary)
	}
}

func TestReadinessEndpointsHostOnly(t *testing.T) {
	r, _ := setupTestRouter()

	// Buat trip baru oleh Host "usr-host-rdy"
	createBody, _ := json.Marshal(CreateSharedTripRequest{
		UserID:           "usr-host-rdy",
		Title:            "Open Trip Mandeh Kesiapan",
		DestinationRoute: "Padang -> Kawasan Mandeh",
		DepartureDate:    "2026-12-15",
		AvailableSeats:   6,
		CostPerPerson:    150000,
		ContactWA:        "628123450000",
	})
	createReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(createBody))
	createReq.Header.Set("Content-Type", "application/json")
	createW := httptest.NewRecorder()
	r.ServeHTTP(createW, createReq)
	if createW.Code != http.StatusCreated {
		t.Fatalf("Setup CreateSharedTrip failed: %d %s", createW.Code, createW.Body.String())
	}
	var createResp common.ResponseStandar
	_ = json.Unmarshal(createW.Body.Bytes(), &createResp)
	tripID := createResp.Data.(map[string]interface{})["trip"].(map[string]interface{})["id"].(string)

	// 1. GET .../readiness pada trip baru -> 200, readiness: [], summary.percent == 0
	getReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID+"/readiness", nil)
	getW := httptest.NewRecorder()
	r.ServeHTTP(getW, getReq)
	if getW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on initial GET readiness, got %d. Body: %s", getW.Code, getW.Body.String())
	}
	var getResp common.ResponseStandar
	_ = json.Unmarshal(getW.Body.Bytes(), &getResp)
	getData := getResp.Data.(map[string]interface{})
	rawList, ok := getData["readiness"].([]interface{})
	if !ok || len(rawList) != 0 {
		t.Fatalf("Expected non-null empty readiness array, got %#v", getData["readiness"])
	}
	getSummary := getData["summary"].(map[string]interface{})
	if int(getSummary["percent"].(float64)) != 0 {
		t.Fatalf("Expected initial percent 0, got %v", getSummary["percent"])
	}

	// 2. PUT .../readiness oleh Host dengan 2 item (1 done, 1 not done, 1 kategori "Random" -> "Logistik") -> 200
	putBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-host-rdy",
		Items: []ReadinessItemInput{
			{
				Title:       "Sewa Kapal Hopping Island",
				Description: "Kapal kayu 10 penumpang + life jacket",
				Category:    "Transportasi",
				IsDone:      true,
			},
			{
				Title:       "Kotak P3K & Air Mineral",
				Description: "Stok cadangan di dermaga Carocok",
				Category:    "Random",
				IsDone:      false,
			},
		},
	})
	putReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(putBody))
	putReq.Header.Set("Content-Type", "application/json")
	putW := httptest.NewRecorder()
	r.ServeHTTP(putW, putReq)
	if putW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on Host PUT readiness, got %d. Body: %s", putW.Code, putW.Body.String())
	}
	var putResp common.ResponseStandar
	_ = json.Unmarshal(putW.Body.Bytes(), &putResp)
	putData := putResp.Data.(map[string]interface{})
	putItems := putData["readiness"].([]interface{})
	if len(putItems) != 2 {
		t.Fatalf("Expected 2 items returned, got %d", len(putItems))
	}
	secondItem := putItems[1].(map[string]interface{})
	if secondItem["category"] != "Logistik" {
		t.Fatalf("Expected unknown category 'Random' normalized to 'Logistik', got %v", secondItem["category"])
	}
	putSummary := putData["summary"].(map[string]interface{})
	if int(putSummary["done_count"].(float64)) != 1 ||
		int(putSummary["total_count"].(float64)) != 2 ||
		int(putSummary["percent"].(float64)) != 50 {
		t.Fatalf("Expected summary {1, 2, 50}, got %+v", putSummary)
	}

	// 3. PUT .../readiness oleh Non-Host -> 403 Forbidden (data tetap aman)
	nonHostBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-participant-01",
		Items: []ReadinessItemInput{
			{Title: "Ubah tanpa izin", Category: "Keamanan", IsDone: true},
		},
	})
	nonHostReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(nonHostBody))
	nonHostReq.Header.Set("Content-Type", "application/json")
	nonHostW := httptest.NewRecorder()
	r.ServeHTTP(nonHostW, nonHostReq)
	if nonHostW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden for non-host PUT, got %d. Body: %s", nonHostW.Code, nonHostW.Body.String())
	}

	verifyReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID+"/readiness", nil)
	verifyW := httptest.NewRecorder()
	r.ServeHTTP(verifyW, verifyReq)
	var verifyResp common.ResponseStandar
	_ = json.Unmarshal(verifyW.Body.Bytes(), &verifyResp)
	verifyItems := verifyResp.Data.(map[string]interface{})["readiness"].([]interface{})
	if len(verifyItems) != 2 {
		t.Fatalf("Expected stored readiness items untouched (2 items) after 403, got %d", len(verifyItems))
	}

	// 4. PUT .../readiness tanpa user_id -> 400 Bad Request
	noUserBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "   ",
		Items:  []ReadinessItemInput{{Title: "Tes"}},
	})
	noUserReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(noUserBody))
	noUserReq.Header.Set("Content-Type", "application/json")
	noUserW := httptest.NewRecorder()
	r.ServeHTTP(noUserW, noUserReq)
	if noUserW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for missing user_id, got %d. Body: %s", noUserW.Code, noUserW.Body.String())
	}

	// 5. PUT .../readiness dengan item title kosong/whitespace -> 400 Bad Request
	emptyTitleBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-host-rdy",
		Items:  []ReadinessItemInput{{Title: "   ", Category: "Akomodasi"}},
	})
	emptyTitleReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(emptyTitleBody))
	emptyTitleReq.Header.Set("Content-Type", "application/json")
	emptyTitleW := httptest.NewRecorder()
	r.ServeHTTP(emptyTitleW, emptyTitleReq)
	if emptyTitleW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for whitespace-only title, got %d. Body: %s", emptyTitleW.Code, emptyTitleW.Body.String())
	}

	// 6. PUT .../readiness oleh Host dengan items: [] -> 200, readiness: [], summary.percent == 0
	clearBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-host-rdy",
		Items:  []ReadinessItemInput{},
	})
	clearReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(clearBody))
	clearReq.Header.Set("Content-Type", "application/json")
	clearW := httptest.NewRecorder()
	r.ServeHTTP(clearW, clearReq)
	if clearW.Code != http.StatusOK {
		t.Fatalf("Expected 200 when Host clears readiness items, got %d. Body: %s", clearW.Code, clearW.Body.String())
	}
	var clearResp common.ResponseStandar
	_ = json.Unmarshal(clearW.Body.Bytes(), &clearResp)
	clearData := clearResp.Data.(map[string]interface{})
	clearList, ok := clearData["readiness"].([]interface{})
	if !ok || len(clearList) != 0 {
		t.Fatalf("Expected empty non-null readiness slice after clear, got %#v", clearData["readiness"])
	}
	clearSummary := clearData["summary"].(map[string]interface{})
	if int(clearSummary["percent"].(float64)) != 0 {
		t.Fatalf("Expected percent 0 after clear, got %v", clearSummary["percent"])
	}

	// 7. GET & PUT .../readiness pada trip ID tidak ada -> 404 Not Found
	notFoundGetReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-missing-404/readiness", nil)
	notFoundGetW := httptest.NewRecorder()
	r.ServeHTTP(notFoundGetW, notFoundGetReq)
	if notFoundGetW.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 on GET unknown trip readiness, got %d", notFoundGetW.Code)
	}

	notFoundPutReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-missing-404/readiness", bytes.NewReader(clearBody))
	notFoundPutReq.Header.Set("Content-Type", "application/json")
	notFoundPutW := httptest.NewRecorder()
	r.ServeHTTP(notFoundPutW, notFoundPutReq)
	if notFoundPutW.Code != http.StatusNotFound {
		t.Fatalf("Expected 404 on PUT unknown trip readiness, got %d", notFoundPutW.Code)
	}
}

func TestCommunityCategoriesEndpointAndReadinessCategoryID(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. GET /categories?module_type=trip_readiness -> 200 (5 kategori)
	req1 := httptest.NewRequest(http.MethodGet, "/api/v1/community/categories?module_type=trip_readiness", nil)
	w1 := httptest.NewRecorder()
	r.ServeHTTP(w1, req1)
	if w1.Code != http.StatusOK {
		t.Fatalf("Expected 200 on GET trip_readiness categories, got %d. Body: %s", w1.Code, w1.Body.String())
	}
	var resp1 common.ResponseStandar
	_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
	d1 := resp1.Data.(map[string]interface{})
	if int(d1["total"].(float64)) != 5 {
		t.Fatalf("Expected 5 trip_readiness categories, got %v", d1["total"])
	}

	// 2. GET /categories?module_type=trip_packing -> 200 (5 kategori)
	req2 := httptest.NewRequest(http.MethodGet, "/api/v1/community/categories?module_type=trip_packing", nil)
	w2 := httptest.NewRecorder()
	r.ServeHTTP(w2, req2)
	if w2.Code != http.StatusOK {
		t.Fatalf("Expected 200 on GET trip_packing categories, got %d. Body: %s", w2.Code, w2.Body.String())
	}
	var resp2 common.ResponseStandar
	_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
	d2 := resp2.Data.(map[string]interface{})
	if int(d2["total"].(float64)) != 5 {
		t.Fatalf("Expected 5 trip_packing categories, got %v", d2["total"])
	}

	// 3. GET /categories tanpa module_type -> 400
	req3 := httptest.NewRequest(http.MethodGet, "/api/v1/community/categories", nil)
	w3 := httptest.NewRecorder()
	r.ServeHTTP(w3, req3)
	if w3.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 when module_type missing, got %d", w3.Code)
	}

	// 4. PUT .../readiness pakai category_id -> auto resolve nama kategori
	putBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-002",
		Items: []ReadinessItemInput{
			{Title: "Cek Armada Hiace", CategoryID: "cat_rdy_transportasi", IsDone: true},
		},
	})
	req4 := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/st-001/readiness", bytes.NewReader(putBody))
	req4.Header.Set("Content-Type", "application/json")
	w4 := httptest.NewRecorder()
	r.ServeHTTP(w4, req4)
	if w4.Code != http.StatusOK {
		t.Fatalf("Expected 200 on PUT readiness with category_id, got %d. Body: %s", w4.Code, w4.Body.String())
	}
	var resp4 common.ResponseStandar
	_ = json.Unmarshal(w4.Body.Bytes(), &resp4)
	d4 := resp4.Data.(map[string]interface{})
	items4 := d4["readiness"].([]interface{})
	first := items4[0].(map[string]interface{})
	if first["category_id"] != "cat_rdy_transportasi" || first["category"] != "Transportasi" {
		t.Fatalf("Expected resolved category_id=cat_rdy_transportasi & category=Transportasi, got %#v", first)
	}

	// 5. GET /categories?module_type=destination -> 200 (5 kategori induk destinasi untuk filter Open Trip)
	req5 := httptest.NewRequest(http.MethodGet, "/api/v1/community/categories?module_type=destination", nil)
	w5 := httptest.NewRecorder()
	r.ServeHTTP(w5, req5)
	if w5.Code != http.StatusOK {
		t.Fatalf("Expected 200 on GET destination categories, got %d. Body: %s", w5.Code, w5.Body.String())
	}
	var resp5 common.ResponseStandar
	_ = json.Unmarshal(w5.Body.Bytes(), &resp5)
	d5 := resp5.Data.(map[string]interface{})
	if int(d5["total"].(float64)) != 5 {
		t.Fatalf("Expected 5 destination categories, got %v", d5["total"])
	}
	cats5 := d5["categories"].([]interface{})
	firstDestCat := cats5[0].(map[string]interface{})
	if firstDestCat["id"] != "cat-alam-geopark" || firstDestCat["name"] != "Alam & Geopark" {
		t.Fatalf("Unexpected first destination category: %#v", firstDestCat)
	}

	// 6. Deduplikasi dan eliminasi baris legacy cat_dst_* saat kluster kanonik cat-* tersedia (+ pertahankan kategori custom DB)
	deduped := sanitizeModuleCategories("destination", []models.MasterCategory{
		{ID: "cat_dst_alam", Name: "Alam & Geopark"},
		{ID: "cat_dst_bahari", Name: "Bahari & Pulau"},
		{ID: "cat-alam-geopark", Name: "Alam & Geopark"},
		{ID: "cat-custom-ekowisata", Name: "Ekowisata"},
		{ID: "cat-custom-dup", Name: "  ekowisata "},
	})
	if len(deduped) != 2 || deduped[0].ID != "cat-alam-geopark" || deduped[1].Name != "Ekowisata" {
		t.Fatalf("Unexpected sanitized destination categories: %#v", deduped)
	}
}

func TestPackingEndpointsFullFlow(t *testing.T) {
	r, _ := setupTestRouter()
	const tripID = "st-001"
	const hostID = "usr-002"
	const participantID = "usr-peserta-pack"
	const guestID = "usr-tamu-pack"

	boolPtr := func(b bool) *bool { return &b }

	// 0. Peserta bergabung ke st-001
	joinTripViaPayment(t, r, tripID, participantID, "Budi Santoso", "6281234567890")

	// 1. Non-Host PUT .../packing -> 403 Forbidden
	unauthPut, _ := json.Marshal(UpdatePackingListRequest{
		UserID: participantID,
		Items:  []PackingItemInput{{ItemName: "Jaket"}},
	})
	unauthReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing", bytes.NewReader(unauthPut))
	unauthReq.Header.Set("Content-Type", "application/json")
	unauthW := httptest.NewRecorder()
	r.ServeHTTP(unauthW, unauthReq)
	if unauthW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for non-host PUT packing, got %d", unauthW.Code)
	}

	// 2. Host PUT .../packing (2 Wajib + 1 Opsional) -> 200 OK
	hostPut, _ := json.Marshal(UpdatePackingListRequest{
		UserID: hostID,
		Items: []PackingItemInput{
			{ID: "pck-1", ItemName: "Sepatu Trekking Antiselip", CategoryID: "cat_pck_pakaian", Notes: "Jalur licin", IsRequired: boolPtr(true)},
			{ID: "pck-2", ItemName: "e-KTP Asli", Category: "Dokumen & Ibadah", Notes: "Registrasi Perda", IsRequired: boolPtr(true)},
			{ID: "pck-3", ItemName: "Kamera Mirrorless", Category: "Kategori Tidak Dikenal", Notes: "Opsional", IsRequired: boolPtr(false)},
		},
	})
	hostPutReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing", bytes.NewReader(hostPut))
	hostPutReq.Header.Set("Content-Type", "application/json")
	hostPutW := httptest.NewRecorder()
	r.ServeHTTP(hostPutW, hostPutReq)
	if hostPutW.Code != http.StatusOK {
		t.Fatalf("Expected 200 for Host PUT packing, got %d. Body: %s", hostPutW.Code, hostPutW.Body.String())
	}
	var hostPutResp common.ResponseStandar
	_ = json.Unmarshal(hostPutW.Body.Bytes(), &hostPutResp)
	itemsResp := hostPutResp.Data.(map[string]interface{})["items"].([]interface{})
	if len(itemsResp) != 3 {
		t.Fatalf("Expected 3 packing items, got %d", len(itemsResp))
	}
	if itemsResp[2].(map[string]interface{})["category"] != "Lainnya" {
		t.Fatalf("Expected unknown category fallback to Lainnya, got %v", itemsResp[2].(map[string]interface{})["category"])
	}

	// 3. Pengunjung (belum join) PUT .../packing/checks -> 403; Host -> 400
	guestChk, _ := json.Marshal(TogglePackingCheckRequest{UserID: guestID, ItemID: "pck-1", IsPacked: true})
	guestChkReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing/checks", bytes.NewReader(guestChk))
	guestChkReq.Header.Set("Content-Type", "application/json")
	guestChkW := httptest.NewRecorder()
	r.ServeHTTP(guestChkW, guestChkReq)
	if guestChkW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for guest toggle packing check, got %d", guestChkW.Code)
	}

	hostChk, _ := json.Marshal(TogglePackingCheckRequest{UserID: hostID, ItemID: "pck-1", IsPacked: true})
	hostChkReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing/checks", bytes.NewReader(hostChk))
	hostChkReq.Header.Set("Content-Type", "application/json")
	hostChkW := httptest.NewRecorder()
	r.ServeHTTP(hostChkW, hostChkReq)
	if hostChkW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for host toggle packing check, got %d", hostChkW.Code)
	}

	// 4. Peserta centang baru 1 dari 2 Wajib lalu coba konfirmasi -> 400 Bad Request
	chk1, _ := json.Marshal(TogglePackingCheckRequest{UserID: participantID, ItemID: "pck-1", IsPacked: true})
	chk1Req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing/checks", bytes.NewReader(chk1))
	chk1Req.Header.Set("Content-Type", "application/json")
	chk1W := httptest.NewRecorder()
	r.ServeHTTP(chk1W, chk1Req)
	if chk1W.Code != http.StatusOK {
		t.Fatalf("Expected 200 on check pck-1, got %d. Body: %s", chk1W.Code, chk1W.Body.String())
	}

	confBody, _ := json.Marshal(ConfirmPackingRequest{UserID: participantID, FullName: "Budi Santoso"})
	confFailReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/packing/confirm", bytes.NewReader(confBody))
	confFailReq.Header.Set("Content-Type", "application/json")
	confFailW := httptest.NewRecorder()
	r.ServeHTTP(confFailW, confFailReq)
	if confFailW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 when confirming with incomplete required items, got %d", confFailW.Code)
	}

	// 5. Peserta centang item Wajib ke-2 -> konfirmasi sukses (CONFIRMED)
	chk2, _ := json.Marshal(TogglePackingCheckRequest{UserID: participantID, ItemID: "pck-2", IsPacked: true})
	chk2Req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing/checks", bytes.NewReader(chk2))
	chk2Req.Header.Set("Content-Type", "application/json")
	chk2W := httptest.NewRecorder()
	r.ServeHTTP(chk2W, chk2Req)
	if chk2W.Code != http.StatusOK {
		t.Fatalf("Expected 200 on check pck-2, got %d", chk2W.Code)
	}

	confOkReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/packing/confirm", bytes.NewReader(confBody))
	confOkReq.Header.Set("Content-Type", "application/json")
	confOkW := httptest.NewRecorder()
	r.ServeHTTP(confOkW, confOkReq)
	if confOkW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on packing confirm, got %d. Body: %s", confOkW.Code, confOkW.Body.String())
	}
	var confOkResp common.ResponseStandar
	_ = json.Unmarshal(confOkW.Body.Bytes(), &confOkResp)
	myConf := confOkResp.Data.(map[string]interface{})["my_confirmation"].(map[string]interface{})
	if myConf["status"] != PackingConfirmStatusConfirmed || myConf["confirmed_at"] == nil {
		t.Fatalf("Expected CONFIRMED with confirmed_at, got %#v", myConf)
	}

	// 6. Host GET .../packing -> melihat participant_summaries (Budi CONFIRMED 2/2)
	hostGetReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID+"/packing?user_id="+hostID, nil)
	hostGetW := httptest.NewRecorder()
	r.ServeHTTP(hostGetW, hostGetReq)
	if hostGetW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on Host GET packing, got %d", hostGetW.Code)
	}
	var hostGetResp common.ResponseStandar
	_ = json.Unmarshal(hostGetW.Body.Bytes(), &hostGetResp)
	summaries := hostGetResp.Data.(map[string]interface{})["participant_summaries"].([]interface{})
	if len(summaries) != 1 || summaries[0].(map[string]interface{})["status"] != PackingConfirmStatusConfirmed {
		t.Fatalf("Expected 1 CONFIRMED participant summary, got %#v", summaries)
	}

	// 7. Host menambah 1 item Wajib baru (pck-4) sambil mempertahankan pck-1 & pck-2
	//    -> centang lama peserta HARUS tetap ada, dan status konfirmasi berubah jadi NEEDS_RECONFIRM!
	hostAddReqBody, _ := json.Marshal(UpdatePackingListRequest{
		UserID: hostID,
		Items: []PackingItemInput{
			{ID: "pck-1", ItemName: "Sepatu Trekking Antiselip", CategoryID: "cat_pck_pakaian", IsRequired: boolPtr(true)},
			{ID: "pck-2", ItemName: "e-KTP Asli", CategoryID: "cat_pck_dokumen", IsRequired: boolPtr(true)},
			{ID: "pck-4", ItemName: "Jas Hujan Ponco", CategoryID: "cat_pck_pakaian", Notes: "Prediksi hujan BMKG", IsRequired: boolPtr(true)},
		},
	})
	hostAddReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing", bytes.NewReader(hostAddReqBody))
	hostAddReq.Header.Set("Content-Type", "application/json")
	hostAddW := httptest.NewRecorder()
	r.ServeHTTP(hostAddW, hostAddReq)
	if hostAddW.Code != http.StatusOK {
		t.Fatalf("Expected 200 when Host adds new required item, got %d. Body: %s", hostAddW.Code, hostAddW.Body.String())
	}

	partGetReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID+"/packing?user_id="+participantID, nil)
	partGetW := httptest.NewRecorder()
	r.ServeHTTP(partGetW, partGetReq)
	var partGetResp common.ResponseStandar
	_ = json.Unmarshal(partGetW.Body.Bytes(), &partGetResp)
	partData := partGetResp.Data.(map[string]interface{})
	if _, hasSummaries := partData["participant_summaries"]; hasSummaries {
		t.Fatalf("Participant should not receive participant_summaries")
	}
	myChecksAfter := partData["my_checks"].([]interface{})
	if len(myChecksAfter) != 2 {
		t.Fatalf("Expected 2 preserved checks on old items, got %d", len(myChecksAfter))
	}
	myConfAfter := partData["my_confirmation"].(map[string]interface{})
	if myConfAfter["status"] != PackingConfirmStatusNeedsReconf {
		t.Fatalf("Expected status NEEDS_RECONFIRM after Host added new required item, got %v", myConfAfter["status"])
	}
}

func TestReadinessNoPKCollisionAcrossTrips(t *testing.T) {
	r, _ := setupTestRouter()

	// Buat Trip A dan Trip B
	createTrip := func(title, hostID string) string {
		t.Helper()
		b, _ := json.Marshal(CreateSharedTripRequest{
			UserID:           hostID,
			Title:            title,
			DestinationRoute: "Lembah Harau",
			AvailableSeats:   4,
			CostPerPerson:    100000,
			ContactWA:        "6281234567890",
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(b))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("Expected 201 create trip, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		return resp.Data.(map[string]interface{})["trip"].(map[string]interface{})["id"].(string)
	}

	tripA := createTrip("Trip A Harau", "usr-host-A")
	tripB := createTrip("Trip B Harau", "usr-host-B")

	putSameID := func(tripID, hostID string) string {
		t.Helper()
		b, _ := json.Marshal(UpdateReadinessRequest{
			UserID: hostID,
			Items: []ReadinessItemInput{
				{ID: "ready_1", Title: "Armada Hiace", Category: "Transportasi"},
			},
		})
		req := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(b))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 on PUT readiness, got %d. Body: %s", w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		items := resp.Data.(map[string]interface{})["readiness"].([]interface{})
		return items[0].(map[string]interface{})["id"].(string)
	}

	idA := putSameID(tripA, "usr-host-A")
	idB := putSameID(tripB, "usr-host-B")
	if idA == idB {
		t.Fatalf("Expected distinct readiness IDs across trips to prevent PK collision, both got %q", idA)
	}
}

func TestReadinessBearerTokenConsistency(t *testing.T) {
	r, _ := setupTestRouter()
	const tripID = "st-001" // Host = "usr-002"

	// 1. Spoofing: Bearer milik peserta, body user_id milik Host -> 403 Forbidden
	pesertaToken, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-peserta",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	spoofBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-002",
		Items:  []ReadinessItemInput{{Title: "Coba Spoof", Category: "Logistik"}},
	})
	spoofReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(spoofBody))
	spoofReq.Header.Set("Content-Type", "application/json")
	spoofReq.Header.Set("Authorization", "Bearer "+pesertaToken)
	spoofW := httptest.NewRecorder()
	r.ServeHTTP(spoofW, spoofReq)
	if spoofW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 when Bearer user mismatches body user_id, got %d. Body: %s", spoofW.Code, spoofW.Body.String())
	}

	// 2. Bearer Host valid, body user_id kosong -> auto-extract dari Bearer -> 200 OK
	hostToken, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-002",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	validBody, _ := json.Marshal(UpdateReadinessRequest{
		Items: []ReadinessItemInput{{Title: "Cek Armada via Bearer", Category: "Transportasi", IsDone: true}},
	})
	validReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(validBody))
	validReq.Header.Set("Content-Type", "application/json")
	validReq.Header.Set("Authorization", "Bearer "+hostToken)
	validW := httptest.NewRecorder()
	r.ServeHTTP(validW, validReq)
	if validW.Code != http.StatusOK {
		t.Fatalf("Expected 200 when valid Host Bearer is provided, got %d. Body: %s", validW.Code, validW.Body.String())
	}
}

func TestRepositoryCommunityCategoriesCRUD(t *testing.T) {
	repo := NewRepository()

	// 1. ListAllCategoriesByModule("trip_readiness") -> 5 default aktif
	allRdy, err := repo.ListAllCategoriesByModule("trip_readiness")
	if err != nil || len(allRdy) != 5 {
		t.Fatalf("Expected 5 default trip_readiness categories, got len=%d err=%v", len(allRdy), err)
	}

	// 2. CreateMasterCategory -> berhasil, duplikat nama/slug -> ErrCategoryDuplicate
	created, err := repo.CreateMasterCategory(models.MasterCategory{
		ID:          "cat_pck_snorkeling",
		Slug:        "perlengkapan-snorkeling",
		Name:        "Perlengkapan Snorkeling",
		ModuleType:  "trip_packing",
		Description: "Masker, fin, dan drybag",
		ColorHex:    "#0284C7",
		SortOrder:   6,
		IsActive:    true,
	})
	if err != nil || created.ID != "cat_pck_snorkeling" {
		t.Fatalf("Expected CreateMasterCategory success, got %#v err=%v", created, err)
	}

	if _, dupErr := repo.CreateMasterCategory(models.MasterCategory{
		ID:         "cat_pck_snorkeling_2",
		Slug:       "snorkeling-2",
		Name:       "Perlengkapan Snorkeling",
		ModuleType: "trip_packing",
		IsActive:   true,
	}); !errors.Is(dupErr, ErrCategoryDuplicate) {
		t.Fatalf("Expected ErrCategoryDuplicate on duplicate name, got %v", dupErr)
	}

	// 3. SoftDeleteMasterCategory -> hilang dari ListCategoriesByModule (publik), tetap ada di ListAllCategoriesByModule (Admin)
	deleted, err := repo.SoftDeleteMasterCategory("cat_pck_snorkeling")
	if err != nil || deleted.IsActive {
		t.Fatalf("Expected soft-delete is_active=false, got %#v err=%v", deleted, err)
	}
	pubList, _ := repo.ListCategoriesByModule("trip_packing")
	for _, c := range pubList {
		if c.ID == "cat_pck_snorkeling" {
			t.Fatalf("Soft-deleted category should not appear in public ListCategoriesByModule")
		}
	}
	admList, _ := repo.ListAllCategoriesByModule("trip_packing")
	foundInAdmin := false
	for _, c := range admList {
		if c.ID == "cat_pck_snorkeling" && !c.IsActive {
			foundInAdmin = true
		}
	}
	if !foundInAdmin {
		t.Fatalf("Soft-deleted category should still appear in ListAllCategoriesByModule")
	}

	// 4. UpdateMasterCategory -> aktifkan kembali & ubah nama; ubah kategori milik BE-1 -> ErrCategoryForbiddenModule
	trueVal := true
	updated, err := repo.UpdateMasterCategory("cat_pck_snorkeling", UpdateCommunityCategoryRequest{
		Name:     "Alat Snorkeling",
		IsActive: &trueVal,
	})
	if err != nil || updated.Name != "Alat Snorkeling" || !updated.IsActive {
		t.Fatalf("Expected reactivated & renamed category, got %#v err=%v", updated, err)
	}

	if _, forbErr := repo.UpdateMasterCategory("cat-alam-geopark", UpdateCommunityCategoryRequest{
		Name: "Hack BE1",
	}); !errors.Is(forbErr, ErrCategoryForbiddenModule) {
		t.Fatalf("Expected ErrCategoryForbiddenModule when modifying BE-1 destination category, got %v", forbErr)
	}

	// 5. Jika seluruh kategori dalam 1 modul di-soft-delete -> ListCategoriesByModule harus return [] (bukan fallback default)
	allRdyNow, _ := repo.ListAllCategoriesByModule("trip_readiness")
	for _, c := range allRdyNow {
		if _, err := repo.SoftDeleteMasterCategory(c.ID); err != nil {
			t.Fatalf("Failed to soft-delete %s: %v", c.ID, err)
		}
	}
	pubRdyAfterAllOff, _ := repo.ListCategoriesByModule("trip_readiness")
	if len(pubRdyAfterAllOff) != 0 {
		t.Fatalf("Expected 0 public categories when all are soft-deleted, got %d", len(pubRdyAfterAllOff))
	}
}

func TestServiceCommunityCategoriesValidation(t *testing.T) {
	svc := NewService(NewRepository())

	// 1. Tolak module_type milik BE-1 ("destination")
	if _, err := svc.CreateCommunityCategory(CreateCommunityCategoryRequest{
		ModuleType: "destination",
		Name:       "Kategori Ilegal",
	}); !errors.Is(err, ErrInvalidCategoryModuleType) {
		t.Fatalf("Expected ErrInvalidCategoryModuleType for destination, got %v", err)
	}

	// 2. Tolak nama kosong / whitespace
	if _, err := svc.CreateCommunityCategory(CreateCommunityCategoryRequest{
		ModuleType: "trip_packing",
		Name:       "   ",
	}); !errors.Is(err, ErrCategoryNameRequired) {
		t.Fatalf("Expected ErrCategoryNameRequired for empty name, got %v", err)
	}

	// 3. Auto-slug kebab-case jika slug kosong
	created, err := svc.CreateCommunityCategory(CreateCommunityCategoryRequest{
		ModuleType: "trip_packing",
		Name:       "Perlengkapan Hujan & P3K",
	})
	if err != nil {
		t.Fatalf("Expected valid CreateCommunityCategory, got %v", err)
	}
	if created.Slug != "perlengkapan-hujan-p3k" {
		t.Fatalf("Expected auto slug 'perlengkapan-hujan-p3k', got %q", created.Slug)
	}

	// 4. ListAdminCategories("") mengembalikan seluruh kategori BE-2 (trip_readiness + trip_packing)
	all, err := svc.ListAdminCategories("")
	if err != nil || len(all) < 11 {
		t.Fatalf("Expected >= 11 combined BE-2 categories, got len=%d err=%v", len(all), err)
	}
}

func TestAdminCommunityCategoriesEndpoints(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Tanpa token -> 401 Unauthorized
	noAuthReq := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/categories", nil)
	noAuthW := httptest.NewRecorder()
	r.ServeHTTP(noAuthW, noAuthReq)
	if noAuthW.Code != http.StatusUnauthorized {
		t.Fatalf("Expected 401 without token, got %d", noAuthW.Code)
	}

	// 2. Role tourist -> 403 Forbidden
	touristReq := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/categories", nil)
	touristReq.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	touristW := httptest.NewRecorder()
	r.ServeHTTP(touristW, touristReq)
	if touristW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for tourist role, got %d", touristW.Code)
	}

	// 3. POST dengan module_type BE-1 ("destination") -> 400 Bad Request
	badModBody, _ := json.Marshal(CreateCommunityCategoryRequest{
		ModuleType: "destination",
		Name:       "Destinasi Baru",
	})
	badModReq := httptest.NewRequest(http.MethodPost, "/api/v1/admin/community/categories", bytes.NewReader(badModBody))
	badModReq.Header.Set("Content-Type", "application/json")
	badModReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	badModW := httptest.NewRecorder()
	r.ServeHTTP(badModW, badModReq)
	if badModW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 for non-BE2 module_type, got %d. Body: %s", badModW.Code, badModW.Body.String())
	}

	// 4. POST valid trip_packing oleh Admin Dispar -> 201 Created
	createBody, _ := json.Marshal(CreateCommunityCategoryRequest{
		ModuleType:  "trip_packing",
		Name:        "Perlengkapan Snorkeling",
		Description: "Masker, snorkel, dan fin",
		ColorHex:    "#0284C7",
		SortOrder:   6,
	})
	createReq := httptest.NewRequest(http.MethodPost, "/api/v1/admin/community/categories", bytes.NewReader(createBody))
	createReq.Header.Set("Content-Type", "application/json")
	createReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	createW := httptest.NewRecorder()
	r.ServeHTTP(createW, createReq)
	if createW.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created, got %d. Body: %s", createW.Code, createW.Body.String())
	}
	var createResp common.ResponseStandar
	_ = json.Unmarshal(createW.Body.Bytes(), &createResp)
	createdID := createResp.Data.(map[string]interface{})["category"].(map[string]interface{})["id"].(string)

	// 5. POST duplikat nama -> 409 Conflict
	dupReq := httptest.NewRequest(http.MethodPost, "/api/v1/admin/community/categories", bytes.NewReader(createBody))
	dupReq.Header.Set("Content-Type", "application/json")
	dupReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	dupW := httptest.NewRecorder()
	r.ServeHTTP(dupW, dupReq)
	if dupW.Code != http.StatusConflict {
		t.Fatalf("Expected 409 Conflict on duplicate name, got %d. Body: %s", dupW.Code, dupW.Body.String())
	}

	// 6. PUT oleh Pokdarwis -> 200 OK
	updBody, _ := json.Marshal(UpdateCommunityCategoryRequest{
		Name: "Peralatan Snorkeling & Diving",
	})
	updReq := httptest.NewRequest(http.MethodPut, "/api/v1/admin/community/categories/"+createdID, bytes.NewReader(updBody))
	updReq.Header.Set("Content-Type", "application/json")
	updReq.Header.Set("Authorization", "Bearer "+middleware.TokenPokdarwis)
	updW := httptest.NewRecorder()
	r.ServeHTTP(updW, updReq)
	if updW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on PUT category by pokdarwis, got %d. Body: %s", updW.Code, updW.Body.String())
	}

	// 7. PUT kategori milik BE-1 -> 403 Forbidden
	be1UpdReq := httptest.NewRequest(http.MethodPut, "/api/v1/admin/community/categories/cat-alam-geopark", bytes.NewReader(updBody))
	be1UpdReq.Header.Set("Content-Type", "application/json")
	be1UpdReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	be1UpdW := httptest.NewRecorder()
	r.ServeHTTP(be1UpdW, be1UpdReq)
	if be1UpdW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Forbidden when editing BE-1 category, got %d. Body: %s", be1UpdW.Code, be1UpdW.Body.String())
	}

	// 8. DELETE (soft-delete) -> 200, hilang dari GET publik, tetap ada di GET admin
	delReq := httptest.NewRequest(http.MethodDelete, "/api/v1/admin/community/categories/"+createdID, nil)
	delReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	delW := httptest.NewRecorder()
	r.ServeHTTP(delW, delReq)
	if delW.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on DELETE category, got %d. Body: %s", delW.Code, delW.Body.String())
	}

	pubReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/categories?module_type=trip_packing", nil)
	pubW := httptest.NewRecorder()
	r.ServeHTTP(pubW, pubReq)
	var pubResp common.ResponseStandar
	_ = json.Unmarshal(pubW.Body.Bytes(), &pubResp)
	if int(pubResp.Data.(map[string]interface{})["total"].(float64)) != 5 {
		t.Fatalf("Expected 5 active public trip_packing categories after soft-delete, got %v", pubResp.Data.(map[string]interface{})["total"])
	}

	admGetReq := httptest.NewRequest(http.MethodGet, "/api/v1/admin/community/categories?module_type=trip_packing", nil)
	admGetReq.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	admGetW := httptest.NewRecorder()
	r.ServeHTTP(admGetW, admGetReq)
	var admGetResp common.ResponseStandar
	_ = json.Unmarshal(admGetW.Body.Bytes(), &admGetResp)
	if int(admGetResp.Data.(map[string]interface{})["total"].(float64)) != 6 {
		t.Fatalf("Expected 6 total (active+inactive) admin trip_packing categories, got %v", admGetResp.Data.(map[string]interface{})["total"])
	}
}

func TestOpenTripJoinHardening_DetailsAndAntiIDOR(t *testing.T) {
	r, _ := setupTestRouter()

	seats1 := 1
	body1, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           "usr-join-p1",
		FullName:         "Rina Peserta",
		PhoneNumber:      "08127770001",
		EmergencyContact: "08119999888",
		SpecialNotes:     "Alergi udang",
		Seats:            &seats1,
		PaymentMethod:    PaymentMethodQRIS,
	})
	req1 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body1))
	req1.Header.Set("Content-Type", "application/json")
	w1 := httptest.NewRecorder()
	r.ServeHTTP(w1, req1)
	if w1.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on first checkout, got %d: %s", w1.Code, w1.Body.String())
	}
	var resp1 common.ResponseStandar
	_ = json.Unmarshal(w1.Body.Bytes(), &resp1)
	pay1 := resp1.Data.(map[string]interface{})["payment"].(map[string]interface{})
	firstID := pay1["id"].(string)

	// Re-checkout sebelum confirm harus reuse payment ID yang sama dan perbarui seats/method/notes
	seats2 := 2
	body2, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           "usr-join-p1",
		FullName:         "Rina Peserta",
		PhoneNumber:      "08127770001",
		EmergencyContact: "08119999888",
		SpecialNotes:     "Alergi udang",
		Seats:            &seats2,
		PaymentMethod:    PaymentMethodVirtualAccount,
	})
	req2 := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(body2))
	req2.Header.Set("Content-Type", "application/json")
	w2 := httptest.NewRecorder()
	r.ServeHTTP(w2, req2)
	if w2.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on re-checkout, got %d: %s", w2.Code, w2.Body.String())
	}
	var resp2 common.ResponseStandar
	_ = json.Unmarshal(w2.Body.Bytes(), &resp2)
	pay2 := resp2.Data.(map[string]interface{})["payment"].(map[string]interface{})
	if pay2["id"].(string) != firstID {
		t.Fatalf("Expected pending payment reused (%s), got %s", firstID, pay2["id"])
	}

	// Confirm payment
	cBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-join-p1"})
	cReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+firstID+"/confirm", bytes.NewReader(cBody))
	cReq.Header.Set("Content-Type", "application/json")
	cW := httptest.NewRecorder()
	r.ServeHTTP(cW, cReq)
	if cW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on confirm, got %d: %s", cW.Code, cW.Body.String())
	}

	// 0. Checkout tanpa emergency_contact -> ditolak 400
	noEmBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:        "usr-no-em",
		FullName:      "Tanpa Darurat",
		Seats:         intPtr(1),
		PaymentMethod: PaymentMethodQRIS,
	})
	noEmReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(noEmBody))
	noEmReq.Header.Set("Content-Type", "application/json")
	noEmW := httptest.NewRecorder()
	r.ServeHTTP(noEmW, noEmReq)
	if noEmW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 when emergency_contact is missing, got %d: %s", noEmW.Code, noEmW.Body.String())
	}

	// GET detail trip oleh publik/anonim: PII & QR ticket code peserta HARUS di-mask
	dAnonReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001", nil)
	dAnonW := httptest.NewRecorder()
	r.ServeHTTP(dAnonW, dAnonReq)
	if dAnonW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on anonymous GET detail, got %d", dAnonW.Code)
	}
	var dAnonResp common.ResponseStandar
	_ = json.Unmarshal(dAnonW.Body.Bytes(), &dAnonResp)
	anonParts := dAnonResp.Data.(map[string]interface{})["participants"].([]interface{})
	for _, raw := range anonParts {
		m := raw.(map[string]interface{})
		if m["user_id"] == "usr-join-p1" {
			if m["emergency_contact"] != nil || m["special_notes"] != nil || m["booking_code"] != nil || m["qr_ticket_code"] != nil || m["phone_number"] != "" {
				t.Fatalf("Expected participant PII masked for anonymous viewer, got: %+v", m)
			}
		}
	}

	// GET detail trip oleh Host (usr-002): harus menyertakan detail peserta & kontak darurat asli
	dReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001?user_id=usr-002", nil)
	dW := httptest.NewRecorder()
	r.ServeHTTP(dW, dReq)
	if dW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on Host GET detail, got %d", dW.Code)
	}
	var dResp common.ResponseStandar
	_ = json.Unmarshal(dW.Body.Bytes(), &dResp)
	parts := dResp.Data.(map[string]interface{})["participants"].([]interface{})
	var foundPart map[string]interface{}
	for _, raw := range parts {
		m := raw.(map[string]interface{})
		if m["user_id"] == "usr-join-p1" {
			foundPart = m
			break
		}
	}
	if foundPart == nil {
		t.Fatalf("Expected usr-join-p1 in participants, got %+v", parts)
	}
	if int(foundPart["seat_count"].(float64)) != 2 ||
		foundPart["payment_method"] != PaymentMethodVirtualAccount ||
		foundPart["emergency_contact"] != "08119999888" ||
		foundPart["special_notes"] != "Alergi udang" ||
		foundPart["booking_code"] == "" ||
		foundPart["total_paid"].(float64) <= 0 {
		t.Fatalf("Unexpected enriched participant payload: %+v", foundPart)
	}

	// Anti-IDOR pada Redeem & Refund & ListOpenTripPayments
	attackerTok, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":     "usr-attacker",
		"user_id": "usr-attacker",
		"role":    "tourist",
		"exp":     time.Now().Add(time.Hour).Unix(),
	}, "")
	if err != nil {
		t.Fatalf("SignHMACToken failed: %v", err)
	}

	redeemSpoofBody, _ := json.Marshal(RedeemOpenTripEscrowRequest{
		UserID:       "usr-002",
		QRTicketCode: "WISGO-QR-FAKE",
	})
	redeemReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+firstID+"/redeem", bytes.NewReader(redeemSpoofBody))
	redeemReq.Header.Set("Content-Type", "application/json")
	redeemReq.Header.Set("Authorization", "Bearer "+attackerTok)
	redeemW := httptest.NewRecorder()
	r.ServeHTTP(redeemW, redeemReq)
	if redeemW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Anti-IDOR on redeem, got %d: %s", redeemW.Code, redeemW.Body.String())
	}

	refundSpoofBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: "usr-join-p1"})
	refundReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+firstID+"/refund", bytes.NewReader(refundSpoofBody))
	refundReq.Header.Set("Content-Type", "application/json")
	refundReq.Header.Set("Authorization", "Bearer "+attackerTok)
	refundW := httptest.NewRecorder()
	r.ServeHTTP(refundW, refundReq)
	if refundW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Anti-IDOR on refund, got %d: %s", refundW.Code, refundW.Body.String())
	}

	listSpoofReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/payments?user_id=usr-join-p1", nil)
	listSpoofReq.Header.Set("Authorization", "Bearer "+attackerTok)
	listSpoofW := httptest.NewRecorder()
	r.ServeHTTP(listSpoofW, listSpoofReq)
	if listSpoofW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Anti-IDOR on list payments, got %d: %s", listSpoofW.Code, listSpoofW.Body.String())
	}

	// Anonim GET /payments tanpa user_id & tanpa token tidak boleh membocorkan payment peserta -> 403
	listAnonReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001/payments", nil)
	listAnonW := httptest.NewRecorder()
	r.ServeHTTP(listAnonW, listAnonReq)
	if listAnonW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 for anonymous list payments, got %d: %s", listAnonW.Code, listAnonW.Body.String())
	}

	// Anti-IDOR pada GET /shared-trips?user_id=korban dengan token attacker -> 403
	feedSpoofReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips?user_id=usr-join-p1", nil)
	feedSpoofReq.Header.Set("Authorization", "Bearer "+attackerTok)
	feedSpoofW := httptest.NewRecorder()
	r.ServeHTTP(feedSpoofW, feedSpoofReq)
	if feedSpoofW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Anti-IDOR on shared-trips feed query, got %d: %s", feedSpoofW.Code, feedSpoofW.Body.String())
	}

	// Anti-IDOR pada POST /confirm-host-arrival dengan token attacker -> 403
	arrSpoofBody, _ := json.Marshal(ConfirmHostArrivalRequest{UserID: "usr-join-p1"})
	arrSpoofReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/confirm-host-arrival", bytes.NewReader(arrSpoofBody))
	arrSpoofReq.Header.Set("Content-Type", "application/json")
	arrSpoofReq.Header.Set("Authorization", "Bearer "+attackerTok)
	arrSpoofW := httptest.NewRecorder()
	r.ServeHTTP(arrSpoofW, arrSpoofReq)
	if arrSpoofW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Anti-IDOR on confirm-host-arrival, got %d: %s", arrSpoofW.Code, arrSpoofW.Body.String())
	}
}

func TestTripGoCardHardening_KYCLicenseReadinessSyncAndOrganizerReviews(t *testing.T) {
	r, h := setupTestRouter()

	// 1. Buat trip baru oleh Host + data KYC (nomor lisensi + foto KTP rahasia)
	createBody, _ := json.Marshal(CreateSharedTripRequest{
		UserID:            "usr-host-hardening",
		Title:             "Trip Eksplorasi Ngarai Sianok",
		DestinationRoute:  "Padang -> Bukittinggi -> Ngarai Sianok",
		AvailableSeats:    4,
		CostPerPerson:     150000,
		ContactWA:         "6281377778888",
		HostName:          "Uda Riko Guide",
		HostSocialMedia:   "@udariko.trip",
		HostExperience:    "4 Tahun memandu wisata alam",
		HostLicenseNumber: "HPI-SUMBAR-2026-099",
		KTPPhotoURL:       "/private-kyc/secret-ktp.jpg",
		LicensePhotoURL:   "/private-kyc/secret-license.jpg",
	})
	createReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(createBody))
	createReq.Header.Set("Content-Type", "application/json")
	createW := httptest.NewRecorder()
	r.ServeHTTP(createW, createReq)
	if createW.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on create trip, got %d: %s", createW.Code, createW.Body.String())
	}
	var createResp common.ResponseStandar
	_ = json.Unmarshal(createW.Body.Bytes(), &createResp)
	createdTrip := createResp.Data.(map[string]interface{})["trip"].(map[string]interface{})
	tripID := createdTrip["id"].(string)

	// Approve trip oleh Admin agar bisa diikuti peserta
	if _, _, err := h.service.VerifyOpenTrip(tripID, VerifyOpenTripRequest{
		Action:  "approve",
		AdminID: "adm-001",
	}); err != nil {
		t.Fatalf("VerifyOpenTrip approve failed: %v", err)
	}

	// 2. Verifikasi feed publik mengembalikan host_license_number & TIDAK membocorkan foto KTP/lisensi
	feedReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips", nil)
	feedW := httptest.NewRecorder()
	r.ServeHTTP(feedW, feedReq)
	if feedW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on feed, got %d: %s", feedW.Code, feedW.Body.String())
	}
	if strings.Contains(feedW.Body.String(), "secret-ktp.jpg") || strings.Contains(feedW.Body.String(), "secret-license.jpg") {
		t.Fatalf("PII leak detected in public shared-trips feed!")
	}
	var feedResp common.ResponseStandar
	_ = json.Unmarshal(feedW.Body.Bytes(), &feedResp)
	feedTrips := feedResp.Data.(map[string]interface{})["trips"].([]interface{})
	var foundFeedTrip map[string]interface{}
	for _, raw := range feedTrips {
		m := raw.(map[string]interface{})
		if m["id"] == tripID {
			foundFeedTrip = m
			break
		}
	}
	if foundFeedTrip == nil {
		t.Fatalf("Created trip %s not found in feed", tripID)
	}
	if foundFeedTrip["host_license_number"] != "HPI-SUMBAR-2026-099" {
		t.Fatalf("Expected host_license_number HPI-SUMBAR-2026-099, got %v", foundFeedTrip["host_license_number"])
	}

	// 3. Peserta bergabung via payment (ESCROW_LOCKED)
	seats := 1
	payBody, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           "usr-p-hardening",
		FullName:         "Siti Rahma",
		PhoneNumber:      "6281299990000",
		EmergencyContact: "Ibu Ani (081288887777)",
		Seats:            &seats,
		PaymentMethod:    PaymentMethodQRIS,
	})
	payReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments", bytes.NewReader(payBody))
	payReq.Header.Set("Content-Type", "application/json")
	payW := httptest.NewRecorder()
	r.ServeHTTP(payW, payReq)
	if payW.Code != http.StatusCreated {
		t.Fatalf("Expected 201 create payment, got %d: %s", payW.Code, payW.Body.String())
	}
	var payResp common.ResponseStandar
	_ = json.Unmarshal(payW.Body.Bytes(), &payResp)
	payObj := payResp.Data.(map[string]interface{})["payment"].(map[string]interface{})
	payID := payObj["id"].(string)

	confBody, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-p-hardening"})
	confReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments/"+payID+"/confirm", bytes.NewReader(confBody))
	confReq.Header.Set("Content-Type", "application/json")
	confW := httptest.NewRecorder()
	r.ServeHTTP(confW, confReq)
	if confW.Code != http.StatusOK {
		t.Fatalf("Expected 200 confirm payment, got %d: %s", confW.Code, confW.Body.String())
	}
	var confResp common.ResponseStandar
	_ = json.Unmarshal(confW.Body.Bytes(), &confResp)
	qrCode := confResp.Data.(map[string]interface{})["payment"].(map[string]interface{})["qr_ticket_code"].(string)

	// 4. Fase 2: Host isi rundown, readiness (1/2 done), packing (2 item wajib), peserta centang 2/2 & konfirmasi
	rdBody, _ := json.Marshal(UpdateRundownRequest{
		UserID: "usr-host-hardening",
		Rundown: []RundownItemInput{
			{Time: "07:00", Activity: "Kumpul di Titik Kumpul", Location: "Padang"},
		},
	})
	rdReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/rundown", bytes.NewReader(rdBody))
	rdReq.Header.Set("Content-Type", "application/json")
	rdW := httptest.NewRecorder()
	r.ServeHTTP(rdW, rdReq)
	if rdW.Code != http.StatusOK {
		t.Fatalf("Expected 200 rundown update, got %d: %s", rdW.Code, rdW.Body.String())
	}

	rdyBody, _ := json.Marshal(UpdateReadinessRequest{
		UserID: "usr-host-hardening",
		Items: []ReadinessItemInput{
			{Title: "Cek Armada Hiace", Category: "Transportasi", IsDone: true},
			{Title: "Koordinasi Pokdarwis", Category: "Perizinan", IsDone: false},
		},
	})
	rdyReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/readiness", bytes.NewReader(rdyBody))
	rdyReq.Header.Set("Content-Type", "application/json")
	rdyW := httptest.NewRecorder()
	r.ServeHTTP(rdyW, rdyReq)
	if rdyW.Code != http.StatusOK {
		t.Fatalf("Expected 200 readiness update, got %d: %s", rdyW.Code, rdyW.Body.String())
	}

	reqTrue := true
	pckBody, _ := json.Marshal(UpdatePackingListRequest{
		UserID: "usr-host-hardening",
		Items: []PackingItemInput{
			{ID: "pck-1", ItemName: "Jaket Hangat", Category: "Pakaian & Alas Kaki", IsRequired: &reqTrue},
			{ID: "pck-2", ItemName: "e-KTP", Category: "Dokumen & Ibadah", IsRequired: &reqTrue},
		},
	})
	pckReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing", bytes.NewReader(pckBody))
	pckReq.Header.Set("Content-Type", "application/json")
	pckW := httptest.NewRecorder()
	r.ServeHTTP(pckW, pckReq)
	if pckW.Code != http.StatusOK {
		t.Fatalf("Expected 200 packing update, got %d: %s", pckW.Code, pckW.Body.String())
	}
	var pckResp common.ResponseStandar
	_ = json.Unmarshal(pckW.Body.Bytes(), &pckResp)
	savedPackingItems := pckResp.Data.(map[string]interface{})["items"].([]interface{})
	for _, rawItem := range savedPackingItems {
		itemID := rawItem.(map[string]interface{})["id"].(string)
		chkBody, _ := json.Marshal(TogglePackingCheckRequest{
			UserID:   "usr-p-hardening",
			ItemID:   itemID,
			IsPacked: true,
		})
		chkReq := httptest.NewRequest(http.MethodPut, "/api/v1/community/shared-trips/"+tripID+"/packing/checks", bytes.NewReader(chkBody))
		chkReq.Header.Set("Content-Type", "application/json")
		chkW := httptest.NewRecorder()
		r.ServeHTTP(chkW, chkReq)
		if chkW.Code != http.StatusOK {
			t.Fatalf("Expected 200 toggle packing check, got %d: %s", chkW.Code, chkW.Body.String())
		}
	}

	pckConfBody, _ := json.Marshal(ConfirmPackingRequest{
		UserID:   "usr-p-hardening",
		FullName: "Siti Rahma",
	})
	pckConfReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/packing/confirm", bytes.NewReader(pckConfBody))
	pckConfReq.Header.Set("Content-Type", "application/json")
	pckConfW := httptest.NewRecorder()
	r.ServeHTTP(pckConfW, pckConfReq)
	if pckConfW.Code != http.StatusOK {
		t.Fatalf("Expected 200 confirm packing, got %d: %s", pckConfW.Code, pckConfW.Body.String())
	}

	// Cek GET /shared-trips/:id mengembalikan agregasi readiness/packing/is_finalized peserta secara live
	detReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/"+tripID, nil)
	detW := httptest.NewRecorder()
	r.ServeHTTP(detW, detReq)
	if detW.Code != http.StatusOK {
		t.Fatalf("Expected 200 detail, got %d: %s", detW.Code, detW.Body.String())
	}
	var detResp common.ResponseStandar
	_ = json.Unmarshal(detW.Body.Bytes(), &detResp)
	detData := detResp.Data.(map[string]interface{})
	detTrip := detData["trip"].(map[string]interface{})
	if int(detTrip["participant_count"].(float64)) != 1 {
		t.Fatalf("Expected participant_count=1, got %v", detTrip["participant_count"])
	}
	detParts := detData["participants"].([]interface{})
	if len(detParts) != 1 {
		t.Fatalf("Expected 1 participant in detail, got %d", len(detParts))
	}
	p0 := detParts[0].(map[string]interface{})
	if p0["is_schedule_ready"] != true ||
		int(p0["readiness_done"].(float64)) != 1 ||
		int(p0["readiness_total"].(float64)) != 2 ||
		int(p0["packing_done"].(float64)) != 2 ||
		int(p0["packing_total"].(float64)) != 2 ||
		p0["is_finalized"] != true {
		t.Fatalf("Unexpected participant readiness/packing summary: %+v", p0)
	}

	// Cek GET /shared-trips?user_id=... menyertakan finalized_trip_ids
	userFeedReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips?user_id=usr-p-hardening", nil)
	userFeedW := httptest.NewRecorder()
	r.ServeHTTP(userFeedW, userFeedReq)
	var userFeedResp common.ResponseStandar
	_ = json.Unmarshal(userFeedW.Body.Bytes(), &userFeedResp)
	finIDs := userFeedResp.Data.(map[string]interface{})["finalized_trip_ids"].([]interface{})
	if len(finIDs) != 1 || finIDs[0].(string) != tripID {
		t.Fatalf("Expected finalized_trip_ids=[%s], got %+v", tripID, finIDs)
	}

	// 5. Fase 3: Organizer Review guards
	// 5a. Sebelum RELEASED (masih ESCROW_LOCKED) -> 403 Forbidden
	revBeforeBody, _ := json.Marshal(CreateOrganizerReviewRequest{
		UserID:  "usr-p-hardening",
		Rating:  5,
		Comment: "Terlalu cepat menilai",
	})
	revBeforeReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/organizer-review", bytes.NewReader(revBeforeBody))
	revBeforeReq.Header.Set("Content-Type", "application/json")
	revBeforeW := httptest.NewRecorder()
	r.ServeHTTP(revBeforeW, revBeforeReq)
	if revBeforeW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 before RELEASED, got %d: %s", revBeforeW.Code, revBeforeW.Body.String())
	}

	// 5b. Redeem Escrow -> RELEASED
	redBody, _ := json.Marshal(RedeemOpenTripEscrowRequest{
		UserID:       "usr-host-hardening",
		QRTicketCode: qrCode,
	})
	redReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments/"+payID+"/redeem", bytes.NewReader(redBody))
	redReq.Header.Set("Content-Type", "application/json")
	redW := httptest.NewRecorder()
	r.ServeHTTP(redW, redReq)
	if redW.Code != http.StatusOK {
		t.Fatalf("Expected 200 redeem escrow, got %d: %s", redW.Code, redW.Body.String())
	}

	// 5c. Anti-IDOR review dengan token attacker -> 403
	attackerTok, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":     "usr-attacker",
		"user_id": "usr-attacker",
		"role":    "tourist",
		"exp":     time.Now().Add(time.Hour).Unix(),
	}, "")
	revSpoofReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/organizer-review", bytes.NewReader(revBeforeBody))
	revSpoofReq.Header.Set("Content-Type", "application/json")
	revSpoofReq.Header.Set("Authorization", "Bearer "+attackerTok)
	revSpoofW := httptest.NewRecorder()
	r.ServeHTTP(revSpoofW, revSpoofReq)
	if revSpoofW.Code != http.StatusForbidden {
		t.Fatalf("Expected 403 Anti-IDOR on organizer-review, got %d: %s", revSpoofW.Code, revSpoofW.Body.String())
	}

	// 5d. Rating invalid (0 / 6) -> 400
	revInvalidBody, _ := json.Marshal(CreateOrganizerReviewRequest{UserID: "usr-p-hardening", Rating: 6})
	revInvalidReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/organizer-review", bytes.NewReader(revInvalidBody))
	revInvalidReq.Header.Set("Content-Type", "application/json")
	revInvalidW := httptest.NewRecorder()
	r.ServeHTTP(revInvalidW, revInvalidReq)
	if revInvalidW.Code != http.StatusBadRequest {
		t.Fatalf("Expected 400 on invalid rating, got %d: %s", revInvalidW.Code, revInvalidW.Body.String())
	}

	// 5e. Submit review valid setelah RELEASED -> 201 Created
	revOKBody, _ := json.Marshal(CreateOrganizerReviewRequest{
		UserID:       "usr-p-hardening",
		ReviewerName: "Siti Rahma",
		Rating:       5,
		Comment:      "Host ramah, armada nyaman, tepat waktu!",
		Tags:         []string{"Tepat Waktu", "Armada Nyaman"},
	})
	revOKReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/organizer-review", bytes.NewReader(revOKBody))
	revOKReq.Header.Set("Content-Type", "application/json")
	revOKW := httptest.NewRecorder()
	r.ServeHTTP(revOKW, revOKReq)
	if revOKW.Code != http.StatusCreated {
		t.Fatalf("Expected 201 on valid organizer review, got %d: %s", revOKW.Code, revOKW.Body.String())
	}

	// 5f. Duplicate review -> 409 Conflict
	revDupReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/organizer-review", bytes.NewReader(revOKBody))
	revDupReq.Header.Set("Content-Type", "application/json")
	revDupW := httptest.NewRecorder()
	r.ServeHTTP(revDupW, revDupReq)
	if revDupW.Code != http.StatusConflict {
		t.Fatalf("Expected 409 on duplicate organizer review, got %d: %s", revDupW.Code, revDupW.Body.String())
	}

	// 5g. Verifikasi GET /shared-trips?user_id=... mengembalikan reviewed_trip_ids + agregasi host_rating=5, host_review_count=1, host_completed_trips=1
	feedAfterReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips?user_id=usr-p-hardening", nil)
	feedAfterW := httptest.NewRecorder()
	r.ServeHTTP(feedAfterW, feedAfterReq)
	var feedAfterResp common.ResponseStandar
	_ = json.Unmarshal(feedAfterW.Body.Bytes(), &feedAfterResp)
	afterData := feedAfterResp.Data.(map[string]interface{})
	revIDs := afterData["reviewed_trip_ids"].([]interface{})
	if len(revIDs) != 1 || revIDs[0].(string) != tripID {
		t.Fatalf("Expected reviewed_trip_ids=[%s], got %+v", tripID, revIDs)
	}
	for _, raw := range afterData["trips"].([]interface{}) {
		m := raw.(map[string]interface{})
		if m["id"] == tripID {
			if m["host_rating"].(float64) != 5.0 ||
				int(m["host_review_count"].(float64)) != 1 ||
				int(m["host_completed_trips"].(float64)) != 1 {
				t.Fatalf("Unexpected host aggregation on feed trip: %+v", m)
			}
		}
	}

	// 5h. Verifikasi GET /community/organizers/:user_id/reviews
	orgRevReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/organizers/usr-host-hardening/reviews", nil)
	orgRevW := httptest.NewRecorder()
	r.ServeHTTP(orgRevW, orgRevReq)
	if orgRevW.Code != http.StatusOK {
		t.Fatalf("Expected 200 on organizer reviews, got %d: %s", orgRevW.Code, orgRevW.Body.String())
	}
	var orgRevResp common.ResponseStandar
	_ = json.Unmarshal(orgRevW.Body.Bytes(), &orgRevResp)
	orgData := orgRevResp.Data.(map[string]interface{})
	if orgData["average_rating"].(float64) != 5.0 ||
		int(orgData["total_reviews"].(float64)) != 1 ||
		int(orgData["completed_trips"].(float64)) != 1 ||
		len(orgData["reviews"].([]interface{})) != 1 {
		t.Fatalf("Unexpected organizer reviews response: %+v", orgData)
	}
}

func TestETicketEndToEnd_PaymentIDBookingCodeRedeemAndRefundHistory(t *testing.T) {
	r, _ := setupTestRouter()

	// 1. Peserta 1 bayar & konfirmasi -> dapat payment_id, booking_code, qr_ticket_code
	seats := 1
	p1Body, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           "usr-etkt-1",
		FullName:         "Andi Tiket",
		PhoneNumber:      "6281211112222",
		EmergencyContact: "Ayah (081233334444)",
		Seats:            &seats,
		PaymentMethod:    PaymentMethodQRIS,
	})
	p1Req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(p1Body))
	p1Req.Header.Set("Content-Type", "application/json")
	p1W := httptest.NewRecorder()
	r.ServeHTTP(p1W, p1Req)
	if p1W.Code != http.StatusCreated {
		t.Fatalf("Expected 201 p1 create payment, got %d: %s", p1W.Code, p1W.Body.String())
	}
	var p1Resp common.ResponseStandar
	_ = json.Unmarshal(p1W.Body.Bytes(), &p1Resp)
	p1Pay := p1Resp.Data.(map[string]interface{})["payment"].(map[string]interface{})
	p1PayID := p1Pay["id"].(string)
	p1BookingCode := p1Pay["booking_code"].(string)

	c1Body, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-etkt-1"})
	c1Req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+p1PayID+"/confirm", bytes.NewReader(c1Body))
	c1Req.Header.Set("Content-Type", "application/json")
	c1W := httptest.NewRecorder()
	r.ServeHTTP(c1W, c1Req)
	if c1W.Code != http.StatusOK {
		t.Fatalf("Expected 200 p1 confirm, got %d: %s", c1W.Code, c1W.Body.String())
	}

	// 2. Cek GET /shared-trips/st-001?user_id=usr-002 (Host) menyertakan payment_id & payment_status='ESCROW_LOCKED'
	detReq := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips/st-001?user_id=usr-002", nil)
	detW := httptest.NewRecorder()
	r.ServeHTTP(detW, detReq)
	if detW.Code != http.StatusOK {
		t.Fatalf("Expected 200 detail, got %d: %s", detW.Code, detW.Body.String())
	}
	var detResp common.ResponseStandar
	_ = json.Unmarshal(detW.Body.Bytes(), &detResp)
	parts := detResp.Data.(map[string]interface{})["participants"].([]interface{})
	if len(parts) != 1 {
		t.Fatalf("Expected 1 participant, got %d", len(parts))
	}
	part0 := parts[0].(map[string]interface{})
	if part0["payment_id"] != p1PayID || part0["payment_status"] != PaymentStatusEscrowLocked {
		t.Fatalf("Expected payment_id=%s status=ESCROW_LOCKED, got %+v", p1PayID, part0)
	}

	// 3. Host memvalidasi E-Tiket memakai booking_code (case-insensitive) -> RELEASED
	redBody, _ := json.Marshal(RedeemOpenTripEscrowRequest{
		UserID:       "usr-002",
		QRTicketCode: strings.ToLower(p1BookingCode),
	})
	redReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+p1PayID+"/redeem", bytes.NewReader(redBody))
	redReq.Header.Set("Content-Type", "application/json")
	redW := httptest.NewRecorder()
	r.ServeHTTP(redW, redReq)
	if redW.Code != http.StatusOK {
		t.Fatalf("Expected 200 redeem via booking_code, got %d: %s", redW.Code, redW.Body.String())
	}

	// 4. Peserta 2 bayar lalu REFUND -> user_payments tetap menyertakan REFUNDED, tetapi joined_trip_ids TIDAK menyertakan st-001
	p2Body, _ := json.Marshal(CreateOpenTripPaymentRequest{
		UserID:           "usr-etkt-2",
		FullName:         "Rina Refund",
		PhoneNumber:      "6281255556666",
		EmergencyContact: "Ibu (081277778888)",
		Seats:            &seats,
		PaymentMethod:    PaymentMethodWisgoPay,
	})
	p2Req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", bytes.NewReader(p2Body))
	p2Req.Header.Set("Content-Type", "application/json")
	p2W := httptest.NewRecorder()
	r.ServeHTTP(p2W, p2Req)
	var p2Resp common.ResponseStandar
	_ = json.Unmarshal(p2W.Body.Bytes(), &p2Resp)
	p2PayID := p2Resp.Data.(map[string]interface{})["payment"].(map[string]interface{})["id"].(string)

	c2Body, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: "usr-etkt-2"})
	c2Req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+p2PayID+"/confirm", bytes.NewReader(c2Body))
	c2Req.Header.Set("Content-Type", "application/json")
	c2W := httptest.NewRecorder()
	r.ServeHTTP(c2W, c2Req)
	if c2W.Code != http.StatusOK {
		t.Fatalf("Expected 200 p2 confirm, got %d: %s", c2W.Code, c2W.Body.String())
	}

	refBody, _ := json.Marshal(RefundOpenTripPaymentRequest{UserID: "usr-etkt-2", Reason: "Ada keperluan mendadak"})
	refReq := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/"+p2PayID+"/refund", bytes.NewReader(refBody))
	refReq.Header.Set("Content-Type", "application/json")
	refW := httptest.NewRecorder()
	r.ServeHTTP(refW, refReq)
	if refW.Code != http.StatusOK {
		t.Fatalf("Expected 200 refund, got %d: %s", refW.Code, refW.Body.String())
	}

	feed2Req := httptest.NewRequest(http.MethodGet, "/api/v1/community/shared-trips?user_id=usr-etkt-2", nil)
	feed2W := httptest.NewRecorder()
	r.ServeHTTP(feed2W, feed2Req)
	var feed2Resp common.ResponseStandar
	_ = json.Unmarshal(feed2W.Body.Bytes(), &feed2Resp)
	f2Data := feed2Resp.Data.(map[string]interface{})
	joined2 := f2Data["joined_trip_ids"].([]interface{})
	payments2 := f2Data["user_payments"].([]interface{})
	refunded2 := f2Data["refunded_payments"].([]interface{})
	if len(joined2) != 0 {
		t.Fatalf("Expected refunded user NOT in joined_trip_ids, got %+v", joined2)
	}
	if len(payments2) != 0 {
		t.Fatalf("Expected active user_payments [] after refund (backward compatible), got %+v", payments2)
	}
	if len(refunded2) != 1 || refunded2[0].(map[string]interface{})["status"] != PaymentStatusRefunded {
		t.Fatalf("Expected 1 REFUNDED payment in refunded_payments history, got %+v", refunded2)
	}
}

func TestOpenTripPayment_OverlappingTripGuardOptionB(t *testing.T) {
	r, h := setupTestRouter()

	createAndApprove := func(hostID, title, depISO, duration string) string {
		body, _ := json.Marshal(CreateSharedTripRequest{
			UserID:           hostID,
			Title:            title,
			DestinationRoute: "Lembah Harau",
			DepartureDate:    depISO,
			Duration:         duration,
			AvailableSeats:   5,
			CostPerPerson:    100000,
			ContactWA:        "6281200000001",
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("create trip %s failed: %d %s", title, w.Code, w.Body.String())
		}
		var resp common.ResponseStandar
		_ = json.Unmarshal(w.Body.Bytes(), &resp)
		id := resp.Data.(map[string]interface{})["trip"].(map[string]interface{})["id"].(string)
		if _, _, err := h.service.VerifyOpenTrip(id, VerifyOpenTripRequest{Action: "approve", AdminID: "adm-1"}); err != nil {
			t.Fatalf("approve %s failed: %v", id, err)
		}
		return id
	}

	// Trip A: 20 Des 2026 06:00 WIB (= 19 Des 23:00Z), 2 Hari 1 Malam (20-21 Des WIB)
	tripA := createAndApprove("usr-host-a", "Trip Harau 2D1N", "2026-12-20T06:00:00+07:00", "2 Hari 1 Malam")
	// Trip B: 20 Des 2026 09:00 WIB (= 20 Des 02:00Z), 1 Hari (bentrok WIB meski beda tanggal UTC!)
	tripB := createAndApprove("usr-host-b", "Trip Mandeh Pagi", "2026-12-20T09:00:00+07:00", "1 Hari")
	// Trip C: 21 Des 2026 08:00 WIB (bentrok hari ke-2 dari Trip A!)
	tripC := createAndApprove("usr-host-c", "Trip Maninjau", "2026-12-21T08:00:00+07:00", "1 Hari")
	// Trip D: 25 Des 2026 08:00 WIB (tidak bentrok -> harus diizinkan)
	tripD := createAndApprove("usr-host-d", "Trip Natal Bukittinggi", "2026-12-25T08:00:00+07:00", "1 Hari")

	seats := 1
	createPay := func(tripID, userID string) *httptest.ResponseRecorder {
		body, _ := json.Marshal(CreateOpenTripPaymentRequest{
			UserID:           userID,
			FullName:         "Peserta Uji",
			PhoneNumber:      "6281234567890",
			EmergencyContact: "Ibu (081298765432)",
			Seats:            &seats,
			PaymentMethod:    PaymentMethodQRIS,
		})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		return w
	}
	confirmPay := func(tripID, payID, userID string) *httptest.ResponseRecorder {
		body, _ := json.Marshal(ConfirmOpenTripPaymentRequest{UserID: userID})
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips/"+tripID+"/payments/"+payID+"/confirm", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		return w
	}

	// 1. Race condition: buka 2 PENDING paralel (Trip A & Trip B), konfirmasi Trip A -> sukses, lalu konfirmasi Trip B -> 409 Conflict!
	wA := createPay(tripA, "usr-p-overlap")
	wB := createPay(tripB, "usr-p-overlap")
	if wA.Code != http.StatusCreated || wB.Code != http.StatusCreated {
		t.Fatalf("Expected both initial PENDING checkouts 201, got A=%d B=%d", wA.Code, wB.Code)
	}
	var respA, respB common.ResponseStandar
	_ = json.Unmarshal(wA.Body.Bytes(), &respA)
	_ = json.Unmarshal(wB.Body.Bytes(), &respB)
	payIDA := respA.Data.(map[string]interface{})["payment"].(map[string]interface{})["id"].(string)
	payIDB := respB.Data.(map[string]interface{})["payment"].(map[string]interface{})["id"].(string)

	if cw := confirmPay(tripA, payIDA, "usr-p-overlap"); cw.Code != http.StatusOK {
		t.Fatalf("Expected Trip A confirm 200, got %d: %s", cw.Code, cw.Body.String())
	}
	if cw := confirmPay(tripB, payIDB, "usr-p-overlap"); cw.Code != http.StatusConflict || !strings.Contains(cw.Body.String(), "Trip Harau 2D1N") {
		t.Fatalf("Expected 409 Conflict on parallel Trip B confirm naming Trip Harau 2D1N, got %d: %s", cw.Code, cw.Body.String())
	}

	// 2. Multi-day overlap: daftar Trip C (21 Des) saat punya Trip A (20-21 Des) -> 409 Conflict
	if wC := createPay(tripC, "usr-p-overlap"); wC.Code != http.StatusConflict || !strings.Contains(wC.Body.String(), "Trip Harau 2D1N") {
		t.Fatalf("Expected 409 Conflict on multi-day Trip C, got %d: %s", wC.Code, wC.Body.String())
	}

	// 3. Tanggal berbeda: daftar Trip D (25 Des) -> 201 Created (diizinkan!)
	if wD := createPay(tripD, "usr-p-overlap"); wD.Code != http.StatusCreated {
		t.Fatalf("Expected 201 Created for non-overlapping Trip D, got %d: %s", wD.Code, wD.Body.String())
	}

	// 4. Opsi B: Host Trip A (usr-host-a) mencoba daftar sebagai peserta di Trip B (tanggal bentrok) -> 409 Conflict!
	if wHost := createPay(tripB, "usr-host-a"); wHost.Code != http.StatusConflict || !strings.Contains(wHost.Body.String(), "Host penyelenggara") {
		t.Fatalf("Expected 409 Conflict when approved Host joins overlapping trip, got %d: %s", wHost.Code, wHost.Body.String())
	}
}



