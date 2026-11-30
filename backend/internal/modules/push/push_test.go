package push

import (
	"bytes"
	"encoding/json"
	"net/http"
	"net/http/httptest"
	"testing"

	"github.com/LuthfiaHasan/WISGO/backend/internal/config"
	"github.com/gin-gonic/gin"
)

func setupPushTestRouter(repo Repository) *gin.Engine {
	gin.SetMode(gin.TestMode)
	r := gin.New()
	svc := NewService(repo, nil, 200.0)
	h := NewHandler(svc)
	api := r.Group("/api/v1")
	h.RegisterRoutes(api)
	return r
}

func postDeviceRegister(t *testing.T, router *gin.Engine, payload map[string]interface{}, bearerToken string) *httptest.ResponseRecorder {
	t.Helper()
	body, err := json.Marshal(payload)
	if err != nil {
		t.Fatalf("gagal marshal payload: %v", err)
	}
	req := httptest.NewRequest(http.MethodPost, "/api/v1/devices/register", bytes.NewReader(body))
	req.Header.Set("Content-Type", "application/json")
	if bearerToken != "" {
		req.Header.Set("Authorization", "Bearer "+bearerToken)
	}
	rec := httptest.NewRecorder()
	router.ServeHTTP(rec, req)
	return rec
}

func TestDeviceRegister_AndRadiusFiltering(t *testing.T) {
	repo := NewRepository()
	router := setupPushTestRouter(repo)

	// 1. Guest Android device in Padang (-0.9471, 100.4172) -> 200 OK
	recPadang := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-android-padang",
		"fcm_token": "fcm-token-padang-v1",
		"platform":  "android",
		"latitude":  -0.9471,
		"longitude": 100.4172,
	}, "")
	if recPadang.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for Padang guest device, got %d: %s", recPadang.Code, recPadang.Body.String())
	}

	// 2. Android device in Banda Aceh (5.5483, 95.3238) -> 200 OK
	recAceh := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-android-aceh",
		"fcm_token": "fcm-token-aceh-v1",
		"platform":  "android",
		"latitude":  5.5483,
		"longitude": 95.3238,
	}, "")
	if recAceh.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for Banda Aceh device, got %d: %s", recAceh.Code, recAceh.Body.String())
	}

	// 2b. Non-Android device & opted-out Android device in Padang -> both excluded from Android push targets
	recIOS := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-ios-padang",
		"fcm_token": "fcm-token-ios-v1",
		"platform":  "ios",
		"latitude":  -0.9471,
		"longitude": 100.4172,
	}, "")
	if recIOS.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for iOS device, got %d: %s", recIOS.Code, recIOS.Body.String())
	}
	recOptOut := postDeviceRegister(t, router, map[string]interface{}{
		"device_id":             "dev-android-optout",
		"fcm_token":             "fcm-token-optout-v1",
		"platform":              "android",
		"latitude":              -0.9471,
		"longitude":             100.4172,
		"notifications_enabled": false,
	}, "")
	if recOptOut.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for opted-out device, got %d: %s", recOptOut.Code, recOptOut.Body.String())
	}

	// 3. Upsert same Padang device_id with valid Bearer token -> links user_id ("usr-padang") without duplicate row
	recLink := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-android-padang",
		"fcm_token": "fcm-token-padang-v2",
		"platform":  "android",
	}, "jwt-wisgo-usr-padang-1795683000")
	if recLink.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on upsert with Bearer token, got %d: %s", recLink.Code, recLink.Body.String())
	}

	var linkResp struct {
		Status string      `json:"status"`
		Data   DeviceToken `json:"data"`
	}
	if err := json.Unmarshal(recLink.Body.Bytes(), &linkResp); err != nil {
		t.Fatalf("gagal decode response upsert: %v", err)
	}
	if linkResp.Status != "success" {
		t.Fatalf("expected status=success, got %q", linkResp.Status)
	}
	if linkResp.Data.UserID != "usr-padang" {
		t.Fatalf("expected linked user_id=usr-padang, got %q", linkResp.Data.UserID)
	}
	if linkResp.Data.FCMToken != "fcm-token-padang-v2" {
		t.Fatalf("expected updated fcm_token=fcm-token-padang-v2, got %q", linkResp.Data.FCMToken)
	}
	if !linkResp.Data.NotificationsEnabled {
		t.Fatalf("expected notifications_enabled=true by default")
	}

	// 4. FindActiveAndroidWithinRadius(-0.1023, 100.6728, 200) -> returns ONLY Padang device (< 200 km), excludes Banda Aceh
	targets, err := repo.FindActiveAndroidWithinRadius(-0.1023, 100.6728, 200)
	if err != nil {
		t.Fatalf("FindActiveAndroidWithinRadius gagal: %v", err)
	}
	if len(targets) != 1 {
		t.Fatalf("expected exactly 1 target (Padang only, no duplicate), got %d: %+v", len(targets), targets)
	}
	if targets[0].DeviceID != "dev-android-padang" {
		t.Fatalf("expected target dev-android-padang, got %s", targets[0].DeviceID)
	}
	if targets[0].UserID != "usr-padang" {
		t.Fatalf("expected target user_id=usr-padang, got %s", targets[0].UserID)
	}
	if targets[0].FCMToken != "fcm-token-padang-v2" {
		t.Fatalf("expected updated token fcm-token-padang-v2, got %s", targets[0].FCMToken)
	}
	if targets[0].DistanceKm <= 0 || targets[0].DistanceKm >= 200 {
		t.Fatalf("expected Padang distance in (0, 200) km, got %v", targets[0].DistanceKm)
	}

	// 5. Missing device_id or fcm_token -> 400 Bad Request
	recNoDevice := postDeviceRegister(t, router, map[string]interface{}{
		"fcm_token": "fcm-only",
		"platform":  "android",
	}, "")
	if recNoDevice.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 Bad Request for missing device_id, got %d: %s", recNoDevice.Code, recNoDevice.Body.String())
	}

	recNoToken := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-no-token",
		"platform":  "android",
	}, "")
	if recNoToken.Code != http.StatusBadRequest {
		t.Fatalf("expected 400 Bad Request for missing fcm_token, got %d: %s", recNoToken.Code, recNoToken.Body.String())
	}
}

func TestDeviceRegister_NullOrZeroCoordinatesExcludedFromRadius(t *testing.T) {
	repo := NewRepository()
	router := setupPushTestRouter(repo)

	// 1a. Register device with explicit (0, 0) coordinates -> 200 OK, stored with nil coordinates
	recZero := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-zero-coords",
		"fcm_token": "fcm-zero-coords",
		"platform":  "android",
		"latitude":  0,
		"longitude": 0,
	}, "")
	if recZero.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for (0,0) coordinates, got %d: %s", recZero.Code, recZero.Body.String())
	}
	var zeroResp struct {
		Data DeviceToken `json:"data"`
	}
	if err := json.Unmarshal(recZero.Body.Bytes(), &zeroResp); err != nil {
		t.Fatalf("gagal decode response zero coords: %v", err)
	}
	if zeroResp.Data.LastLat != nil || zeroResp.Data.LastLng != nil {
		t.Fatalf("expected nil last_lat/last_lng for (0,0), got lat=%v lng=%v", zeroResp.Data.LastLat, zeroResp.Data.LastLng)
	}

	// 1b. Register another device with omitted lat/lng -> 200 OK
	recOmitted := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-omitted-coords",
		"fcm_token": "fcm-omitted-coords",
		"platform":  "android",
	}, "")
	if recOmitted.Code != http.StatusOK {
		t.Fatalf("expected 200 OK for omitted coordinates, got %d: %s", recOmitted.Code, recOmitted.Body.String())
	}

	// 2. FindActiveAndroidWithinRadius(0, 0, 200) -> returns 0 targets (Null Island never matched)
	targets, err := repo.FindActiveAndroidWithinRadius(0, 0, 200)
	if err != nil {
		t.Fatalf("FindActiveAndroidWithinRadius gagal: %v", err)
	}
	if len(targets) != 0 {
		t.Fatalf("expected 0 targets at Null Island (0,0), got %d: %+v", len(targets), targets)
	}
}

func TestRepository_DisableTokensAndBroadcasts(t *testing.T) {
	repo := NewRepository()
	lat, lng := -0.9471, 100.4172
	_, err := repo.UpsertDevice(DeviceToken{
		DeviceID:             "dev-disable-1",
		FCMToken:             "tok-stale-1",
		Platform:             "android",
		LastLat:              &lat,
		LastLng:              &lng,
		NotificationsEnabled: true,
	})
	if err != nil {
		t.Fatalf("UpsertDevice gagal: %v", err)
	}

	if err := repo.DisableTokens([]string{"tok-stale-1"}); err != nil {
		t.Fatalf("DisableTokens gagal: %v", err)
	}
	targets, err := repo.FindActiveAndroidWithinRadius(-0.9471, 100.4172, 200)
	if err != nil {
		t.Fatalf("FindActiveAndroidWithinRadius gagal: %v", err)
	}
	if len(targets) != 0 {
		t.Fatalf("expected disabled token excluded, got %d targets", len(targets))
	}

	if err := repo.SaveRadiusBroadcast(RadiusNotificationRecord{
		NotificationType: "NEW_DESTINATION",
		Title:            "Destinasi Baru: Lembah Harau",
		Message:          "Tebing granit baru telah diverifikasi",
		ReferenceID:      "dest-001",
		TargetScope:      "radius_broadcast",
		TargetLat:        -0.1023,
		TargetLng:        100.6728,
		RadiusKm:         200,
	}); err != nil {
		t.Fatalf("SaveRadiusBroadcast gagal: %v", err)
	}

	nearList, err := repo.ListRadiusBroadcasts(-0.9471, 100.4172, true)
	if err != nil || len(nearList) != 1 {
		t.Fatalf("expected 1 broadcast within radius for Padang, got len=%d err=%v", len(nearList), err)
	}
	farList, err := repo.ListRadiusBroadcasts(5.5483, 95.3238, true)
	if err != nil || len(farList) != 0 {
		t.Fatalf("expected 0 broadcasts for Banda Aceh, got len=%d err=%v", len(farList), err)
	}
	noGPSList, err := repo.ListRadiusBroadcasts(0, 0, false)
	if err != nil || len(noGPSList) != 1 {
		t.Fatalf("expected 1 recent broadcast when hasGPS=false, got len=%d err=%v", len(noGPSList), err)
	}
}

func TestConfig_PushFieldsAndRadiusClamping(t *testing.T) {
	t.Setenv("FCM_CREDENTIALS_JSON", "")
	t.Setenv("FCM_CREDENTIALS_FILE", "")
	t.Setenv("DEFAULT_NOTIFY_RADIUS_KM", "")
	cfg := config.LoadConfig()
	if cfg.DefaultNotifyRadiusKm != 200.0 {
		t.Fatalf("expected default radius 200.0, got %v", cfg.DefaultNotifyRadiusKm)
	}

	t.Setenv("DEFAULT_NOTIFY_RADIUS_KM", "5")
	cfgLow := config.LoadConfig()
	if cfgLow.DefaultNotifyRadiusKm != 10.0 {
		t.Fatalf("expected low radius clamped to 10.0, got %v", cfgLow.DefaultNotifyRadiusKm)
	}

	t.Setenv("DEFAULT_NOTIFY_RADIUS_KM", "900")
	cfgHigh := config.LoadConfig()
	if cfgHigh.DefaultNotifyRadiusKm != 500.0 {
		t.Fatalf("expected high radius clamped to 500.0, got %v", cfgHigh.DefaultNotifyRadiusKm)
	}

	t.Setenv("FCM_CREDENTIALS_JSON", `{"type":"service_account"}`)
	t.Setenv("FCM_CREDENTIALS_FILE", "/tmp/fcm.json")
	t.Setenv("DEFAULT_NOTIFY_RADIUS_KM", "150")
	cfgCustom := config.LoadConfig()
	if cfgCustom.DefaultNotifyRadiusKm != 150.0 || cfgCustom.FCMCredentialsJSON == "" || cfgCustom.FCMCredentialsFile != "/tmp/fcm.json" {
		t.Fatalf("expected custom FCM config loaded, got %+v", cfgCustom)
	}
}
