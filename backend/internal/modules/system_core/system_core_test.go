package system_core

import (
	"context"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/culture_ranking"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/push"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/scenes360"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/spatial"
	"github.com/gin-gonic/gin"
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
}

func TestGetNotifications_MergesRadiusBroadcastsByLocation(t *testing.T) {
	gin.SetMode(gin.TestMode)
	r := gin.New()

	destRepo := destination.NewRepository()
	scenesRepo := scenes360.NewRepository()
	spatialRepo := spatial.NewRepository()
	cultureRepo := culture_ranking.NewRepository()

	sysRepo := NewRepository(destRepo, scenesRepo, spatialRepo, cultureRepo)
	cache := middleware.NewInMemoryTTLCache(5 * time.Minute)
	rateLimiter := middleware.NewTokenBucketRateLimiter(60, 60*time.Second)

	pushRepo := push.NewRepository()
	pushSvc := push.NewService(pushRepo, nil, 200)
	_ = pushSvc.NotifyNewDestination(context.Background(), push.NewDestinationEvent{
		DestinationID: "dest-harau-new",
		Name:          "Lembah Harau Baru",
		CityRegency:   "Kab. Lima Puluh Kota",
		Latitude:      -0.1023,
		Longitude:     100.6728,
		RadiusKm:      200,
	})

	svc := NewServiceWithBroadcasts(sysRepo, cache, rateLimiter, pushSvc)
	handler := NewHandler(svc)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// 1. Padang (-0.9471, 100.4172) is ~98 km from Harau (<= 200 km) -> MUST include NEW_DESTINATION
	reqNear := httptest.NewRequest(http.MethodGet, "/api/v1/notifications?lat=-0.9471&lng=100.4172", nil)
	recNear := httptest.NewRecorder()
	r.ServeHTTP(recNear, reqNear)

	if recNear.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for near request, got %d: %s", recNear.Code, recNear.Body.String())
	}

	var respNear struct {
		Status        string                   `json:"status"`
		Total         int                      `json:"total"`
		Notifications []SystemNotificationItem `json:"notifications"`
	}
	if err := json.Unmarshal(recNear.Body.Bytes(), &respNear); err != nil {
		t.Fatalf("failed to decode near notifications: %v", err)
	}

	foundHarau := false
	for _, n := range respNear.Notifications {
		if n.NotificationType == "NEW_DESTINATION" && n.ReferenceID == "dest-harau-new" {
			foundHarau = true
			break
		}
	}
	if !foundHarau {
		t.Fatalf("expected NEW_DESTINATION notice for Harau when queried from Padang, got %+v", respNear.Notifications)
	}

	// 2. Banda Aceh (5.5483, 95.3238) is > 200 km from Harau -> MUST exclude Harau NEW_DESTINATION
	reqFar := httptest.NewRequest(http.MethodGet, "/api/v1/notifications?lat=5.5483&lng=95.3238", nil)
	recFar := httptest.NewRecorder()
	r.ServeHTTP(recFar, reqFar)

	if recFar.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for far request, got %d: %s", recFar.Code, recFar.Body.String())
	}

	var respFar struct {
		Status        string                   `json:"status"`
		Total         int                      `json:"total"`
		Notifications []SystemNotificationItem `json:"notifications"`
	}
	if err := json.Unmarshal(recFar.Body.Bytes(), &respFar); err != nil {
		t.Fatalf("failed to decode far notifications: %v", err)
	}

	for _, n := range respFar.Notifications {
		if n.NotificationType == "NEW_DESTINATION" && n.ReferenceID == "dest-harau-new" {
			t.Fatalf("expected Harau NEW_DESTINATION notice to be excluded from Banda Aceh, got %+v", respFar.Notifications)
		}
	}
}
