package main

import (
	"context"
	"encoding/json"
	"net"
	"net/http"
	"net/http/httptest"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/config"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

func TestIntegratedGinRouter(t *testing.T) {
	cfg := &config.Config{
		Port:        "8080",
		Environment: "test",
	}
	r := setupRouter(cfg)

	// 1. Test Health Check
	reqHealth := httptest.NewRequest(http.MethodGet, "/health", nil)
	wHealth := httptest.NewRecorder()
	r.ServeHTTP(wHealth, reqHealth)

	if wHealth.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on /health, got %d. Body: %s", wHealth.Code, wHealth.Body.String())
	}

	// 2. Test CORS Headers
	reqOptions := httptest.NewRequest(http.MethodOptions, "/api/v1/destinations", nil)
	wOptions := httptest.NewRecorder()
	r.ServeHTTP(wOptions, reqOptions)

	if wOptions.Header().Get("Access-Control-Allow-Origin") != "*" {
		t.Fatalf("Expected CORS Access-Control-Allow-Origin header to be *")
	}

	// 3. Test Modul BE-1 (Native Gin Routing)
	be1Endpoints := []struct {
		name   string
		method string
		path   string
	}{
		{"BE-1 Destinations Catalog", http.MethodGet, "/api/v1/destinations"},
		{"BE-1 360 Scenes", http.MethodGet, "/api/v1/destinations/dest-001/scenes-360"},
		{"BE-1 MicroMap", http.MethodGet, "/api/v1/destinations/dest-001/micro-map"},
		{"BE-1 Live Hazards", http.MethodGet, "/api/v1/spatial/hazards"},
		{"BE-1 Gaode Rankings", http.MethodGet, "/api/v1/destinations/rankings/gaode"},
		{"BE-1 Minang Phrases", http.MethodGet, "/api/v1/culture/minang-phrases"},
		{"BE-1 Cultural Events", http.MethodGet, "/api/v1/culture/events"},
		{"BE-1 System Contracts", http.MethodGet, "/api/v1/system/contracts"},
	}

	for _, tc := range be1Endpoints {
		t.Run(tc.name, func(t *testing.T) {
			req := httptest.NewRequest(tc.method, tc.path, nil)
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)

			if w.Code != http.StatusOK {
				t.Fatalf("Expected 200 OK on %s (%s), got %d. Body: %s", tc.path, tc.name, w.Code, w.Body.String())
			}
		})
	}

	// 4. Test Modul BE-2 (Clean Vertical Slice Architecture - Active Clusters)
	be2Endpoints := []struct {
		name      string
		method    string
		path      string
		authToken string
	}{
		{"Community Places Module", http.MethodGet, "/api/v1/community/places", ""},
		{"Community Open Trips Module", http.MethodGet, "/api/v1/community/shared-trips", ""},
		{"Gamification Spots Module", http.MethodGet, "/api/v1/gamification/spots", ""},
		{"Gamification Passport Module", http.MethodGet, "/api/v1/gamification/passport?user_id=usr-001", ""},
		{"Analytics Dispar Module", http.MethodGet, "/api/v1/analytics/dispar/summary", middleware.TokenAdminDispar},
	}

	for _, tc := range be2Endpoints {
		t.Run(tc.name, func(t *testing.T) {
			req := httptest.NewRequest(tc.method, tc.path, nil)
			if tc.authToken != "" {
				req.Header.Set("Authorization", "Bearer "+tc.authToken)
			}
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)

			if w.Code != http.StatusOK {
				t.Fatalf("Expected 200 OK on %s (%s), got %d. Body: %s", tc.path, tc.name, w.Code, w.Body.String())
			}

			var resp common.ResponseStandar
			if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil {
				t.Fatalf("Failed to parse standard JSON response on %s: %v", tc.path, err)
			}
			if resp.Status != "success" {
				t.Fatalf("Expected status 'success' on %s, got: %s", tc.path, resp.Status)
			}
		})
	}
}

func TestProductionModeDisablesDebugAndSafeRecovery(t *testing.T) {
	t.Cleanup(func() {
		gin.SetMode(gin.TestMode)
		middleware.RefreshTestPresetTokens()
	})

	t.Setenv("APP_ENV", "production")
	middleware.RefreshTestPresetTokens()
	if middleware.TokenAdminDispar != "" || middleware.TokenPokdarwis != "" || middleware.TokenTourist != "" || middleware.TokenVendor != "" {
		t.Fatal("Preset test tokens MUST be empty when APP_ENV=production")
	}

	cfg := &config.Config{
		Port:             "8080",
		Environment:      "production",
		LogEncryptionKey: "test-production-encryption-key-min-32-chars",
	}
	r := setupRouter(cfg)

	if gin.Mode() != gin.ReleaseMode {
		t.Fatalf("Expected gin.ReleaseMode in production, got %s", gin.Mode())
	}

	// 1. Pastikan /health di produksi tidak membocorkan info versi framework atau env
	reqHealth := httptest.NewRequest(http.MethodGet, "/health", nil)
	wHealth := httptest.NewRecorder()
	r.ServeHTTP(wHealth, reqHealth)

	if wHealth.Code != http.StatusOK {
		t.Fatalf("Expected 200 OK on /health in production, got %d", wHealth.Code)
	}
	var healthBody map[string]interface{}
	if err := json.Unmarshal(wHealth.Body.Bytes(), &healthBody); err != nil {
		t.Fatalf("Failed to parse /health JSON: %v", err)
	}
	if healthBody["status"] != "ok" {
		t.Fatalf("Expected /health status 'ok', got %v", healthBody["status"])
	}
	if _, leaked := healthBody["engine"]; leaked {
		t.Fatalf("/health MUST NOT leak 'engine' in production: %s", wHealth.Body.String())
	}
	if _, leaked := healthBody["env"]; leaked {
		t.Fatalf("/health MUST NOT leak 'env' in production: %s", wHealth.Body.String())
	}
	if strings.Contains(wHealth.Body.String(), "Gin Web Framework") {
		t.Fatalf("/health MUST NOT contain framework banner in production: %s", wHealth.Body.String())
	}

	// 2. Pastikan panic di produksi ditangani secara aman tanpa bocor stack trace / kredensial
	r.GET("/internal-test-panic", func(c *gin.Context) {
		panic("secret postgres://admin:supersecret@db.internal:5432/wisgo")
	})

	reqPanic := httptest.NewRequest(http.MethodGet, "/internal-test-panic", nil)
	wPanic := httptest.NewRecorder()
	r.ServeHTTP(wPanic, reqPanic)

	if wPanic.Code != http.StatusInternalServerError {
		t.Fatalf("Expected 500 on recovered panic, got %d. Body: %s", wPanic.Code, wPanic.Body.String())
	}
	panicBody := wPanic.Body.String()
	if strings.Contains(panicBody, "supersecret") || strings.Contains(panicBody, "postgres://") || strings.Contains(panicBody, "goroutine") {
		t.Fatalf("Recovered panic response MUST NOT leak internal details or stack trace: %s", panicBody)
	}
	if !strings.Contains(panicBody, "INTERNAL_SERVER_ERROR") || !strings.Contains(panicBody, "error_ref") {
		t.Fatalf("Expected structured INTERNAL_SERVER_ERROR with error_ref, got: %s", panicBody)
	}
}

func TestNewHTTPServerTimeouts(t *testing.T) {
	srv := newHTTPServer(":8080", http.NewServeMux())
	if srv.Addr != ":8080" {
		t.Fatalf("Expected Addr :8080, got %s", srv.Addr)
	}
	if srv.ReadHeaderTimeout != 10*time.Second {
		t.Fatalf("Expected ReadHeaderTimeout 10s, got %v", srv.ReadHeaderTimeout)
	}
	if srv.ReadTimeout != 30*time.Second {
		t.Fatalf("Expected ReadTimeout 30s, got %v", srv.ReadTimeout)
	}
	if srv.WriteTimeout != 45*time.Second {
		t.Fatalf("Expected WriteTimeout 45s, got %v", srv.WriteTimeout)
	}
	if srv.IdleTimeout != 60*time.Second {
		t.Fatalf("Expected IdleTimeout 60s, got %v", srv.IdleTimeout)
	}
	if srv.MaxHeaderBytes != 1<<20 {
		t.Fatalf("Expected MaxHeaderBytes 1MB, got %d", srv.MaxHeaderBytes)
	}
}

func TestServeWithGracefulShutdown_CompletesInFlightRequest(t *testing.T) {
	ln, err := net.Listen("tcp", "127.0.0.1:0")
	if err != nil {
		t.Fatalf("Failed to bind ephemeral port: %v", err)
	}

	started := make(chan struct{})
	mux := http.NewServeMux()
	mux.HandleFunc("/slow", func(w http.ResponseWriter, r *http.Request) {
		close(started)
		time.Sleep(150 * time.Millisecond)
		w.WriteHeader(http.StatusOK)
		_, _ = w.Write([]byte("completed"))
	})

	ctx, cancel := context.WithCancel(context.Background())
	srv := newHTTPServer(ln.Addr().String(), mux)

	shutdownDone := make(chan error, 1)
	go func() {
		shutdownDone <- serveWithGracefulShutdown(ctx, srv, ln, 5*time.Second)
	}()

	respCh := make(chan int, 1)
	reqErrCh := make(chan error, 1)
	go func() {
		resp, reqErr := http.Get("http://" + ln.Addr().String() + "/slow")
		if reqErr != nil {
			reqErrCh <- reqErr
			return
		}
		_ = resp.Body.Close()
		respCh <- resp.StatusCode
	}()

	// Trigger shutdown while /slow request is actively being handled.
	<-started
	cancel()

	select {
	case reqErr := <-reqErrCh:
		t.Fatalf("In-flight request failed during graceful shutdown: %v", reqErr)
	case status := <-respCh:
		if status != http.StatusOK {
			t.Fatalf("Expected 200 OK for in-flight request, got %d", status)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("Timed out waiting for in-flight request to complete")
	}

	select {
	case shutdownErr := <-shutdownDone:
		if shutdownErr != nil {
			t.Fatalf("Expected graceful shutdown to return nil, got %v", shutdownErr)
		}
	case <-time.After(3 * time.Second):
		t.Fatal("Timed out waiting for server graceful shutdown")
	}
}
