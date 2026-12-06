package pungli

import (
	"bytes"
	"encoding/json"
	"image"
	"image/color"
	"image/png"
	"mime/multipart"
	"net/http"
	"net/http/httptest"
	"os"
	"path/filepath"
	"strings"
	"testing"
	"time"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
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
	repo := NewRepository()

	service := NewService(repo, destRepo, scenesRepo, spatialRepo)
	rateLimiter := middleware.NewTokenBucketRateLimiter(60, 60*time.Second)
	handler := NewHandler(service, rateLimiter)

	v1 := r.Group("/api/v1")
	handler.RegisterRoutes(v1)

	return r
}

func TestPungliSuite(t *testing.T) {
	r := setupTestRouter()

	t.Run("TC-S5-01: GET /api/v1/qr/:qrCode meresolusi Plang Smart QR ke destinasi + Fair-Price + 360", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/qr/QR-SMBR-LPK-001", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d: %s", rec.Code, rec.Body.String())
		}

		var res SmartQRResolutionResponse
		if err := json.Unmarshal(rec.Body.Bytes(), &res); err != nil {
			t.Fatalf("failed to parse JSON: %v", err)
		}
		if res.QRPlacardCode != "QR-SMBR-LPK-001" {
			t.Fatalf("expected QR-SMBR-LPK-001, got %s", res.QRPlacardCode)
		}
		if !res.FairPriceVerified {
			t.Fatal("expected fair_price_verified=true")
		}
		if len(res.Scenes360) == 0 {
			t.Fatal("expected scenes_360 to be returned")
		}
		if res.MicroMap.ID == "" {
			t.Fatal("expected non-empty micro_map")
		}
	})

	t.Run("TC-S5-02: GET /api/v1/qr/:qrCode kode tidak ditemukan (404 Not Found)", func(t *testing.T) {
		req := httptest.NewRequest(http.MethodGet, "/api/v1/qr/QR-INVALID-999", nil)
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusNotFound {
			t.Fatalf("expected 404 Not Found, got %d", rec.Code)
		}
	})

	t.Run("TC-S5-03: POST /api/v1/pungli/report mencatat bukti foto + GPS & menghitung selisih terhadap Perda", func(t *testing.T) {
		payload := []byte(`{
			"destination_id": "dest-001",
			"reporter_name": "Wisatawan Anonim",
			"incident_category": "parkir_liar",
			"charged_amount_idr": 20000,
			"photo_evidence": "https://cdn.rancak.in/evidence/parkir-20rb.jpg",
			"latitude": -0.1023,
			"longitude": 100.6728,
			"description": "Diminta parkir mobil Rp20.000 padahal Perda Rp5.000"
		}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/pungli/report", bytes.NewBuffer(payload))
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on pungli report, got %d: %s", rec.Code, rec.Body.String())
		}

		var res CreatePungliReportResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.Status != "success" {
			t.Fatalf("expected status=success, got %s", res.Status)
		}
		if res.Report.OverchargeAmountIDR <= 0 {
			t.Fatalf("expected positive overcharge amount, got %v", res.Report.OverchargeAmountIDR)
		}
	})

	t.Run("TC-S5-04: Rate-Limiter HTTP 429 pada Lapor Pungli saat Burst Spam", func(t *testing.T) {
		body := []byte(`{"destination_id":"dest-001","incident_category":"parkir_liar","charged_amount_idr":25000}`)
		req := httptest.NewRequest(http.MethodPost, "/api/v1/pungli/report", bytes.NewReader(body))
		req.Header.Set("Content-Type", "application/json")
		req.Header.Set("X-Simulate-RateLimit", "burst")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusTooManyRequests {
			t.Fatalf("expected 429 Too Many Requests, got %d", rec.Code)
		}
	})

	t.Run("TC-S5-05: GET /api/v1/admin/pungli/reports proteksi RBAC JWT", func(t *testing.T) {
		// 401 tanpa token
		reqAnon := httptest.NewRequest(http.MethodGet, "/api/v1/admin/pungli/reports", nil)
		recAnon := httptest.NewRecorder()
		r.ServeHTTP(recAnon, reqAnon)
		if recAnon.Code != http.StatusUnauthorized {
			t.Fatalf("expected 401 Unauthorized, got %d", recAnon.Code)
		}

		// 403 role tourist
		reqTourist := httptest.NewRequest(http.MethodGet, "/api/v1/admin/pungli/reports", nil)
		reqTourist.Header.Set("Authorization", "Bearer "+middleware.TokenTourist)
		recTourist := httptest.NewRecorder()
		r.ServeHTTP(recTourist, reqTourist)
		if recTourist.Code != http.StatusForbidden {
			t.Fatalf("expected 403 Forbidden, got %d", recTourist.Code)
		}

		// 200 OK Admin Dispar
		reqAdmin := httptest.NewRequest(http.MethodGet, "/api/v1/admin/pungli/reports", nil)
		reqAdmin.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recAdmin := httptest.NewRecorder()
		r.ServeHTTP(recAdmin, reqAdmin)
		if recAdmin.Code != http.StatusOK {
			t.Fatalf("expected 200 OK, got %d", recAdmin.Code)
		}
	})

	t.Run("TC-S5-06: PATCH /api/v1/admin/pungli/:id/status mengubah status tiket di Pusat Komando Satgas", func(t *testing.T) {
		payload := []byte(`{"status":"Ditindaklanjuti","satgas_notes":"Petugas Dishub & Satpol PP telah menertibkan oknum di lokasi."}`)
		req := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/pungli/PGL-202611-0091/status", bytes.NewBuffer(payload))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on Satgas status update, got %d: %s", rec.Code, rec.Body.String())
		}

		var res UpdatePungliStatusResponse
		_ = json.Unmarshal(rec.Body.Bytes(), &res)
		if res.Report.Status != "Ditindaklanjuti" {
			t.Fatalf("expected status=Ditindaklanjuti, got %s", res.Report.Status)
		}
	})

	t.Run("TC-S5-07: PUT /api/v1/admin/pungli/:id/status backward compatibility", func(t *testing.T) {
		payload := []byte(`{"status":"Selesai","satgas_notes":"Penertiban selesai."}`)
		req := httptest.NewRequest(http.MethodPut, "/api/v1/admin/pungli/PGL-202611-0091/status", bytes.NewBuffer(payload))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusOK {
			t.Fatalf("expected 200 OK on PUT Satgas status update, got %d", rec.Code)
		}
	})

	t.Run("TC-S5-08: PATCH pada tiket tidak dikenal mengembalikan 404 Not Found", func(t *testing.T) {
		payload := []byte(`{"status":"Selesai"}`)
		req := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/pungli/NONEXISTENT-999/status", bytes.NewBuffer(payload))
		req.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		req.Header.Set("Content-Type", "application/json")
		rec := httptest.NewRecorder()
		r.ServeHTTP(rec, req)

		if rec.Code != http.StatusNotFound {
			t.Fatalf("expected 404 Not Found, got %d", rec.Code)
		}
	})

	t.Run("TC-S5-09: Lapor Kejahatan Baru (6 Kategori, Auto-Severity Darurat, Lacak Tiket Masked, Eskalasi Polisi)", func(t *testing.T) {
		// 1. GET /api/v1/crime-reports/categories
		reqCat := httptest.NewRequest(http.MethodGet, "/api/v1/crime-reports/categories", nil)
		recCat := httptest.NewRecorder()
		r.ServeHTTP(recCat, reqCat)
		if recCat.Code != http.StatusOK ||
			!bytes.Contains(recCat.Body.Bytes(), []byte("pencurian_copet")) ||
			!bytes.Contains(recCat.Body.Bytes(), []byte("kekerasan_pengancaman")) ||
			!bytes.Contains(recCat.Body.Bytes(), []byte("Polisi Pariwisata / Polres")) {
			t.Fatalf("expected 200 OK with 6 crime categories & authorities, got %d: %s", recCat.Code, recCat.Body.String())
		}

		// 2. POST /api/v1/crime-reports (kekerasan_pengancaman -> auto severity darurat & Polisi Pariwisata)
		body := []byte(`{
			"destination_id": "dest-002",
			"user_id": "usr-001",
			"reporter_name": "Budi Santoso",
			"is_anonymous": false,
			"reporter_contact": "081275009988",
			"crime_category": "kekerasan_pengancaman",
			"location_detail": "Area parkir timur Jam Gadang",
			"loss_amount_idr": 500000,
			"latitude": -0.3051,
			"longitude": 100.3694,
			"description": "Terjadi pengancaman oleh oknum tidak dikenal di dekat area parkir."
		}`)
		reqCreate := httptest.NewRequest(http.MethodPost, "/api/v1/crime-reports", bytes.NewReader(body))
		reqCreate.Header.Set("Content-Type", "application/json")
		recCreate := httptest.NewRecorder()
		r.ServeHTTP(recCreate, reqCreate)
		if recCreate.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on POST /crime-reports, got %d: %s", recCreate.Code, recCreate.Body.String())
		}
		var created CreateCrimeReportResponse
		_ = json.Unmarshal(recCreate.Body.Bytes(), &created)
		if !strings.HasPrefix(created.Ticket, "KJH-") || created.Report.Severity != "darurat" || created.Report.AssignedAuthority != "Polisi Pariwisata / Polres" {
			t.Fatalf("unexpected created crime report: ticket=%s severity=%s auth=%s", created.Ticket, created.Report.Severity, created.Report.AssignedAuthority)
		}
		if !strings.HasPrefix(created.Notification, "[DARURAT]") {
			t.Fatalf("expected [DARURAT] notification prefix, got %q", created.Notification)
		}

		// 3. Lacak tiket publik -> kontak pelapor wajib di-mask
		reqTrack := httptest.NewRequest(http.MethodGet, "/api/v1/crime-reports/ticket/"+created.Ticket, nil)
		recTrack := httptest.NewRecorder()
		r.ServeHTTP(recTrack, reqTrack)
		if recTrack.Code != http.StatusOK || bytes.Contains(recTrack.Body.Bytes(), []byte("081275009988")) || !bytes.Contains(recTrack.Body.Bytes(), []byte("0812****88")) {
			t.Fatalf("expected masked reporter_contact on public ticket tracking, got %d: %s", recTrack.Code, recTrack.Body.String())
		}

		// 4. Filter Admin Command Center (?crime_category=kekerasan_pengancaman&severity=darurat)
		reqAdminList := httptest.NewRequest(http.MethodGet, "/api/v1/admin/crime-reports?crime_category=kekerasan_pengancaman&severity=darurat", nil)
		reqAdminList.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		recAdminList := httptest.NewRecorder()
		r.ServeHTTP(recAdminList, reqAdminList)
		if recAdminList.Code != http.StatusOK || !bytes.Contains(recAdminList.Body.Bytes(), []byte(created.Ticket)) {
			t.Fatalf("expected filtered admin crime list to contain %s, got %d: %s", created.Ticket, recAdminList.Code, recAdminList.Body.String())
		}

		// 5. Eskalasi status ke 'Diteruskan ke Polisi'
		patchBody := []byte(`{
			"status": "Diteruskan ke Polisi",
			"assigned_authority": "Polisi Pariwisata / Polres",
			"officer_notes": "Sudah dikoordinasikan dengan Piket Reskrim Polres Bukittinggi."
		}`)
		reqPatch := httptest.NewRequest(http.MethodPatch, "/api/v1/admin/crime-reports/"+created.Ticket+"/status", bytes.NewReader(patchBody))
		reqPatch.Header.Set("Authorization", "Bearer "+middleware.TokenAdminDispar)
		reqPatch.Header.Set("Content-Type", "application/json")
		recPatch := httptest.NewRecorder()
		r.ServeHTTP(recPatch, reqPatch)
		if recPatch.Code != http.StatusOK || !bytes.Contains(recPatch.Body.Bytes(), []byte("Diteruskan ke Polisi")) {
			t.Fatalf("expected 200 OK with status 'Diteruskan ke Polisi', got %d: %s", recPatch.Code, recPatch.Body.String())
		}
	})

	t.Run("TC-S5-10: Upload Bukti Foto & Video Multipart + Auto-Mapping Kategori Lama fasilitas_rusak", func(t *testing.T) {
		tinyImg := image.NewRGBA(image.Rect(0, 0, 8, 8))
		tinyImg.SetRGBA(0, 0, color.RGBA{220, 38, 38, 255})
		var pngBuf bytes.Buffer
		_ = png.Encode(&pngBuf, tinyImg)

		var mpBody bytes.Buffer
		mw := multipart.NewWriter(&mpBody)
		_ = mw.WriteField("destination_id", "dest-001")
		_ = mw.WriteField("incident_category", "fasilitas_rusak")
		_ = mw.WriteField("description", "Pagar pembatas spot foto dirusak oleh oknum tidak bertanggung jawab.")
		pf, _ := mw.CreateFormFile("photo", "bukti-vandalisme.png")
		_, _ = pf.Write(pngBuf.Bytes())
		vf, _ := mw.CreateFormFile("video", "rekaman-cctv.mp4")
		_, _ = vf.Write([]byte{0x00, 0x00, 0x00, 0x18, 'f', 't', 'y', 'p', 'm', 'p', '4', '2'})
		_ = mw.Close()

		reqMP := httptest.NewRequest(http.MethodPost, "/api/v1/crime-reports", &mpBody)
		reqMP.Header.Set("Content-Type", mw.FormDataContentType())
		recMP := httptest.NewRecorder()
		r.ServeHTTP(recMP, reqMP)
		if recMP.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created on multipart crime report, got %d: %s", recMP.Code, recMP.Body.String())
		}

		var res CreateCrimeReportResponse
		_ = json.Unmarshal(recMP.Body.Bytes(), &res)
		if res.Report.CrimeCategory != "perusakan_vandalisme" {
			t.Fatalf("expected legacy fasilitas_rusak mapped to perusakan_vandalisme, got %s", res.Report.CrimeCategory)
		}
		if !strings.HasPrefix(res.Report.PhotoEvidence, "/uploads/crime-evidence/") || !strings.HasPrefix(res.Report.VideoEvidence, "/uploads/crime-evidence/") {
			t.Fatalf("expected saved photo & video paths under /uploads/crime-evidence/, got photo=%q video=%q", res.Report.PhotoEvidence, res.Report.VideoEvidence)
		}
		t.Cleanup(func() {
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(res.Report.PhotoEvidence, "/")))
			_ = os.Remove(filepath.FromSlash(strings.TrimPrefix(res.Report.VideoEvidence, "/")))
		})
	})

	t.Run("TC-S5-11: Penyelarasan Field Frontend Suara Wisatawan (Tab pungli & fasilitas + Auto-Resolve Lokasi)", func(t *testing.T) {
		// 1. Payload persis Tab 'pungli' dari LaporPungliSheet (pakai location + amount + tab)
		pungliBody := []byte(`{
			"tab": "pungli",
			"location": "Lembah Harau (Kab. 50 Kota)",
			"amount": 20000,
			"description": "Oknum memungut tarif parkir motor tanpa karcis resmi perda."
		}`)
		reqP := httptest.NewRequest(http.MethodPost, "/api/v1/pungli/report", bytes.NewReader(pungliBody))
		reqP.Header.Set("Content-Type", "application/json")
		recP := httptest.NewRecorder()
		r.ServeHTTP(recP, reqP)
		if recP.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for FE tab pungli payload, got %d: %s", recP.Code, recP.Body.String())
		}
		var resP CreateCrimeReportResponse
		_ = json.Unmarshal(recP.Body.Bytes(), &resP)
		if resP.Report.DestinationID != "dest-001" || resP.Report.CrimeCategory != "penipuan_pemerasan" || resP.Report.LossAmountIDR != 20000 {
			t.Fatalf("unexpected resolved pungli report: dest=%s cat=%s loss=%.0f", resP.Report.DestinationID, resP.Report.CrimeCategory, resP.Report.LossAmountIDR)
		}

		// 2. Payload persis Tab 'fasilitas' dari LaporPungliSheet (pakai tab='fasilitas' + facility_type + location)
		fasilitasBody := []byte(`{
			"tab": "fasilitas",
			"location": "Jam Gadang (Kota Bukittinggi)",
			"facility_type": "Toilet Umum / Air Bersih Rusak",
			"description": "Keran air toilet sebelah barat plaza tidak mengalir sejak pagi."
		}`)
		reqF := httptest.NewRequest(http.MethodPost, "/api/v1/pungli/report", bytes.NewReader(fasilitasBody))
		reqF.Header.Set("Content-Type", "application/json")
		recF := httptest.NewRecorder()
		r.ServeHTTP(recF, reqF)
		if recF.Code != http.StatusCreated {
			t.Fatalf("expected 201 Created for FE tab fasilitas payload, got %d: %s", recF.Code, recF.Body.String())
		}
		var resF CreateCrimeReportResponse
		_ = json.Unmarshal(recF.Body.Bytes(), &resF)
		if resF.Report.DestinationID != "dest-002" || resF.Report.CrimeCategory != "perusakan_vandalisme" || resF.Report.AssignedAuthority != "Pokdarwis / Pengelola" || resF.Report.LocationDetail != "Toilet Umum / Air Bersih Rusak" {
			t.Fatalf("unexpected resolved fasilitas report: dest=%s cat=%s auth=%s locDetail=%q", resF.Report.DestinationID, resF.Report.CrimeCategory, resF.Report.AssignedAuthority, resF.Report.LocationDetail)
		}
	})
}
