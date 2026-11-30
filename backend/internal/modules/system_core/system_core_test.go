package system_core

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/culture_ranking"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/scenes360"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/spatial"
)

func setupTestRouter() *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()

	destRepo := destination.NewRepository()
	scenesRepo := scenes360.NewRepository()
	spatialRepo := spatial.NewRepository()
	cultureRepo := culture_ranking.NewRepository()

	repo := NewRepository(destRepo, scenesRepo, spatialRepo, cultureRepo)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	rateLimiter := middleware.NewTokenBucketRateLimiter(60, 60*time.Second)

	service := NewService(repo, cache, rateLimiter)
	handler := NewHandler(service)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)

	return r
}

func TestSystemCoreSuite(t *testing.T) {
	r := setupTestRouter()

	t.Run("TC-S7-01: GET /api/v1/system/contracts mengembalikan tepat 24 endpoint resmi BE-1", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/system/contracts", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res SystemContractsCatalogResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to decode JSON: %v", err)
		}
		if res.TotalEndpoints != 24 {
			t.Fatalf("expected exactly 24 endpoints in total, got %d", res.TotalEndpoints)
		}
		if res.ReturnedEndpoints != 24 {
			t.Fatalf("expected 24 returned endpoints, got %d", res.ReturnedEndpoints)
		}
	})

	t.Run("TC-S7-02: Filter sprint pada katalog kontrak", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/system/contracts?sprint=Sprint+1", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var res SystemContractsCatalogResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.ReturnedEndpoints != 7 {
			t.Fatalf("expected 7 endpoints for Sprint 1, got %d", res.ReturnedEndpoints)
		}
	})

	t.Run("TC-S7-03: GET /api/v1/admin/system/benchmark memverifikasi SLA <100ms", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/admin/system/benchmark", nil)
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res SystemBenchmarkResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to decode benchmark JSON: %v", err)
		}
		if !res.SLAVerification.SLAPassed {
			t.Fatalf("expected sla_passed=true, got %+v", res.SLAVerification)
		}
		if res.SLAVerification.P99LatencyMS >= 100.0 {
			t.Fatalf("expected p99 < 100ms, got %v", res.SLAVerification.P99LatencyMS)
		}
	})

	t.Run("TC-S7-04: Proteksi RBAC pada GET /api/v1/admin/system/benchmark", func(t *testing.T) {
		// 401 tanpa token
		reqAnon := httptest.NewRequest(http.MethodGet, "/api/v1/admin/system/benchmark", nil)
		recAnon := httptest.NewRecorder()
		r.ServeHTTP(recAnon, reqAnon)
		if recAnon.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized, got %d", recAnon.Code)
		}

		// 403 role tourist
		reqTourist := httptest.NewRequest(http.MethodGet, "/api/v1/admin/system/benchmark", nil)
		reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		recTourist := httptest.NewRecorder()
		r.ServeHTTP(recTourist, reqTourist)
		if recTourist.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden, got %d", recTourist.Code)
		}
	})

	t.Run("TC-S7-05: POST /api/v1/admin/cache/flush mengosongkan cache in-memory", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodPost, "/api/v1/admin/cache/flush", nil)
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on cache flush, got %d: %s", rec.Code, rec.Body.String())
		}

		var res CacheFlushResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.Status != "flushed" {
			t.Fatalf("expected status=flushed, got %s", res.Status)
		}
	})

	t.Run("TC-S7-06: Proteksi RBAC pada POST /api/v1/admin/cache/flush", func(t *testing.T) {
		// 401 tanpa token
		reqAnon := httptest.NewRequest(http.MethodPost, "/api/v1/admin/cache/flush", nil)
		recAnon := httptest.NewRecorder()
		r.ServeHTTP(recAnon, reqAnon)
		if recAnon.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized, got %d", recAnon.Code)
		}

		// 403 role tourist
		reqTourist := httptest.NewRequest(http.MethodPost, "/api/v1/admin/cache/flush", nil)
		reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		recTourist := httptest.NewRecorder()
		r.ServeHTTP(recTourist, reqTourist)
		if recTourist.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden, got %d", recTourist.Code)
		}
	})

	t.Run("TC-S7-07: Tabel trip_chat_messages menyimpan pesan, membuat notifikasi, dan Auto-Delete pesan > 90 hari", func(t *testing.T) {
		// 1. Kirim pesan baru (aktif < 90 hari)
		newChatPayload := []byte(`{
			"user_id": "usr-tourist-01",
			"sender_name": "Doni Pratama",
			"sender_role": "Peserta",
			"message": "Saya sudah sampai di titik kumpul Simpang Harau!",
			"is_pinned_notice": false
		}`)
		reqSend := httptest.NewRequest(http.MethodPost, "/api/v1/trips/trp-001/chat", bytes.NewBuffer(newChatPayload))
		reqSend.Header.Set("Content-Type", "application/json")
		recSend := httptest.NewRecorder()
		r.ServeHTTP(recSend, reqSend)

		if recSend.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /trips/trp-001/chat, got %d: %s", recSend.Code, recSend.Body.String())
		}

		// 2. Kirim pesan simulasi yang berumur 95 hari lalu (> 90 hari) -> harus otomatis terhapus oleh Auto-Delete 90 Hari!
		expiredTime := time.Now().Add(-95 * 24 * time.Hour).Format(time.RFC3339)
		expiredPayload := []byte(`{
			"user_id": "usr-tourist-02",
			"sender_name": "Pesan Lama 95 Hari",
			"sender_role": "Peserta",
			"message": "Pesan ini berumur 95 hari dan wajib terhapus otomatis",
			"created_at": "` + expiredTime + `"
		}`)
		reqExp := httptest.NewRequest(http.MethodPost, "/api/v1/trips/trp-001/chat", bytes.NewBuffer(expiredPayload))
		reqExp.Header.Set("Content-Type", "application/json")
		recExp := httptest.NewRecorder()
		r.ServeHTTP(recExp, reqExp)

		if recExp.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created, got %d", recExp.Code)
		}

		var expRes struct {
			AutoPurgedCount int `json:"auto_purged_count"`
		}
		_ = json.Unmarshal(recExp.Body.Bytes(), &expRes)
		if expRes.AutoPurgedCount < 1 {
			t.Fatalf("expected auto_purged_count >= 1 for message older than 90 days, got %d", expRes.AutoPurgedCount)
		}

		// 3. Pastikan pesan 95 hari tersebut benar-benar sudah tidak ada saat GET /trips/trp-001/chat
		reqGet := httptest.NewRequest(http.MethodGet, "/api/v1/trips/trp-001/chat", nil)
		recGet := httptest.NewRecorder()
		r.ServeHTTP(recGet, reqGet)

		if recGet.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", recGet.Code)
		}
		if bytes.Contains(recGet.Body.Bytes(), []byte("Pesan Lama 95 Hari")) {
			t.Fatal("expected message older than 90 days to be auto-deleted")
		}
	})

	t.Run("TC-S7-08: Proteksi Grup Chat hanya bagi peserta yang sudah Daftar & Bayar (403 Forbidden jika belum bayar)", func(t *testing.T) {
		// 1. User yang BELUM daftar & bayar mencoba kirim pesan -> wajib ditolak 403 Forbidden
		unpaidChatPayload := []byte(`{
			"user_id": "usr-belum-bayar-99",
			"sender_name": "Tamu Belum Bayar",
			"sender_role": "Peserta",
			"message": "Halo apakah saya bisa ikut chat sebelum bayar?"
		}`)
		reqUnpaid := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/chat", bytes.NewBuffer(unpaidChatPayload))
		reqUnpaid.Header.Set("Content-Type", "application/json")
		recUnpaid := httptest.NewRecorder()
		r.ServeHTTP(recUnpaid, reqUnpaid)

		if recUnpaid.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden for unpaid user, got %d: %s", recUnpaid.Code, recUnpaid.Body.String())
		}

		// 2. User melakukan Daftar & Bayar via POST /api/v1/trips/st1/pay-and-join
		payPayload := []byte(`{
			"user_id": "usr-belum-bayar-99",
			"full_name": "Fauzan Akbar",
			"participant_count": 1,
			"payment_method": "QRIS",
			"total_amount": 135000,
			"booking_code": "TRIP-HARAU-999"
		}`)
		reqPay := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/pay-and-join", bytes.NewBuffer(payPayload))
		reqPay.Header.Set("Content-Type", "application/json")
		recPay := httptest.NewRecorder()
		r.ServeHTTP(recPay, reqPay)

		if recPay.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /trips/st1/pay-and-join, got %d: %s", recPay.Code, recPay.Body.String())
		}

		// 3. Setelah LUNAS, user yang sama mengirim pesan ke Grup Chat -> wajib berhasil 201 Created
		paidChatPayload := []byte(`{
			"user_id": "usr-belum-bayar-99",
			"sender_name": "Fauzan Akbar (Saya)",
			"sender_role": "Peserta",
			"message": "Alhamdulillah saya sudah daftar dan bayar, siap hadir di titik kumpul!"
		}`)
		reqPaid := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/chat", bytes.NewBuffer(paidChatPayload))
		reqPaid.Header.Set("Content-Type", "application/json")
		recPaid := httptest.NewRecorder()
		r.ServeHTTP(recPaid, reqPaid)

		if recPaid.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created after payment, got %d: %s", recPaid.Code, recPaid.Body.String())
		}
	})
}
