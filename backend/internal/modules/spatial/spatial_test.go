package spatial

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/destination"
)

func setupTestRouter() *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()

	destRepo := destination.NewRepository()
	repo := NewRepository()
	service := NewService(repo, destRepo)
	rateLimiter := middleware.NewTokenBucketRateLimiter(60, 60*time.Second)
	handler := NewHandler(service, rateLimiter)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)

	return r
}

func TestSpatialSuite(t *testing.T) {
	r := setupTestRouter()

	t.Run("TC-S4-01: POST /api/v1/spatial/shunlu memfilter POI searah rute koridor (+X menit detour)", func(t *testing.T) {
		payload := []byte(`{"origin_lat":-0.9471,"origin_lng":100.4172,"destination_lat":-0.3051,"destination_lng":100.3692,"category":"rm_padang","max_detour_min":10}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/shunlu", bytes.NewBuffer(payload))
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res ShunluSearchResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to decode response: %v", err)
		}
		if len(res.ShunluPOIs) == 0 {
			t.Fatal("expected shunlu POIs along route to be returned")
		}
		if res.DetourTimeMin <= 0 {
			t.Fatalf("expected positive detour minutes, got %d", res.DetourTimeMin)
		}
	})

	t.Run("TC-S4-02: GET /api/v1/destinations/:id/micro-map mengembalikan peta mikro kawasan & walkway GeoJSON", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/destinations/dest-001/micro-map", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var body map[string]interface{}
		if err := json.Unmarshal(rec.Body.Bytes(), &body); err != nil {
			t.Fatalf("failed to parse JSON: %v", err)
		}
		if body["destination_id"] != "dest-001" {
			t.Fatalf("expected destination_id=dest-001, got %v", body["destination_id"])
		}
		if body["walkway_geojson"] == "" {
			t.Fatal("expected non-empty walkway_geojson")
		}
	})

	t.Run("TC-S4-03: POST /api/v1/spatial/audio-trigger-check memicu narasi otomatis <=15m", func(t *testing.T) {
		payload := []byte(`{"destination_id":"dest-001","user_lat":-0.1025,"user_lng":100.6725}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/audio-trigger-check", bytes.NewBuffer(payload))
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res AudioTriggerCheckResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.TriggerStatus != "AUTO_PLAY_ACTIVE" {
			t.Fatalf("expected AUTO_PLAY_ACTIVE within 15m radius, got %s", res.TriggerStatus)
		}
		if res.MatchedCount == 0 {
			t.Fatal("expected at least 1 triggered story")
		}
	})

	t.Run("TC-S4-04: GET /api/v1/spatial/hazards mendeteksi pengguna di zona bahaya Sitinjau Lauik", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/hazards?lat=-0.9465&lng=100.5180", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var res LiveHazardsResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if !res.UserInHazardZone {
			t.Fatal("expected user_in_hazard_zone=true at Sitinjau Lauik coordinates")
		}
		if res.FE1ActiveWarningBanner == nil {
			t.Fatal("expected active warning banner to be populated")
		}
	})

	t.Run("TC-S4-05: POST /api/v1/admin/hazards/trigger RBAC & aktivasi status siaga", func(t *testing.T) {
		payload := []byte(`{
			"corridor_code": "LEMBAH-ANAI",
			"severity": "Siaga",
			"hazard_type": "Debit Air Sungai Batang Anai Naik",
			"weather_status": "Hujan Deras di Hulu Singgalang",
			"message": "SIAGA LEMBAH ANAI: Arus dialihkan via Malalak.",
			"triggered_by_admin": "Command Center FS-1"
		}`)

		// 401 Unauthorized tanpa token
		reqAnon := httptest.NewRequest(http.MethodPost, "/api/v1/admin/hazards/trigger", bytes.NewBuffer(payload))
		recAnon := httptest.NewRecorder()
		r.ServeHTTP(recAnon, reqAnon)
		if recAnon.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized, got %d", recAnon.Code)
		}

		// 403 Forbidden untuk tourist
		reqTourist := httptest.NewRequest(http.MethodPost, "/api/v1/admin/hazards/trigger", bytes.NewBuffer(payload))
		reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		recTourist := httptest.NewRecorder()
		r.ServeHTTP(recTourist, reqTourist)
		if recTourist.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden, got %d", recTourist.Code)
		}

		// 200 OK untuk Admin Dispar
		reqAdmin := httptest.NewRequest(http.MethodPost, "/api/v1/admin/hazards/trigger", bytes.NewBuffer(payload))
		reqAdmin.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqAdmin.Header.Set("Content-Type", "application/json")
		recAdmin := httptest.NewRecorder()
		r.ServeHTTP(recAdmin, reqAdmin)
		if recAdmin.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", recAdmin.Code, recAdmin.Body.String())
		}
	})

	t.Run("TC-S4-06: POST /api/v1/spatial/sos memancarkan sinyal darurat SOS GPS", func(t *testing.T) {
		payload := []byte(`{
			"tourist_name": "Uda Fauzan & Keluarga",
			"phone_number": "+62811665544",
			"emergency_type": "Kendaraan Mogok di Tanjakan Curam",
			"latitude": -0.9460,
			"longitude": 100.5175,
			"battery_percent": 19,
			"passengers_count": 4,
			"notes": "Posisi 150m sebelum tikungan Panorama 1 Sitinjau Lauik."
		}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/sos", bytes.NewBuffer(payload))
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for SOS dispatch, got %d: %s", rec.Code, rec.Body.String())
		}

		var res SOSEmergencyResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.Status != "sos_dispatched" {
			t.Fatalf("expected status=sos_dispatched, got %s", res.Status)
		}
		if res.SOSSignal.ETARescueMinutes <= 0 {
			t.Fatalf("expected positive ETA rescue minutes, got %d", res.SOSSignal.ETARescueMinutes)
		}
	})

	t.Run("TC-S4-07: Proteksi Token Bucket Rate Limiting (429 Too Many Requests) pada SOS burst", func(t *testing.T) {
		payload := []byte(`{"latitude": -0.9460, "longitude": 100.5175}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/sos", bytes.NewBuffer(payload))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("X-Simulate-RateLimit", "burst")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusTooManyRequests {
			t.Fatalf("expected 429 Too Many Requests, got %d", rec.Code)
		}
	})

	t.Run("TC-S4-08: GET /api/v1/admin/sos monitoring antrean sinyal SOS", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/admin/sos", nil)
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", rec.Code)
		}

		var res map[string]interface{}
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res["status"] != "ok" {
			t.Fatalf("expected status=ok, got %v", res["status"])
		}
	})

	t.Run("TC-S4-09: POST /api/v1/spatial/navigation-telemetry anti-fake dwell time", func(t *testing.T) {
		// Dwell time < 10m -> 422 Unprocessable Entity
		passBy := []byte(`{"destination_id":"dest-002","dwell_time_minutes":4,"is_repeat_visit":false}`)
		reqPass := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/navigation-telemetry", bytes.NewBuffer(passBy))
		reqPass.Header.Set("Content-Type", "application/json")
		recPass := httptest.NewRecorder()
		r.ServeHTTP(recPass, reqPass)

		if recPass.Code != http.StatusUnprocessableEntity {
			t.Fatalf("expected 422 Unprocessable Entity, got %d", recPass.Code)
		}

		// Dwell time >= 10m -> 200 OK
		valid := []byte(`{"destination_id":"dest-001","dwell_time_minutes":120,"is_repeat_visit":true}`)
		reqValid := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/navigation-telemetry", bytes.NewBuffer(valid))
		reqValid.Header.Set("Content-Type", "application/json")
		recValid := httptest.NewRecorder()
		r.ServeHTTP(recValid, reqValid)

		if recValid.Code != http.StatusOK {
			t.Fatalf("expected 200 OK for valid dwell time, got %d", recValid.Code)
		}
	})

	t.Run("TC-S4-11: GET /api/v1/spatial/emergency-contacts memuat kontak BPBD, PMI, Damkar & Pos SAR Sumbar", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/emergency-contacts", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res EmergencyContactsResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.Total < 4 {
			t.Fatalf("expected at least 4 emergency contacts, got %d", res.Total)
		}

		hasBPBD := false
		for _, c := range res.Contacts {
			if c.ID == "emg-005" || c.ID == "emg-006" || c.PhoneNumber == "085269380950" || c.PhoneNumber == "085355157883" {
				t.Fatalf("unexpected removed emergency contact still present: %+v", c)
			}
			if c.PhoneNumber == "(0751) 890721" || c.PhoneNumber == "08116606113" {
				hasBPBD = true
			}
		}
		if !hasBPBD {
			t.Fatal("expected real official disaster phone number to be present in emergency contacts")
		}
	})

	t.Run("TC-S4-12: POST /api/v1/spatial/sos mendukung Offline Sync dan Idempotency", func(t *testing.T) {
		payload := []byte(`{
			"sos_code": "SOS-OFFLINE-TEST-999",
			"is_offline_sync": true,
			"tourist_name": "Rombongan Malalak",
			"phone_number": "081234567890",
			"emergency_type": "Longsor Tebing Menutup Jalan",
			"latitude": -0.3200,
			"longitude": 100.2200,
			"battery_percent": 14,
			"passengers_count": 3
		}`)

		// First sync dispatch
		req1 := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/sos", bytes.NewBuffer(payload))
		req1.Header.Set("Content-Type", "application/json")
		rec1 := httptest.NewRecorder()
		r.ServeHTTP(rec1, req1)

		if rec1.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on first offline SOS sync, got %d: %s", rec1.Code, rec1.Body.String())
		}

		var res1 SOSEmergencyResponse
		_ = json.Unmarshal(rec1.Body.Bytes(), &res1)
		if !res1.SOSSignal.IsOfflineSync {
			t.Fatal("expected is_offline_sync=true")
		}
		if res1.SOSSignal.SOSCode != "SOS-OFFLINE-TEST-999" {
			t.Fatalf("expected preserved offline sos_code, got %s", res1.SOSSignal.SOSCode)
		}

		// Second sync attempt with the same sos_code (Idempotent test)
		req2 := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/sos", bytes.NewBuffer(payload))
		req2.Header.Set("Content-Type", "application/json")
		rec2 := httptest.NewRecorder()
		r.ServeHTTP(rec2, req2)

		if rec2.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on idempotent resend, got %d", rec2.Code)
		}
		var res2 SOSEmergencyResponse
		_ = json.Unmarshal(rec2.Body.Bytes(), &res2)
		if res2.SOSSignal.ID != res1.SOSSignal.ID {
			t.Fatalf("expected same signal ID for idempotent sync, got %s vs %s", res2.SOSSignal.ID, res1.SOSSignal.ID)
		}
	})

	t.Run("TC-S4-13: GET /api/v1/spatial/emergency-contacts menyediakan protokol panggilan suara darurat 112 & 110", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/emergency-contacts", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res EmergencyContactsResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.EmergencyCall == nil {
			t.Fatal("expected emergency_call to be present")
		}
		if res.EmergencyCall.NationalEmergency != "112" || res.EmergencyCall.Police != "110" {
			t.Fatalf("expected national emergency 112 and police 110, got %+v", res.EmergencyCall)
		}
		if res.EmergencyCall.BPBDSumbar != "(0751) 890721" {
			t.Fatalf("expected BPBD Sumbar (0751) 890721, got %s", res.EmergencyCall.BPBDSumbar)
		}
	})

	t.Run("TC-S4-14: Parser RSS ANTARA Sumbar Pariwisata & Endpoint GET /api/v1/spatial/news (Cache 15 Menit)", func(t *testing.T) {
		// 1. Uji parser XML dengan format nyata https://sumbar.antaranews.com/rss/pariwisata.xml
		sampleXML := []byte(`<?xml version="1.0" encoding="UTF-8"?>
<rss xmlns:content="http://purl.org/rss/1.0/modules/content/" version="2.0">
  <channel>
    <title>Antara Sumatera Barat - Pariwisata</title>
    <item>
      <title>Irman Gusman: sektor pariwisata jadi pemulihan ekonomi Sumbar pascabencana</title>
      <link>https://sumbar.antaranews.com/berita/755301/irman-gusman-sektor-pariwisata</link>
      <pubDate>Wed, 01 Apr 2026 21:13:27 +0700</pubDate>
      <description><![CDATA[<img src="https://img.antaranews.com/cache/800x533/2026/04/01/test.jpeg" align="left" >Senator RI asal Sumatera Barat menegaskan pariwisata jadi penggerak ekonomi.]]></description>
      <content:encoded><![CDATA[Senator RI asal Sumatera Barat menegaskan pariwisata jadi penggerak ekonomi pascabencana.]]></content:encoded>
      <enclosure length="25000" type="image/jpeg" url="https://img.antaranews.com/cache/800x533/2026/04/01/test.jpeg"/>
    </item>
  </channel>
</rss>`)

		parsedItems, err := ParseAntaraPariwisataRSS(sampleXML)
		if err != nil {
			t.Fatalf("ParseAntaraPariwisataRSS failed: %v", err)
		}
		if len(parsedItems) != 1 {
			t.Fatalf("expected 1 parsed RSS item, got %d", len(parsedItems))
		}
		if parsedItems[0].PortalDomain != "sumbar.antaranews.com" {
			t.Fatalf("expected portal_domain sumbar.antaranews.com, got %s", parsedItems[0].PortalDomain)
		}
		if parsedItems[0].ImageURL != "https://img.antaranews.com/cache/800x533/2026/04/01/test.jpeg" {
			t.Fatalf("expected enclosure image_url extracted, got %s", parsedItems[0].ImageURL)
		}

		// 2. GET /api/v1/spatial/news harus mengembalikan rss_feed & cache_ttl_minutes = 15
		req := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/news", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET /spatial/news, got %d: %s", rec.Code, rec.Body.String())
		}

		var res struct {
			Status          string               `json:"status"`
			RSSFeed         string               `json:"rss_feed"`
			CacheTTLMinutes int                  `json:"cache_ttl_minutes"`
			Sources         []string             `json:"sources"`
			Total           int                  `json:"total"`
			News            []models.SosNewsItem `json:"news"`
		}
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to parse news response: %v", err)
		}
		if res.RSSFeed != AntaraSumbarPariwisataRSSURL {
			t.Fatalf("expected rss_feed %s, got %s", AntaraSumbarPariwisataRSSURL, res.RSSFeed)
		}
		if res.CacheTTLMinutes != 15 {
			t.Fatalf("expected cache_ttl_minutes 15, got %d", res.CacheTTLMinutes)
		}
		if res.Total < 1 {
			t.Fatalf("expected at least 1 news item, got %d", res.Total)
		}
		for _, item := range res.News {
			if item.PortalDomain != "sumbar.antaranews.com" {
				t.Fatalf("expected only sumbar.antaranews.com items, got %s", item.PortalDomain)
			}
		}
	})

	t.Run("TC-S4-15: Parser BMKG Nowcast RSS (Filter Sumbar) + Auto-Sync ke 4 Koridor Ekstrem & GET /spatial/bmkg-alerts", func(t *testing.T) {
		sampleBMKGXML := []byte(`<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0">
  <channel>
    <title>Peringatan Dini Cuaca BMKG</title>
    <item>
      <title>Hujan Lebat disertai Petir di Jambi</title>
      <link>https://www.bmkg.go.id/alerts/nowcast/id/CJI20261201004_alert.xml</link>
      <description>Hujan lebat disertai petir di wilayah Jambi, khususnya di BAJUBANG.</description>
      <author>cuaca.ekstrem@bmkg.go.id (BMKG)</author>
      <guid>jambi-001</guid>
      <pubDate>Tue, 01 Dec 2026 14:26:00 +0700</pubDate>
    </item>
    <item>
      <title>Hujan Lebat disertai Petir di Sumatera Barat</title>
      <link>https://www.bmkg.go.id/alerts/nowcast/id/CSB20261201001_alert.xml</link>
      <description>Hujan lebat disertai petir akan terjadi di sebagian wilayah Sumatera Barat, khususnya di LUBUK KILANGAN, X KOTO, HARAU, MATUR. Kondisi diperkirakan dapat berlangsung hingga 01 December 2026, 17:30 WIB.</description>
      <author>cuaca.ekstrem@bmkg.go.id (BMKG)</author>
      <guid>sumbar-001</guid>
      <pubDate>Tue, 01 Dec 2026 14:30:00 +0700</pubDate>
    </item>
  </channel>
</rss>`)

		parsed, err := ParseBMKGNowcastRSS(sampleBMKGXML)
		if err != nil {
			t.Fatalf("ParseBMKGNowcastRSS failed: %v", err)
		}
		if len(parsed) != 2 {
			t.Fatalf("expected 2 alerts, got %d", len(parsed))
		}
		if parsed[0].IsSumbar {
			t.Fatal("expected Jambi alert IsSumbar=false")
		}
		if !parsed[1].IsSumbar || parsed[1].Severity != "Siaga" {
			t.Fatalf("expected Sumbar alert IsSumbar=true & Severity=Siaga, got %+v", parsed[1])
		}
		if parsed[1].AffectedAreas == "" || parsed[1].ValidUntil == "" {
			t.Fatalf("expected affected_areas & valid_until extracted, got %+v", parsed[1])
		}

		// Uji Auto-Sync ke 4 Koridor Ekstrem
		corridors := SeedHazardAlerts()
		upgraded, count := ApplyBMKGAlertsToCorridors(corridors, []BMKGNowcastAlert{parsed[1]})
		if count < 4 {
			t.Fatalf("expected all 4 corridors matched & upgraded by BMKG Sumbar alert, got %d", count)
		}
		if !bytes.Contains([]byte(upgraded[0].TriggeredByAdmin), []byte("BMKG Nowcast")) {
			t.Fatalf("expected corridor triggered_by_admin updated to BMKG Nowcast, got %s", upgraded[0].TriggeredByAdmin)
		}

		// Uji Endpoint HTTP GET /api/v1/spatial/bmkg-alerts
		req := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/bmkg-alerts", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)
		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on GET /spatial/bmkg-alerts, got %d: %s", rec.Code, rec.Body.String())
		}
		var resp BMKGNowcastResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &resp); err != nil {
			t.Fatalf("failed to decode BMKG response: %v", err)
		}
		if resp.RSSFeed != BMKGNowcastRSSURL || resp.CacheTTLMinutes != 5 {
			t.Fatalf("unexpected BMKG metadata: %+v", resp)
		}
	})

	t.Run("TC-S4-16: Perpindahan Otomatis Peringatan BMKG ke Beranda saat Status DARURAT (RSS Ekstrem, Simulasi, & Override Admin)", func(t *testing.T) {
		// 1. Uji klasifikasi otomatis: cuaca ekstrem -> Darurat (IsEmergency=true), hujan lebat biasa -> Siaga (IsEmergency=false)
		sevExt, isEmergExt := ClassifyBMKGSeverity("Hujan Sangat Lebat disertai Angin Kencang di Sumatera Barat", "Potensi banjir bandang dan longsor di Lembah Anai.")
		if sevExt != "Darurat" || !isEmergExt {
			t.Fatalf("expected extreme BMKG alert classified as Darurat/IsEmergency=true, got sev=%s emerg=%v", sevExt, isEmergExt)
		}
		sevNorm, isEmergNorm := ClassifyBMKGSeverity("Hujan Lebat disertai Petir di Sumatera Barat", "Berpotensi terjadi hujan lebat lokal.")
		if sevNorm != "Siaga" || isEmergNorm {
			t.Fatalf("expected standard heavy rain classified as Siaga/IsEmergency=false, got sev=%s emerg=%v", sevNorm, isEmergNorm)
		}

		// Pastikan override & cache BMKG bersih deterministik (tidak bergantung kondisi cuaca live eksternal saat CI/test)
		bmkgCacheMu.Lock()
		prevAlerts := bmkgCachedAlerts
		prevSynced := bmkgLastSyncedAt
		bmkgCachedAlerts = []BMKGNowcastAlert{}
		bmkgLastSyncedAt = time.Now()
		bmkgCacheMu.Unlock()

		SetBMKGEmergencyOverride(BMKGEmergencyOverrideRequest{Active: false})
		t.Cleanup(func() {
			SetBMKGEmergencyOverride(BMKGEmergencyOverrideRequest{Active: false})
			bmkgCacheMu.Lock()
			bmkgCachedAlerts = prevAlerts
			bmkgLastSyncedAt = prevSynced
			bmkgCacheMu.Unlock()
		})

		// 2. Uji kondisi normal/non-Darurat pada /spatial/bmkg-alerts/home-banner -> tetap di hazard_sos
		reqNormal := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/bmkg-alerts/home-banner", nil)
		recNormal := httptest.NewRecorder()
		r.ServeHTTP(recNormal, reqNormal)
		if recNormal.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on home-banner, got %d", recNormal.Code)
		}
		var normalRes struct {
			IsEmergency      bool                     `json:"is_emergency"`
			DisplayPlacement string                   `json:"display_placement"`
			ShowOnHome       bool                     `json:"show_on_home"`
			ShowOnHazardPage bool                     `json:"show_on_hazard_page"`
			Banner           *BMKGHomeEmergencyBanner `json:"home_emergency_banner"`
		}
		_ = json.Unmarshal(recNormal.Body.Bytes(), &normalRes)
		if normalRes.IsEmergency || normalRes.DisplayPlacement != "hazard_sos" || normalRes.ShowOnHome || !normalRes.ShowOnHazardPage {
			t.Fatalf("expected non-emergency placement hazard_sos, got %+v", normalRes)
		}

		// 3. Uji simulasi darurat (?simulate_emergency=true) -> pindah eksklusif ke Beranda (home_beranda)
		reqSim := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/bmkg-alerts/home-banner?simulate_emergency=true", nil)
		recSim := httptest.NewRecorder()
		r.ServeHTTP(recSim, reqSim)
		if recSim.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on simulated emergency home-banner, got %d", recSim.Code)
		}
		var simRes struct {
			SumbarStatus     string                   `json:"sumbar_status"`
			IsEmergency      bool                     `json:"is_emergency"`
			DisplayPlacement string                   `json:"display_placement"`
			ShowOnHome       bool                     `json:"show_on_home"`
			ShowOnHazardPage bool                     `json:"show_on_hazard_page"`
			Banner           *BMKGHomeEmergencyBanner `json:"home_emergency_banner"`
		}
		_ = json.Unmarshal(recSim.Body.Bytes(), &simRes)
		if simRes.SumbarStatus != "DARURAT_BMKG" || !simRes.IsEmergency || simRes.DisplayPlacement != "home_beranda" || !simRes.ShowOnHome || simRes.ShowOnHazardPage {
			t.Fatalf("expected exclusive home_beranda placement during emergency, got %+v", simRes)
		}
		if simRes.Banner == nil || !simRes.Banner.Visible || simRes.Banner.ThemeColor != "#DC2626" {
			t.Fatalf("expected visible red home_emergency_banner, got %+v", simRes.Banner)
		}

		// 4. Uji Override Admin (401 tanpa token, 200 dengan TokenAdminDispar -> pindah ke home_beranda lalu nonaktifkan kembali)
		overrideBody := []byte(`{"active":true,"title":"DARURAT GALODO LEMBAH ANAI","affected_areas":"Tanah Datar, Padang Panjang"}`)
		reqUnauth := httptest.NewRequest(http.MethodPost, "/api/v1/admin/spatial/bmkg-emergency", bytes.NewReader(overrideBody))
		reqUnauth.Header.Set("Content-Type", "application/json")
		recUnauth := httptest.NewRecorder()
		r.ServeHTTP(recUnauth, reqUnauth)
		if recUnauth.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized without admin token, got %d", recUnauth.Code)
		}

		reqAdminOn := httptest.NewRequest(http.MethodPost, "/api/v1/admin/spatial/bmkg-emergency", bytes.NewReader(overrideBody))
		reqAdminOn.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqAdminOn.Header.Set("Content-Type", "application/json")
		recAdminOn := httptest.NewRecorder()
		r.ServeHTTP(recAdminOn, reqAdminOn)
		if recAdminOn.Code != http.StatusOK {
			t.Fatalf("expected 200 OK activating BMKG emergency override, got %d: %s", recAdminOn.Code, recAdminOn.Body.String())
		}

		// Verifikasi GET /spatial/bmkg-alerts otomatis berpindah ke home_beranda
		reqAfterOn := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/bmkg-alerts", nil)
		recAfterOn := httptest.NewRecorder()
		r.ServeHTTP(recAfterOn, reqAfterOn)
		var afterOn BMKGNowcastResponse
		_ = json.Unmarshal(recAfterOn.Body.Bytes(), &afterOn)
		if afterOn.SumbarStatus != "DARURAT_BMKG" || afterOn.DisplayPlacement != "home_beranda" || !afterOn.ShowOnHome || afterOn.ShowOnHazardPage || !afterOn.AdminOverrideActive {
			t.Fatalf("expected BMKG alerts moved to home_beranda after admin override, got %+v", afterOn)
		}

		// Matikan kembali override -> kembali ke hazard_sos
		reqAdminOff := httptest.NewRequest(http.MethodPost, "/api/v1/admin/spatial/bmkg-emergency", bytes.NewReader([]byte(`{"active":false}`)))
		reqAdminOff.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqAdminOff.Header.Set("Content-Type", "application/json")
		recAdminOff := httptest.NewRecorder()
		r.ServeHTTP(recAdminOff, reqAdminOff)
		if recAdminOff.Code != http.StatusOK {
			t.Fatalf("expected 200 OK deactivating BMKG emergency override, got %d", recAdminOff.Code)
		}
		reqAfterOff := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/bmkg-alerts", nil)
		recAfterOff := httptest.NewRecorder()
		r.ServeHTTP(recAfterOff, reqAfterOff)
		var afterOff BMKGNowcastResponse
		_ = json.Unmarshal(recAfterOff.Body.Bytes(), &afterOff)
		if afterOff.DisplayPlacement != "hazard_sos" || afterOff.ShowOnHome || !afterOff.ShowOnHazardPage || afterOff.AdminOverrideActive {
			t.Fatalf("expected BMKG alerts restored to hazard_sos after deactivation, got %+v", afterOff)
		}
	})

	t.Run("TC-S4-17: Admin CRUD Kontak Darurat (is_active false + include_inactive + delete) & Update Status SOS", func(t *testing.T) {
		// 1. Tambah kontak darurat dalam kondisi nonaktif (is_active=false)
		contactPayload := []byte(`{
			"id": "emg-test-sync",
			"agency_name": "Posko Uji Sinkronisasi",
			"agency_type": "BPBD",
			"phone_number": "0751999888",
			"city": "Kota Padang",
			"is_active": false
		}`)
		reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/spatial/emergency-contacts", bytes.NewReader(contactPayload))
		reqCreate.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqCreate.Header.Set("Content-Type", "application/json")
		recCreate := httptest.NewRecorder()
		r.ServeHTTP(recCreate, reqCreate)
		if recCreate.Code != http.StatusOK {
			t.Fatalf("expected 200 OK creating emergency contact, got %d: %s", recCreate.Code, recCreate.Body.String())
		}

		// 2. Endpoint publik (tanpa include_inactive) tidak boleh menampilkan kontak nonaktif
		reqPub := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/emergency-contacts", nil)
		recPub := httptest.NewRecorder()
		r.ServeHTTP(recPub, reqPub)
		var pubRes EmergencyContactsResponse
		_ = json.Unmarshal(recPub.Body.Bytes(), &pubRes)
		for _, c := range pubRes.Contacts {
			if c.ID == "emg-test-sync" {
				t.Fatalf("expected inactive contact emg-test-sync to be hidden from public list")
			}
		}

		// 3. Endpoint admin (?include_inactive=true) harus menampilkan kontak nonaktif
		reqAdminList := httptest.NewRequest(http.MethodGet, "/api/v1/spatial/emergency-contacts?include_inactive=true", nil)
		recAdminList := httptest.NewRecorder()
		r.ServeHTTP(recAdminList, reqAdminList)
		var adminListRes EmergencyContactsResponse
		_ = json.Unmarshal(recAdminList.Body.Bytes(), &adminListRes)
		foundInactive := false
		for _, c := range adminListRes.Contacts {
			if c.ID == "emg-test-sync" && !c.IsActive {
				foundInactive = true
				break
			}
		}
		if !foundInactive {
			t.Fatalf("expected inactive contact emg-test-sync to appear with include_inactive=true")
		}

		// 4. Hapus kontak uji -> harus benar-benar terhapus
		reqDel := httptest.NewRequest(http.MethodDelete, "/api/v1/spatial/emergency-contacts/emg-test-sync", nil)
		reqDel.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recDel := httptest.NewRecorder()
		r.ServeHTTP(recDel, reqDel)
		if recDel.Code != http.StatusOK {
			t.Fatalf("expected 200 OK deleting emergency contact, got %d: %s", recDel.Code, recDel.Body.String())
		}
	})
}

func TestAntaraRSS_NoDuplicateItemsOnRepeatedParse(t *testing.T) {
	dupXML := []byte(`<?xml version="1.0" encoding="UTF-8"?>
<rss version="2.0"><channel>
  <title>Antara Sumatera Barat</title>
  <item><title>Festival Danau Singkarak 2026</title><link>https://sumbar.antaranews.com/berita/1</link><description>Acara wisata Sumbar.</description></item>
  <item><title>Festival Danau Singkarak 2026</title><link>https://sumbar.antaranews.com/berita/1</link><description>Acara wisata Sumbar.</description></item>
  <item><title>Wisata Lembah Harau Ramai Pengunjung</title><link>https://sumbar.antaranews.com/berita/2</link><description>Kunjungan meningkat.</description></item>
</channel></rss>`)

	items, err := ParseAntaraPariwisataRSS(dupXML)
	if err != nil {
		t.Fatalf("ParseAntaraPariwisataRSS error: %v", err)
	}
	if len(items) != 2 {
		t.Fatalf("expected 2 deduplicated RSS items, got %d", len(items))
	}
}
