package system_core

import (
	"bytes"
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

func signTestChatToken(userID, role string) string {
	now := time.Now()
	tok, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  userID,
		"role": role,
		"jti":  "test-chat-" + userID,
		"iat":  now.Unix(),
		"exp":  now.Add(1 * time.Hour).Unix(),
	}, "")
	return tok
}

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

	t.Run("TC-S7-07: Tabel trip_chat_messages menyimpan pesan, sanitasi XSS, membuat notifikasi, dan Auto-Delete pesan > 90 hari", func(t *testing.T) {
		tokTourist1 := signTestChatToken("usr-tourist-01", "tourist")
		tokTourist2 := signTestChatToken("usr-tourist-02", "tourist")

		// 1. Kirim pesan baru (aktif < 90 hari) dengan Bearer JWT valid & payload XSS + percobaan spoof Host
		newChatPayload := []byte(`{
			"user_id": "usr-tourist-01",
			"sender_name": "Doni <b>Pratama</b>",
			"sender_role": "Host",
			"message": "Saya sudah sampai di titik kumpul <script>alert(1)</script>Simpang Harau!",
			"is_pinned_notice": true
		}`)
		reqSend := httptest.NewRequest(http.MethodPost, "/api/v1/trips/trp-001/chat", bytes.NewBuffer(newChatPayload))
		reqSend.Header.Set("Content-Type", "application/json")
		reqSend.Header.Set("Authorization", "Bearer "+tokTourist1)
		recSend := httptest.NewRecorder()
		r.ServeHTTP(recSend, reqSend)

		if recSend.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /trips/trp-001/chat, got %d: %s", recSend.Code, recSend.Body.String())
		}
		var sendRes struct {
			ChatMessage struct {
				SenderRole     string `json:"sender_role"`
				Message        string `json:"message"`
				IsPinnedNotice bool   `json:"is_pinned_notice"`
			} `json:"chat_message"`
		}
		_ = json.Unmarshal(recSend.Body.Bytes(), &sendRes)
		if sendRes.ChatMessage.SenderRole != "Peserta" || sendRes.ChatMessage.IsPinnedNotice {
			t.Fatalf("expected non-host spoof downgraded to Peserta/unpinned, got %+v", sendRes.ChatMessage)
		}
		if bytes.Contains([]byte(sendRes.ChatMessage.Message), []byte("<script>")) {
			t.Fatalf("expected XSS script tag stripped from chat message, got %q", sendRes.ChatMessage.Message)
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
		reqExp.Header.Set("Authorization", "Bearer "+tokTourist2)
		recExp := httptest.NewRecorder()
		r.ServeHTTP(recExp, reqExp)

		if recExp.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created, got %d: %s", recExp.Code, recExp.Body.String())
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

	t.Run("TC-S7-08: Proteksi JWT, Anti-Spoofing Host, dan penutupan bypass /pay-and-join pada Grup Chat", func(t *testing.T) {
		unpaidChatPayload := []byte(`{
			"user_id": "usr-belum-bayar-99",
			"sender_name": "Tamu Belum Bayar",
			"sender_role": "Host",
			"message": "Halo apakah saya bisa ikut chat sebelum bayar?"
		}`)

		// 1. Tanpa Authorization Bearer -> wajib 401 Unauthorized
		reqNoAuth := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/chat", bytes.NewBuffer(unpaidChatPayload))
		reqNoAuth.Header.Set("Content-Type", "application/json")
		recNoAuth := httptest.NewRecorder()
		r.ServeHTTP(recNoAuth, reqNoAuth)
		if recNoAuth.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized without JWT, got %d: %s", recNoAuth.Code, recNoAuth.Body.String())
		}

		// 2. JWT valid tetapi user BELUM bayar & mencoba spoof sender_role="Host" -> wajib ditolak 403 Forbidden
		tokUnpaid := signTestChatToken("usr-belum-bayar-99", "tourist")
		reqUnpaid := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/chat", bytes.NewBuffer(unpaidChatPayload))
		reqUnpaid.Header.Set("Content-Type", "application/json")
		reqUnpaid.Header.Set("Authorization", "Bearer "+tokUnpaid)
		recUnpaid := httptest.NewRecorder()
		r.ServeHTTP(recUnpaid, reqUnpaid)
		if recUnpaid.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden for unpaid user spoofing Host, got %d: %s", recUnpaid.Code, recUnpaid.Body.String())
		}

		// 3. JWT user lain mencoba impersonate usr-tourist-01 di body -> wajib ditolak 403 Forbidden
		spoofPayload := []byte(`{
			"user_id": "usr-tourist-01",
			"sender_name": "Impersonator",
			"sender_role": "Peserta",
			"message": "Saya menyamar jadi peserta lunas"
		}`)
		reqSpoof := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/chat", bytes.NewBuffer(spoofPayload))
		reqSpoof.Header.Set("Content-Type", "application/json")
		reqSpoof.Header.Set("Authorization", "Bearer "+tokUnpaid)
		recSpoof := httptest.NewRecorder()
		r.ServeHTTP(recSpoof, reqSpoof)
		if recSpoof.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden for mismatched user_id, got %d: %s", recSpoof.Code, recSpoof.Body.String())
		}

		// 4. Jalur bypass legacy POST /api/v1/trips/st1/pay-and-join & /community/shared-trips/st1/pay-and-join harus sudah ditutup (404)
		for _, path := range []string{"/api/v1/trips/st1/pay-and-join", "/api/v1/community/shared-trips/st1/pay-and-join"} {
			reqBypass := httptest.NewRequest(http.MethodPost, path, bytes.NewBufferString(`{"user_id":"usr-belum-bayar-99"}`))
			reqBypass.Header.Set("Content-Type", "application/json")
			recBypass := httptest.NewRecorder()
			r.ServeHTTP(recBypass, reqBypass)
			if recBypass.Code != http.StatusNotFound {
				t.Fatalf("expected 404 Not Found on removed bypass route %s, got %d: %s", path, recBypass.Code, recBypass.Body.String())
			}
		}

		// 5. Peserta lunas (usr-tourist-01) dengan JWT valid -> wajib berhasil 201 Created
		tokPaid := signTestChatToken("usr-tourist-01", "tourist")
		paidChatPayload := []byte(`{
			"user_id": "usr-tourist-01",
			"sender_name": "Doni Pratama (Saya)",
			"sender_role": "Peserta",
			"message": "Alhamdulillah saya sudah daftar dan bayar, siap hadir di titik kumpul!"
		}`)
		reqPaid := httptest.NewRequest(http.MethodPost, "/api/v1/trips/st1/chat", bytes.NewBuffer(paidChatPayload))
		reqPaid.Header.Set("Content-Type", "application/json")
		reqPaid.Header.Set("Authorization", "Bearer "+tokPaid)
		recPaid := httptest.NewRecorder()
		r.ServeHTTP(recPaid, reqPaid)
		if recPaid.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for paid user with JWT, got %d: %s", recPaid.Code, recPaid.Body.String())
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

func TestGetNotifications_AnonymousExcludesPersonalRows(t *testing.T) {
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
		DestinationID: "dest-anon-broadcast",
		Name:          "Pantai Air Manis",
		CityRegency:   "Kota Padang",
		Latitude:      -0.9897,
		Longitude:     100.3653,
		RadiusKm:      200,
	})

	svc := NewServiceWithBroadcasts(sysRepo, cache, rateLimiter, pushSvc)
	// Tambahkan notifikasi personal milik usr-secret dan notifikasi global tanpa user_id
	_ = svc.BroadcastNotification(BroadcastNotificationRequest{
		UserID:           "usr-secret",
		NotificationType: "HIDDEN_GEM_STATUS",
		Title:            "Usulan Destinasi Diterima",
		Message:          "Usulan rahasia milik usr-secret disetujui",
		ReferenceID:      "dest-secret-1",
	})
	impl := svc.(*service)
	impl.mu.Lock()
	impl.notifications = append(impl.notifications, SystemNotificationItem{
		ID:               "notif-global-001",
		UserID:           "",
		NotificationType: "SYSTEM_INFO",
		Title:            "Info Pemeliharaan",
		Message:          "Pengumuman global untuk semua pengunjung",
		CreatedAt:        time.Now(),
	})
	impl.mu.Unlock()

	// Query anonim (user_id == "") tidak boleh membocorkan notifikasi milik usr-secret maupun usr-001
	anonList := svc.ListNotificationsWithLocation("", true, -0.9471, 100.4172, 200)
	foundGlobal := false
	foundBroadcast := false
	for _, item := range anonList {
		if item.UserID == "usr-secret" || item.UserID == "usr-001" {
			t.Fatalf("anonymous query leaked personal notification: %+v", item)
		}
		if item.ID == "notif-global-001" {
			foundGlobal = true
		}
		if item.NotificationType == "NEW_DESTINATION" && item.ReferenceID == "dest-anon-broadcast" {
			foundBroadcast = true
		}
	}
	if !foundGlobal {
		t.Fatalf("expected global notification (user_id=='') in anonymous response, got %+v", anonList)
	}
	if !foundBroadcast {
		t.Fatalf("expected radius broadcast in anonymous response, got %+v", anonList)
	}

	// Query milik usr-secret mengembalikan notifikasi miliknya sendiri dan pengumuman global, bukan milik usr-001
	userList := svc.ListNotificationsWithLocation("usr-secret", false, 0, 0, 0)
	foundSecret := false
	for _, item := range userList {
		if item.UserID == "usr-001" {
			t.Fatalf("user query leaked another user's personal notification: %+v", item)
		}
		if item.UserID == "usr-secret" && item.NotificationType == "HIDDEN_GEM_STATUS" {
			foundSecret = true
		}
	}
	if !foundSecret {
		t.Fatalf("expected usr-secret personal notification when user_id=usr-secret, got %+v", userList)
	}
}

func TestAdminDiscoveryRadiusEndpoint_RBACValidationAndSync(t *testing.T) {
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
	pushSvc := push.NewService(pushRepo, nil, 100)
	_ = pushSvc.NotifyNewDestination(context.Background(), push.NewDestinationEvent{
		DestinationID: "dest-harau-sync",
		Name:          "Harau Sinkron",
		CityRegency:   "Kab. Lima Puluh Kota",
		Latitude:      -0.1023,
		Longitude:     100.6728,
	})

	svc := NewServiceWithBroadcasts(sysRepo, cache, rateLimiter, pushSvc)
	handler := NewHandler(svc)
	handler.RegisterRoutes(r.Group("/api/v1"))

	// Seed destination cache entry that must be invalidated on PUT discovery-radius
	cache.Set("destinations:test-entry", map[string]interface{}{"id": "stale"})

	// 1. Public GET returns default 100
	recGet := httptest.NewRecorder()
	r.ServeHTTP(recGet, httptest.NewRequest(http.MethodGet, "/api/v1/settings/discovery-radius", nil))
	if recGet.Code != http.StatusOK {
		t.Fatalf("expected 200 on GET discovery-radius, got %d: %s", recGet.Code, recGet.Body.String())
	}
	var getResp struct {
		Data struct {
			DiscoveryRadiusKm float64 `json:"discovery_radius_km"`
		} `json:"data"`
	}
	if err := json.Unmarshal(recGet.Body.Bytes(), &getResp); err != nil || getResp.Data.DiscoveryRadiusKm != 100.0 {
		t.Fatalf("expected default discovery_radius_km=100, got %+v err=%v", getResp, err)
	}

	// 2. RBAC: unauthenticated 401 & tourist 403
	recNoAuth := httptest.NewRecorder()
	reqNoAuth := httptest.NewRequest(http.MethodPut, "/api/v1/admin/settings/discovery-radius", bytes.NewBufferString(`{"discovery_radius_km":50}`))
	reqNoAuth.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(recNoAuth, reqNoAuth)
	if recNoAuth.Code != http.StatusUnauthorized {
		t.Fatalf("expected 401 without auth, got %d", recNoAuth.Code)
	}

	recTourist := httptest.NewRecorder()
	reqTourist := httptest.NewRequest(http.MethodPut, "/api/v1/admin/settings/discovery-radius", bytes.NewBufferString(`{"discovery_radius_km":50}`))
	reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
	reqTourist.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(recTourist, reqTourist)
	if recTourist.Code != http.StatusForbidden {
		t.Fatalf("expected 403 for tourist role, got %d", recTourist.Code)
	}

	// 3. Invalid non-positive radius rejected with 400
	recBad := httptest.NewRecorder()
	reqBad := httptest.NewRequest(http.MethodPut, "/api/v1/admin/settings/discovery-radius", bytes.NewBufferString(`{"discovery_radius_km":-10}`))
	reqBad.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqBad.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(recBad, reqBad)
	if recBad.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 for non-positive radius, got %d", recBad.Code)
	}

	// 4. Valid Admin PUT to 50 km -> flushes cache and filters Harau (~98 km) out of /notifications
	recOK := httptest.NewRecorder()
	reqOK := httptest.NewRequest(http.MethodPut, "/api/v1/admin/settings/discovery-radius", bytes.NewBufferString(`{"discovery_radius_km":50}`))
	reqOK.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
	reqOK.Header.Set("Content-Type", "application/json")
	r.ServeHTTP(recOK, reqOK)
	if recOK.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on admin PUT discovery-radius, got %d: %s", recOK.Code, recOK.Body.String())
	}
	if _, cached := cache.Get("destinations:test-entry"); cached {
		t.Fatal("expected TTL cache to be flushed after updating global discovery radius")
	}

	recNotif := httptest.NewRecorder()
	r.ServeHTTP(recNotif, httptest.NewRequest(http.MethodGet, "/api/v1/notifications?lat=-0.9471&lng=100.4172", nil))
	var notifResp struct {
		Notifications []SystemNotificationItem `json:"notifications"`
	}
	if err := json.Unmarshal(recNotif.Body.Bytes(), &notifResp); err != nil {
		t.Fatalf("decode notifications: %v", err)
	}
	for _, n := range notifResp.Notifications {
		if n.ReferenceID == "dest-harau-sync" {
			t.Fatalf("expected Harau (~98km) excluded after admin radius lowered to 50km, got %+v", notifResp.Notifications)
		}
	}
}

func TestGetNotifications_WithoutGPSExcludesRadiusBroadcasts(t *testing.T) {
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
	pushSvc := push.NewService(pushRepo, nil, 100)
	_ = pushSvc.NotifyNewDestination(context.Background(), push.NewDestinationEvent{
		DestinationID: "dest-strict-gps-01",
		Name:          "Pantai Gandoriah Baru",
		CityRegency:   "Kota Pariaman",
		Latitude:      -0.6264,
		Longitude:     100.1190,
		RadiusKm:      100,
	})

	svc := NewServiceWithBroadcasts(sysRepo, cache, rateLimiter, pushSvc)
	handler := NewHandler(svc)
	handler.RegisterRoutes(r.Group("/api/v1"))

	for _, url := range []string{
		"/api/v1/notifications",
		"/api/v1/notifications?lat=0&lng=0",
	} {
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, httptest.NewRequest(http.MethodGet, url, nil))
		if rec.Code != http.StatusOK {
			t.Fatalf("%s: expected 200 OK, got %d", url, rec.Code)
		}
		var resp struct {
			Notifications []SystemNotificationItem `json:"notifications"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
			t.Fatalf("%s: decode failed: %v", url, err)
		}
		for _, n := range resp.Notifications {
			if n.TargetScope == "radius_broadcast" || n.NotificationType == "NEW_DESTINATION" {
				t.Fatalf("%s: expected 0 radius_broadcast rows without valid GPS, got %+v", url, n)
			}
		}
	}
}
