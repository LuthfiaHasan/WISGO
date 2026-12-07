package push

import (
	"bytes"
	"context"
	"crypto"
	"crypto/rand"
	"crypto/rsa"
	"crypto/sha256"
	"crypto/x509"
	"encoding/base64"
	"encoding/json"
	"encoding/pem"
	"errors"
	"io"
	"math"
	"net/http"
	"net/http/httptest"
	"strings"
	"sync"
	"sync/atomic"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/config"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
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
	padangToken, _ := middleware.SignHMACToken(map[string]interface{}{
		"sub":  "usr-padang",
		"role": "tourist",
		"exp":  time.Now().Add(1 * time.Hour).Unix(),
	}, "")
	recLink := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-android-padang",
		"fcm_token": "fcm-token-padang-v2",
		"platform":  "android",
	}, padangToken)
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

	nearList, err := repo.ListRadiusBroadcasts(-0.9471, 100.4172, true, 0)
	if err != nil || len(nearList) != 1 {
		t.Fatalf("expected 1 broadcast within radius for Padang, got len=%d err=%v", len(nearList), err)
	}
	farList, err := repo.ListRadiusBroadcasts(5.5483, 95.3238, true, 0)
	if err != nil || len(farList) != 0 {
		t.Fatalf("expected 0 broadcasts for Banda Aceh, got len=%d err=%v", len(farList), err)
	}
	noGPSList, err := repo.ListRadiusBroadcasts(0, 0, false, 0)
	if err != nil || len(noGPSList) != 0 {
		t.Fatalf("expected 0 broadcasts when hasGPS=false, got len=%d err=%v", len(noGPSList), err)
	}
}

func TestConfig_PushFieldsAndRadiusClamping(t *testing.T) {
	t.Setenv("FCM_CREDENTIALS_JSON", "")
	t.Setenv("FCM_CREDENTIALS_FILE", "")
	t.Setenv("DEFAULT_NOTIFY_RADIUS_KM", "")
	cfg := config.LoadConfig()
	if cfg.DefaultNotifyRadiusKm != 100.0 {
		t.Fatalf("expected default radius 100.0, got %v", cfg.DefaultNotifyRadiusKm)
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

type mockPushSender struct {
	configured bool
	mu         sync.Mutex
	sent       []PushMessage
	errByToken map[string]error
}

func (m *mockPushSender) IsConfigured() bool {
	return m.configured
}

func (m *mockPushSender) Send(_ context.Context, msg PushMessage) error {
	m.mu.Lock()
	m.sent = append(m.sent, msg)
	err := m.errByToken[msg.Token]
	m.mu.Unlock()
	return err
}

func generateTestServiceAccountJSON(t *testing.T, tokenURI string) (string, *rsa.PublicKey) {
	t.Helper()
	privKey, err := rsa.GenerateKey(rand.Reader, 2048)
	if err != nil {
		t.Fatalf("gagal generate RSA key: %v", err)
	}
	pkcs8Bytes, err := x509.MarshalPKCS8PrivateKey(privKey)
	if err != nil {
		t.Fatalf("gagal marshal PKCS8 key: %v", err)
	}
	pemBytes := pem.EncodeToMemory(&pem.Block{
		Type:  "PRIVATE KEY",
		Bytes: pkcs8Bytes,
	})
	creds := map[string]string{
		"type":         "service_account",
		"project_id":   "wisgo-test-proj",
		"client_email": "fcm-test@wisgo-test-proj.iam.gserviceaccount.com",
		"private_key":  string(pemBytes),
		"token_uri":    tokenURI,
	}
	raw, err := json.Marshal(creds)
	if err != nil {
		t.Fatalf("gagal marshal service account JSON: %v", err)
	}
	return string(raw), &privKey.PublicKey
}

func TestFCMClient_SignsJWTExchangesTokenAndSendsHTTPv1(t *testing.T) {
	var tokenHits atomic.Int32
	var fcmHits atomic.Int32
	var pubKey *rsa.PublicKey

	mux := http.NewServeMux()
	mux.HandleFunc("/oauth2/token", func(w http.ResponseWriter, r *http.Request) {
		tokenHits.Add(1)
		if r.Method != http.MethodPost {
			t.Errorf("expected POST to token endpoint, got %s", r.Method)
		}
		if err := r.ParseForm(); err != nil {
			t.Errorf("gagal parse form token endpoint: %v", err)
		}
		if got := r.FormValue("grant_type"); got != "urn:ietf:params:oauth:grant-type:jwt-bearer" {
			t.Errorf("unexpected grant_type: %q", got)
		}
		assertion := r.FormValue("assertion")
		parts := strings.Split(assertion, ".")
		if len(parts) != 3 {
			t.Fatalf("expected 3-segment RS256 JWT assertion, got %d segments", len(parts))
		}
		headerJSON, err := base64.RawURLEncoding.DecodeString(parts[0])
		if err != nil {
			t.Fatalf("gagal decode JWT header: %v", err)
		}
		var header map[string]string
		if err := json.Unmarshal(headerJSON, &header); err != nil {
			t.Fatalf("gagal unmarshal JWT header: %v", err)
		}
		if header["alg"] != "RS256" || header["typ"] != "JWT" {
			t.Errorf("unexpected JWT header: %+v", header)
		}
		sigBytes, err := base64.RawURLEncoding.DecodeString(parts[2])
		if err != nil {
			t.Fatalf("gagal decode JWT signature: %v", err)
		}
		digest := sha256.Sum256([]byte(parts[0] + "." + parts[1]))
		if err := rsa.VerifyPKCS1v15(pubKey, crypto.SHA256, digest[:], sigBytes); err != nil {
			t.Errorf("RS256 JWT signature verification failed: %v", err)
		}

		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"access_token":"ya29.test-fcm-token","expires_in":3600,"token_type":"Bearer"}`))
	})

	mux.HandleFunc("/v1/projects/wisgo-test-proj/messages:send", func(w http.ResponseWriter, r *http.Request) {
		fcmHits.Add(1)
		if r.Method != http.MethodPost {
			t.Errorf("expected POST to FCM endpoint, got %s", r.Method)
		}
		if got := r.Header.Get("Authorization"); got != "Bearer ya29.test-fcm-token" {
			t.Errorf("unexpected Authorization header: %q", got)
		}
		rawBody, err := io.ReadAll(r.Body)
		if err != nil {
			t.Fatalf("gagal membaca body FCM: %v", err)
		}
		if len(rawBody) >= 4096 {
			t.Errorf("FCM payload melebihi 4096 bytes: %d", len(rawBody))
		}

		var payload struct {
			Message struct {
				Token        string            `json:"token"`
				Notification map[string]string `json:"notification"`
				Data         map[string]string `json:"data"`
				Android      struct {
					Priority     string            `json:"priority"`
					Notification map[string]string `json:"notification"`
				} `json:"android"`
			} `json:"message"`
		}
		if err := json.Unmarshal(rawBody, &payload); err != nil {
			t.Fatalf("gagal unmarshal FCM payload: %v", err)
		}
		if payload.Message.Data["type"] != "new_destination" {
			t.Errorf("expected message.data.type=new_destination, got %q", payload.Message.Data["type"])
		}
		if payload.Message.Android.Notification["channel_id"] != "wisgo_new_destinations" {
			t.Errorf("expected channel_id=wisgo_new_destinations, got %q", payload.Message.Android.Notification["channel_id"])
		}
		if payload.Message.Android.Priority != "HIGH" {
			t.Errorf("expected android.priority=HIGH, got %q", payload.Message.Android.Priority)
		}

		if payload.Message.Token == "token-unregistered" {
			w.WriteHeader(http.StatusNotFound)
			_, _ = w.Write([]byte(`{"error":{"code":404,"status":"NOT_FOUND","details":[{"errorCode":"UNREGISTERED"}]}}`))
			return
		}
		if payload.Message.Token == "token-invalid-arg" {
			w.WriteHeader(http.StatusBadRequest)
			_, _ = w.Write([]byte(`{"error":{"code":400,"status":"INVALID_ARGUMENT","message":"The registration token is not a valid FCM registration token"}}`))
			return
		}

		w.Header().Set("Content-Type", "application/json")
		_, _ = w.Write([]byte(`{"name":"projects/wisgo-test-proj/messages/0:12345"}`))
	})

	srv := httptest.NewServer(mux)
	defer srv.Close()

	var credsJSON string
	credsJSON, pubKey = generateTestServiceAccountJSON(t, srv.URL+"/oauth2/token")

	client := NewFCMClient(credsJSON, "", srv.Client())
	if !client.IsConfigured() {
		t.Fatalf("expected FCMClient to be configured")
	}
	client.tokenURL = srv.URL + "/oauth2/token"
	client.endpointTemplate = srv.URL + "/v1/projects/%s/messages:send"

	msg := PushMessage{
		Token: "token-valid-1",
		Title: "Destinasi Baru: Lembah Harau",
		Body:  "Jelajahi destinasi wisata baru di Lima Puluh Kota sekarang!",
		Data: map[string]string{
			"type":           "new_destination",
			"destination_id": "dest-harau-01",
			"city_regency":   "Kabupaten Lima Puluh Kota",
			"distance_km":    "98.40",
		},
	}

	if err := client.Send(context.Background(), msg); err != nil {
		t.Fatalf("Send pertama gagal: %v", err)
	}
	if err := client.Send(context.Background(), msg); err != nil {
		t.Fatalf("Send kedua gagal: %v", err)
	}
	if got := tokenHits.Load(); got != 1 {
		t.Fatalf("expected OAuth2 token endpoint hit count == 1 (cached), got %d", got)
	}
	if got := fcmHits.Load(); got != 2 {
		t.Fatalf("expected FCM endpoint hit count == 2, got %d", got)
	}

	// Verify 404 UNREGISTERED and 400 INVALID_ARGUMENT map to ErrUnregisteredToken
	unregMsg := msg
	unregMsg.Token = "token-unregistered"
	if err := client.Send(context.Background(), unregMsg); !errors.Is(err, ErrUnregisteredToken) {
		t.Fatalf("expected ErrUnregisteredToken for 404 UNREGISTERED, got %v", err)
	}

	invalidMsg := msg
	invalidMsg.Token = "token-invalid-arg"
	if err := client.Send(context.Background(), invalidMsg); !errors.Is(err, ErrUnregisteredToken) {
		t.Fatalf("expected ErrUnregisteredToken for 400 INVALID_ARGUMENT, got %v", err)
	}

	// Verify missing credentials produces unconfigured client cleanly
	unconfigured := NewFCMClient("", "", nil)
	if unconfigured.IsConfigured() {
		t.Fatalf("expected unconfigured FCMClient when credentials are empty")
	}
}

func TestNotificationDispatcher_DisablesUnregisteredTokensAndSkipsWhenUnconfigured(t *testing.T) {
	// 1. Unconfigured sender: persists 1 radius_broadcast record, returns Skipped=true, SentCount=0
	repoUnconf := NewRepository()
	svcUnconf := NewService(repoUnconf, &mockPushSender{configured: false}, 200.0)

	unconfRes := svcUnconf.NotifyNewDestination(context.Background(), NewDestinationEvent{
		DestinationID: "dest-harau-01",
		Name:          "Lembah Harau",
		CityRegency:   "Lima Puluh Kota",
		Latitude:      -0.1023,
		Longitude:     100.6728,
		RadiusKm:      0, // uses default 200 km
	})
	if !unconfRes.Skipped || unconfRes.SentCount != 0 || unconfRes.RadiusKm != 200.0 {
		t.Fatalf("unexpected unconfigured BroadcastResult: %+v", unconfRes)
	}
	broadcasts := svcUnconf.ListRadiusBroadcasts(-0.9471, 100.4172, true)
	if len(broadcasts) != 1 || broadcasts[0].ReferenceID != "dest-harau-01" {
		t.Fatalf("expected 1 persisted radius_broadcast record for dest-harau-01, got %+v", broadcasts)
	}

	// 2. Configured sender: disables stale token & strips large Base64 cover_image
	repo := NewRepository()
	latPadang, lngPadang := -0.9471, 100.4172
	_, err := repo.UpsertDevice(DeviceToken{
		DeviceID:             "dev-stale",
		FCMToken:             "token-stale",
		Platform:             "android",
		LastLat:              &latPadang,
		LastLng:              &lngPadang,
		NotificationsEnabled: true,
	})
	if err != nil {
		t.Fatalf("gagal seed dev-stale: %v", err)
	}
	_, err = repo.UpsertDevice(DeviceToken{
		DeviceID:             "dev-ok",
		FCMToken:             "token-ok",
		Platform:             "android",
		LastLat:              &latPadang,
		LastLng:              &lngPadang,
		NotificationsEnabled: true,
	})
	if err != nil {
		t.Fatalf("gagal seed dev-ok: %v", err)
	}

	sender := &mockPushSender{
		configured: true,
		errByToken: map[string]error{
			"token-stale": ErrUnregisteredToken,
			"token-ok":    nil,
		},
	}
	svc := NewService(repo, sender, 200.0)

	hugeBase64 := "data:image/jpeg;base64," + strings.Repeat("A", 5000)
	res := svc.NotifyNewDestination(context.Background(), NewDestinationEvent{
		DestinationID: "dest-harau-02",
		Name:          "Air Terjun Sarasah Bunta",
		CityRegency:   "Lima Puluh Kota",
		CoverImage:    hugeBase64,
		Latitude:      -0.1023,
		Longitude:     100.6728,
		RadiusKm:      200.0,
	})
	if res.Skipped {
		t.Fatalf("expected Skipped=false for configured sender")
	}
	if res.TargetCount != 2 || res.SentCount != 1 || res.FailedCount != 1 || res.DisabledCount != 1 {
		t.Fatalf("expected TargetCount=2 SentCount=1 FailedCount=1 DisabledCount=1, got %+v", res)
	}

	// Subsequent radius lookup must omit disabled token-stale
	remaining, err := repo.FindActiveAndroidWithinRadius(-0.1023, 100.6728, 200.0)
	if err != nil {
		t.Fatalf("FindActiveAndroidWithinRadius gagal: %v", err)
	}
	if len(remaining) != 1 || remaining[0].FCMToken != "token-ok" {
		t.Fatalf("expected only token-ok remaining after disabling token-stale, got %+v", remaining)
	}

	// Verify cover_image was stripped and marshaled message stays < 4096 bytes
	if len(sender.sent) != 2 {
		t.Fatalf("expected 2 send attempts, got %d", len(sender.sent))
	}
	for _, msg := range sender.sent {
		if _, exists := msg.Data["cover_image"]; exists {
			t.Fatalf("expected base64 cover_image to be stripped from FCM data map")
		}
		if msg.Data["type"] != "new_destination" || msg.Data["destination_id"] != "dest-harau-02" {
			t.Fatalf("unexpected FCM data fields: %+v", msg.Data)
		}
		raw, err := json.Marshal(msg)
		if err != nil {
			t.Fatalf("gagal marshal PushMessage: %v", err)
		}
		if len(raw) >= 4096 {
			t.Fatalf("expected PushMessage JSON < 4096 bytes, got %d", len(raw))
		}
	}

	// Verify clampRadiusKm guards NaN and Inf (default 100.0 km)
	if got := clampRadiusKm(math.NaN()); got != 100.0 {
		t.Fatalf("expected clampRadiusKm(NaN) == 100.0, got %v", got)
	}
	if got := clampRadiusKm(math.Inf(1)); got != 100.0 {
		t.Fatalf("expected clampRadiusKm(+Inf) == 100.0, got %v", got)
	}
	if got := clampRadiusKm(math.Inf(-1)); got != 100.0 {
		t.Fatalf("expected clampRadiusKm(-Inf) == 100.0, got %v", got)
	}
}

func TestDeviceRegister_ReinstallDeduplicatesSameFCMToken(t *testing.T) {
	repo := NewRepository()
	router := setupPushTestRouter(repo)

	rec1 := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-android-install-1",
		"fcm_token": "fcm-shared-reinstall-token",
		"platform":  "android",
		"latitude":  -0.9471,
		"longitude": 100.4172,
	}, "")
	if rec1.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on first install register, got %d: %s", rec1.Code, rec1.Body.String())
	}

	// Simulate app reinstall: new device_id, same FCM registration token
	rec2 := postDeviceRegister(t, router, map[string]interface{}{
		"device_id": "dev-android-install-2",
		"fcm_token": "fcm-shared-reinstall-token",
		"platform":  "android",
		"latitude":  -0.9471,
		"longitude": 100.4172,
	}, "")
	if rec2.Code != http.StatusOK {
		t.Fatalf("expected 200 OK on reinstall register, got %d: %s", rec2.Code, rec2.Body.String())
	}

	targets, err := repo.FindActiveAndroidWithinRadius(-0.1023, 100.6728, 200)
	if err != nil {
		t.Fatalf("FindActiveAndroidWithinRadius failed: %v", err)
	}
	if len(targets) != 1 {
		t.Fatalf("expected exactly 1 active target after reinstall deduplication, got %d: %+v", len(targets), targets)
	}
	if targets[0].DeviceID != "dev-android-install-2" {
		t.Fatalf("expected active target device_id=dev-android-install-2, got %s", targets[0].DeviceID)
	}
}

func TestNotifySubmissionStatus_RecordsPersonalNotification(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo, nil, 200.0)

	if err := svc.NotifySubmissionStatus(context.Background(), SubmissionStatusEvent{
		UserID:          "usr-kontributor-1",
		DestinationID:   "dest-hg-001",
		DestinationName: "Air Terjun Sarasah",
		Status:          "verified",
	}); err != nil {
		t.Fatalf("NotifySubmissionStatus (verified) gagal: %v", err)
	}

	if err := svc.NotifySubmissionStatus(context.Background(), SubmissionStatusEvent{
		UserID:          "usr-kontributor-1",
		DestinationID:   "dest-hg-002",
		DestinationName: "Puncak Kabut",
		Status:          "rejected",
		AdminNotes:      "Foto buram dan titik GPS berada di laut",
	}); err != nil {
		t.Fatalf("NotifySubmissionStatus (rejected) gagal: %v", err)
	}

	memRepo := repo.(*inMemoryRepository)
	memRepo.mu.RLock()
	records := append([]UserNotificationRecord(nil), memRepo.userNotifications...)
	memRepo.mu.RUnlock()

	if len(records) != 2 {
		t.Fatalf("expected 2 personal user notifications, got %d: %+v", len(records), records)
	}
	if records[0].NotificationType != "HIDDEN_GEM_STATUS" || records[0].UserID != "usr-kontributor-1" || records[0].ReferenceID != "dest-hg-001" {
		t.Fatalf("unexpected verified notification record: %+v", records[0])
	}
	if records[1].NotificationType != "HIDDEN_GEM_STATUS" || records[1].ReferenceID != "dest-hg-002" {
		t.Fatalf("unexpected rejected notification record: %+v", records[1])
	}
	if !strings.Contains(records[1].Message, "Foto buram dan titik GPS berada di laut") {
		t.Fatalf("expected rejected notification message to include AdminNotes, got %q", records[1].Message)
	}
}

func TestPushService_DiscoveryRadiusSettingAndBroadcastFilter(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo, nil, 0)

	if got := svc.GetDiscoveryRadiusKm(); got != 100.0 {
		t.Fatalf("expected default global discovery radius 100.0, got %v", got)
	}

	// Publish legacy-sized 200km broadcast in Harau (~98 km from Padang)
	_ = repo.SaveRadiusBroadcast(RadiusNotificationRecord{
		NotificationType: "NEW_DESTINATION",
		Title:            "Destinasi Baru: Harau",
		Message:          "Tebing Harau",
		ReferenceID:      "dest-harau-global",
		TargetScope:      "radius_broadcast",
		TargetLat:        -0.1023,
		TargetLng:        100.6728,
		RadiusKm:         200.0,
	})

	// Under 100 km global default -> Padang (-0.9471, 100.4172) ~98 km sees it
	if got := svc.ListRadiusBroadcasts(-0.9471, 100.4172, true); len(got) != 1 {
		t.Fatalf("expected 1 broadcast within 100km global default, got %d", len(got))
	}

	// Shrink global setting to 50 km -> even legacy 200 km row is filtered out
	updated, err := svc.SetDiscoveryRadiusKm(50)
	if err != nil || updated != 50.0 || svc.GetDiscoveryRadiusKm() != 50.0 {
		t.Fatalf("expected discovery radius updated to 50.0, got updated=%v active=%v err=%v", updated, svc.GetDiscoveryRadiusKm(), err)
	}
	if got := svc.ListRadiusBroadcasts(-0.9471, 100.4172, true); len(got) != 0 {
		t.Fatalf("expected 0 broadcasts within 50km global radius, got %d", len(got))
	}

	// Expand global setting to 120 km -> visible again
	if _, err := svc.SetDiscoveryRadiusKm(120); err != nil {
		t.Fatalf("SetDiscoveryRadiusKm(120) failed: %v", err)
	}
	if got := svc.ListRadiusBroadcasts(-0.9471, 100.4172, true); len(got) != 1 {
		t.Fatalf("expected 1 broadcast within 120km global radius, got %d", len(got))
	}
}

func TestPostgresRadiusBroadcastsQuery_ExplicitDoublePrecisionCast(t *testing.T) {
	if !strings.Contains(listRadiusBroadcastsGPSQuery, "$3::double precision") {
		t.Fatalf("expected PostgreSQL radius broadcast query to explicitly cast $3::double precision for float64 support, got:\n%s", listRadiusBroadcastsGPSQuery)
	}
}

func TestListRadiusBroadcasts_RequiresValidGPS(t *testing.T) {
	repo := NewRepository()
	svc := NewService(repo, nil, 100)
	_ = svc.NotifyNewDestination(context.Background(), NewDestinationEvent{
		DestinationID: "dest-padang-01",
		Name:          "Pantai Padang Baru",
		Latitude:      -0.9471,
		Longitude:     100.4172,
		RadiusKm:      100,
	})

	if got := svc.ListRadiusBroadcasts(0, 0, false); len(got) != 0 {
		t.Fatalf("expected 0 radius broadcasts without GPS, got %d: %+v", len(got), got)
	}
	if got := svc.ListRadiusBroadcasts(0, 0, true); len(got) != 0 {
		t.Fatalf("expected 0 radius broadcasts with (0,0) invalid GPS, got %d: %+v", len(got), got)
	}
	if got := svc.ListRadiusBroadcasts(-95, 100, true); len(got) != 0 {
		t.Fatalf("expected 0 radius broadcasts with out-of-range GPS, got %d: %+v", len(got), got)
	}
	if got := svc.ListRadiusBroadcasts(-0.95, 100.41, true); len(got) != 1 {
		t.Fatalf("expected 1 radius broadcast inside 100km GPS radius, got %d", len(got))
	}
}
