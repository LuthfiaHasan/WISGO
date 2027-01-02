package community

import (
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/jpeg"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"testing"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

func signTestActorToken(t *testing.T, uid string) string {
	t.Helper()
	tok, err := middleware.SignHMACToken(map[string]interface{}{
		"sub":     uid,
		"user_id": uid,
		"role":    "tourist",
		"exp":     time.Now().Add(time.Hour).Unix(),
	}, "")
	if err != nil {
		t.Fatalf("SignHMACToken(%s) failed: %v", uid, err)
	}
	return tok
}

func multipartKYCRequest(t *testing.T, userID string, withFile bool) (*http.Request, string) {
	t.Helper()
	var buf bytes.Buffer
	w := multipart.NewWriter(&buf)
	_ = w.WriteField("doc_type", "ktp")
	if userID != "" {
		_ = w.WriteField("user_id", userID)
	}
	if withFile {
		img := image.NewRGBA(image.Rect(0, 0, 16, 16))
		img.SetRGBA(0, 0, color.RGBA{30, 64, 175, 255})
		var jpegBuf bytes.Buffer
		if err := jpeg.Encode(&jpegBuf, img, &jpeg.Options{Quality: 85}); err != nil {
			t.Fatalf("jpeg.Encode failed: %v", err)
		}
		part, err := w.CreateFormFile("file", "ktp.jpg")
		if err != nil {
			t.Fatalf("CreateFormFile failed: %v", err)
		}
		if _, err := part.Write(jpegBuf.Bytes()); err != nil {
			t.Fatalf("Write KYC file failed: %v", err)
		}
	}
	_ = w.Close()
	req := httptest.NewRequest(http.MethodPost, "/api/v1/community/open-trip/kyc/upload", &buf)
	req.Header.Set("Content-Type", w.FormDataContentType())
	return req, w.FormDataContentType()
}

func TestOpenTripMutationsRequireBearerInProduction(t *testing.T) {
	t.Setenv("APP_ENV", "production")
	t.Setenv("PRIVATE_KYC_UPLOAD_DIR", t.TempDir())
	t.Setenv("SUPABASE_URL", "")
	t.Setenv("SUPABASE_SERVICE_ROLE_KEY", "")

	r, _ := setupTestRouter()

	type endpointCase struct {
		name   string
		method string
		path   string
		body   string
	}
	cases := []endpointCase{
		{"create shared trip", http.MethodPost, "/api/v1/community/shared-trips", `{"title":"Auth Test","user_id":"usr-victim"}`},
		{"update shared trip", http.MethodPut, "/api/v1/community/shared-trips/st-001", `{"user_id":"usr-victim","title":"Updated"}`},
		{"delete shared trip", http.MethodDelete, "/api/v1/community/shared-trips/st-001?user_id=usr-victim", ``},
		{"update rundown", http.MethodPut, "/api/v1/community/shared-trips/st-001/rundown", `{"user_id":"usr-victim","rundown":[]}`},
		{"create rundown proposal", http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals", `{"user_id":"usr-victim","proposer_name":"A","time":"07.00","activity":"Kumpul"}`},
		{"review rundown proposal", http.MethodPost, "/api/v1/community/shared-trips/st-001/rundown/proposals/prop-1/review", `{"user_id":"usr-victim","action":"approve"}`},
		{"create payment", http.MethodPost, "/api/v1/community/shared-trips/st-001/payments", `{"user_id":"usr-victim","full_name":"A","phone_number":"0812","emergency_contact":"0813","seats":1,"payment_method":"QRIS"}`},
		{"confirm payment", http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/pay-1/confirm", `{"user_id":"usr-victim"}`},
		{"redeem escrow", http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/pay-1/redeem", `{"user_id":"usr-victim","qr_ticket_code":"QR-1"}`},
		{"refund payment", http.MethodPost, "/api/v1/community/shared-trips/st-001/payments/pay-1/refund", `{"user_id":"usr-victim","reason":"batal"}`},
		{"list payments", http.MethodGet, "/api/v1/community/shared-trips/st-001/payments?user_id=usr-victim", ``},
		{"submit host arrival", http.MethodPost, "/api/v1/community/shared-trips/st-001/host-arrival", `{"user_id":"usr-victim","latitude":-0.3,"longitude":100.3}`},
		{"confirm host arrival", http.MethodPost, "/api/v1/community/shared-trips/st-001/confirm-host-arrival", `{"user_id":"usr-victim","full_name":"A"}`},
		{"update readiness", http.MethodPut, "/api/v1/community/shared-trips/st-001/readiness", `{"user_id":"usr-victim","items":[]}`},
		{"update packing", http.MethodPut, "/api/v1/community/shared-trips/st-001/packing", `{"user_id":"usr-victim","items":[]}`},
		{"toggle packing check", http.MethodPut, "/api/v1/community/shared-trips/st-001/packing/checks", `{"user_id":"usr-victim","item_id":"pack-1","is_packed":true}`},
		{"confirm packing", http.MethodPost, "/api/v1/community/shared-trips/st-001/packing/confirm", `{"user_id":"usr-victim","full_name":"A","disclaimer_text":"Setuju"}`},
		{"create organizer review", http.MethodPost, "/api/v1/community/shared-trips/st-001/organizer-review", `{"user_id":"usr-victim","reviewer_name":"A","rating":5,"comment":"Bagus"}`},
	}

	for _, tc := range cases {
		t.Run(tc.name+" without token returns 401", func(t *testing.T) {
			req := httptest.NewRequest(tc.method, tc.path, bytes.NewBufferString(tc.body))
			if tc.body != "" {
				req.Header.Set("Content-Type", "application/json")
			}
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)
			if w.Code != http.StatusUnauthorized {
				t.Fatalf("Expected 401 without Bearer token, got %d: %s", w.Code, w.Body.String())
			}
		})
	}

	attackerTok := signTestActorToken(t, "usr-attacker-99")

	t.Run("KYC upload without token returns 401", func(t *testing.T) {
		req, _ := multipartKYCRequest(t, "usr-victim", false)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusUnauthorized {
			t.Fatalf("Expected 401 for KYC upload without Bearer token, got %d: %s", w.Code, w.Body.String())
		}
	})

	for _, tc := range cases {
		t.Run(tc.name+" mismatched token returns 403", func(t *testing.T) {
			req := httptest.NewRequest(tc.method, tc.path, bytes.NewBufferString(tc.body))
			if tc.body != "" {
				req.Header.Set("Content-Type", "application/json")
			}
			req.Header.Set("Authorization", "Bearer "+attackerTok)
			w := httptest.NewRecorder()
			r.ServeHTTP(w, req)
			if w.Code != http.StatusForbidden {
				t.Fatalf("Expected 403 for mismatched Bearer vs payload user_id, got %d: %s", w.Code, w.Body.String())
			}
		})
	}

	t.Run("KYC upload mismatched token returns 403", func(t *testing.T) {
		req, _ := multipartKYCRequest(t, "usr-victim", false)
		req.Header.Set("Authorization", "Bearer "+attackerTok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusForbidden {
			t.Fatalf("Expected 403 for mismatched KYC Bearer vs form user_id, got %d: %s", w.Code, w.Body.String())
		}
	})

	t.Run("create shared trip with valid token derives user from token", func(t *testing.T) {
		ownerTok := signTestActorToken(t, "usr-prod-owner")
		body := `{"title":"Trip Prod Auth","destination_route":"Lembah Harau","available_seats":4,"cost_per_person":100000,"host_name":"Host Prod"}`
		req := httptest.NewRequest(http.MethodPost, "/api/v1/community/shared-trips", bytes.NewBufferString(body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("Authorization", "Bearer "+ownerTok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("Expected 201 for valid production Bearer create, got %d: %s", w.Code, w.Body.String())
		}
		var resp struct {
			Data struct {
				Trip struct {
					UserID string `json:"user_id"`
				} `json:"trip"`
			} `json:"data"`
		}
		if err := json.Unmarshal(w.Body.Bytes(), &resp); err != nil {
			t.Fatalf("Failed to parse create response: %v", err)
		}
		if resp.Data.Trip.UserID != "usr-prod-owner" {
			t.Fatalf("Expected trip user_id from token, got %q", resp.Data.Trip.UserID)
		}
	})

	t.Run("KYC upload with matching token succeeds", func(t *testing.T) {
		kycTok := signTestActorToken(t, "usr-kyc-prod")
		req, _ := multipartKYCRequest(t, "usr-kyc-prod", true)
		req.Header.Set("Authorization", "Bearer "+kycTok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusCreated {
			t.Fatalf("Expected 201 for valid KYC upload in production, got %d: %s", w.Code, w.Body.String())
		}
	})

	t.Run("host can delete own trip with matching token", func(t *testing.T) {
		ownerTok := signTestActorToken(t, "usr-002")
		req := httptest.NewRequest(http.MethodDelete, "/api/v1/community/shared-trips/st-001", nil)
		req.Header.Set("Authorization", "Bearer "+ownerTok)
		w := httptest.NewRecorder()
		r.ServeHTTP(w, req)
		if w.Code != http.StatusOK {
			t.Fatalf("Expected 200 for host deleting own trip in production, got %d: %s", w.Code, w.Body.String())
		}
	})
}
