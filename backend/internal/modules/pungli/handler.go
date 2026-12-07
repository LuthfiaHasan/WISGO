package pungli

import (
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"

	"github.com/gin-gonic/gin"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
)

// Handler menangani endpoint HTTP Gin untuk Smart QR & Lapor Kejahatan Wisata
// (sekaligus mempertahankan alias /pungli/* agar Frontend yang belum di-update tetap berjalan normal)
type Handler struct {
	service     Service
	rateLimiter *middleware.TokenBucketRateLimiter
}

// NewHandler membuat instance Handler baru
func NewHandler(service Service, rateLimiter *middleware.TokenBucketRateLimiter) *Handler {
	return &Handler{
		service:     service,
		rateLimiter: rateLimiter,
	}
}

// RegisterRoutes mendaftarkan seluruh route Smart QR & Lapor Kejahatan ke router group
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	// ==========================================
	// 1. ENDPOINT UTAMA BARU: LAPOR KEJAHATAN WISATA
	// ==========================================
	rg.GET("/crime-reports/categories", h.GetCrimeCategories)
	rg.GET("/reports/crime/categories", h.GetCrimeCategories)
	rg.GET("/crime-reports/ticket/:ticketCode", h.TrackCrimeReportByTicket)
	rg.GET("/reports/crime/ticket/:ticketCode", h.TrackCrimeReportByTicket)
	rg.POST("/crime-reports", h.rateLimiter.Protect("crime_report"), h.PostReportCrime)
	rg.POST("/reports/crime", h.rateLimiter.Protect("crime_report"), h.PostReportCrime)

	// ==========================================
	// 2. SMART QR & ALIAS KOMPATIBEL LAMA (/pungli/*)
	// ==========================================
	rg.GET("/qr/:qrCode", h.GetSmartQRResolution)
	rg.GET("/pungli/verify-qr/:qrCode", h.GetSmartQRResolution)
	rg.POST("/pungli/report", h.rateLimiter.Protect("pungli_report"), h.PostReportCrime)
	rg.POST("/reports/pungli", h.rateLimiter.Protect("pungli_report"), h.PostReportCrime)

	// ==========================================
	// 3. COMMAND CENTER ADMIN / PETUGAS (JWT RBAC)
	// ==========================================
	authOfficer := middleware.RequireRoles("admin_dispar", "pokdarwis")
	authAdminOnly := middleware.RequireRoles("admin_dispar")

	// Rute Utama Admin Lapor Kejahatan
	rg.GET("/crime-reports", authOfficer, h.GetCrimeReportsAdmin)
	rg.GET("/reports/crime", authOfficer, h.GetCrimeReportsAdmin)
	rg.PATCH("/crime-reports/:id/status", authOfficer, h.UpdateCrimeStatusAdmin)
	rg.PUT("/crime-reports/:id/status", authOfficer, h.UpdateCrimeStatusAdmin)
	rg.PATCH("/reports/crime/:id/status", authOfficer, h.UpdateCrimeStatusAdmin)
	rg.PUT("/reports/crime/:id/status", authOfficer, h.UpdateCrimeStatusAdmin)

	adminCrime := rg.Group("/admin/crime-reports")
	adminCrime.Use(authOfficer)
	{
		adminCrime.GET("", h.GetCrimeReportsAdmin)
		adminCrime.PATCH("/:id/status", h.UpdateCrimeStatusAdmin)
		adminCrime.PUT("/:id/status", h.UpdateCrimeStatusAdmin)
	}

	// Alias Kompatibel Admin Lama (/pungli/reports & /admin/pungli)
	rg.GET("/pungli/reports", authOfficer, h.GetCrimeReportsAdmin)
	rg.GET("/reports/pungli", authOfficer, h.GetCrimeReportsAdmin)
	rg.PATCH("/pungli/reports/:id/status", authAdminOnly, h.UpdateCrimeStatusAdmin)
	rg.PUT("/pungli/reports/:id/status", authAdminOnly, h.UpdateCrimeStatusAdmin)
	rg.PATCH("/reports/pungli/:id/status", authOfficer, h.UpdateCrimeStatusAdmin)
	rg.PUT("/reports/pungli/:id/status", authOfficer, h.UpdateCrimeStatusAdmin)

	admin := rg.Group("/admin/pungli")
	admin.Use(authOfficer)
	{
		admin.GET("/reports", h.GetCrimeReportsAdmin)
		admin.PATCH("/:id/status", authAdminOnly, h.UpdateCrimeStatusAdmin)
		admin.PUT("/:id/status", authAdminOnly, h.UpdateCrimeStatusAdmin)
	}
}

// GetSmartQRResolution GET /api/v1/qr/:qrCode
func (h *Handler) GetSmartQRResolution(c *gin.Context) {
	qrCode := strings.TrimSpace(c.Param("qrCode"))

	resp, err := h.service.ResolveSmartQR(qrCode)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "QR_PLACARD_NOT_FOUND",
			"message": fmt.Sprintf("Kode Plang Smart QR '%s' tidak terdaftar di database Dispar Sumbar.", qrCode),
		})
		return
	}

	c.JSON(http.StatusOK, resp)
}

// GetCrimeCategories GET /api/v1/crime-reports/categories
func (h *Handler) GetCrimeCategories(c *gin.Context) {
	cats, sevs, authorities := h.service.GetCrimeCategories()
	c.JSON(http.StatusOK, gin.H{
		"status":      "ok",
		"categories":  cats,
		"severities":  sevs,
		"authorities": authorities,
		"statuses":    []string{"Masuk", "Diverifikasi", "Diteruskan ke Polisi", "Ditindaklanjuti", "Selesai", "Ditolak"},
	})
}

// TrackCrimeReportByTicket GET /api/v1/crime-reports/ticket/:ticketCode
func (h *Handler) TrackCrimeReportByTicket(c *gin.Context) {
	ticketCode := strings.TrimSpace(c.Param("ticketCode"))
	rep, err := h.service.TrackCrimeReportByTicket(ticketCode)
	if err != nil {
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "CRIME_TICKET_NOT_FOUND",
			"message": fmt.Sprintf("Tiket laporan kejahatan '%s' tidak ditemukan.", ticketCode),
		})
		return
	}
	c.JSON(http.StatusOK, gin.H{
		"status": "ok",
		"report": rep,
	})
}

// PostReportCrime POST /api/v1/crime-reports (juga alias /api/v1/reports/crime & /api/v1/pungli/report)
func (h *Handler) PostReportCrime(c *gin.Context) {
	var req CreateCrimeReportRequest
	contentType := strings.ToLower(c.GetHeader("Content-Type"))
	uploadFormat := "url"

	if strings.HasPrefix(contentType, "multipart/form-data") {
		_ = c.Request.ParseMultipartForm(32 << 20)
		req.DestinationID = c.PostForm("destination_id")
		req.DestinationName = c.PostForm("destination_name")
		req.LocationName = c.PostForm("location_name")
		req.Location = c.PostForm("location")
		req.UserID = c.PostForm("user_id")
		req.ReporterName = c.PostForm("reporter_name")
		req.ReporterContact = c.PostForm("reporter_contact")
		if rawAnon := strings.ToLower(strings.TrimSpace(c.PostForm("is_anonymous"))); rawAnon != "" {
			val := rawAnon == "true" || rawAnon == "1" || rawAnon == "yes"
			req.IsAnonymous = &val
		}
		req.CrimeCategory = c.PostForm("crime_category")
		req.IncidentCategory = c.PostForm("incident_category")
		req.IncidentType = c.PostForm("incident_type")
		req.ReportType = c.PostForm("report_type")
		req.Tab = c.PostForm("tab")
		req.FacilityType = c.PostForm("facility_type")
		req.JenisFasilitas = c.PostForm("jenis_fasilitas")
		req.Severity = c.PostForm("severity")
		req.IncidentTime = c.PostForm("incident_time")
		req.LocationDetail = c.PostForm("location_detail")
		req.PhotoEvidence = c.PostForm("photo_evidence")
		if strings.TrimSpace(req.PhotoEvidence) == "" {
			req.PhotoEvidence = c.PostForm("photo_evidence_url")
		}
		req.VideoEvidence = c.PostForm("video_evidence")
		if strings.TrimSpace(req.VideoEvidence) == "" {
			req.VideoEvidence = c.PostForm("video_evidence_url")
		}
		req.Description = c.PostForm("description")
		req.AssignedAuthority = c.PostForm("assigned_authority")

		if v, err := strconv.ParseFloat(c.PostForm("loss_amount_idr"), 64); err == nil {
			req.LossAmountIDR = v
		}
		if v, err := strconv.ParseFloat(c.PostForm("charged_amount_idr"), 64); err == nil {
			req.ChargedAmountIDR = v
		}
		if v, err := strconv.ParseFloat(c.PostForm("amount"), 64); err == nil {
			req.Amount = v
		}
		if v, err := strconv.ParseFloat(c.PostForm("nominal_pungli"), 64); err == nil {
			req.NominalPungli = v
		}
		if v, err := strconv.ParseFloat(c.PostForm("latitude"), 64); err == nil {
			req.Latitude = v
		}
		if v, err := strconv.ParseFloat(c.PostForm("longitude"), 64); err == nil {
			req.Longitude = v
		}
		uploadFormat = "multipart"

		// Simpan file bukti foto nyata bila dilampirkan (field 'photo' atau 'photo_file')
		photoHeader, err := c.FormFile("photo")
		if err != nil {
			photoHeader, err = c.FormFile("photo_file")
		}
		if err == nil && photoHeader != nil {
			if f, openErr := photoHeader.Open(); openErr == nil {
				rawBytes, readErr := io.ReadAll(io.LimitReader(f, (10<<20)+1))
				_ = f.Close()
				if readErr == nil && len(rawBytes) > 0 {
					savedURL, saveErr := h.service.SaveCrimeMediaEvidence(rawBytes, photoHeader.Filename, photoHeader.Header.Get("Content-Type"), false)
					if saveErr != nil {
						c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": saveErr.Error()})
						return
					}
					req.PhotoEvidence = savedURL
				}
			}
		}

		// Simpan file bukti video nyata bila dilampirkan (field 'video' atau 'video_file')
		videoHeader, err := c.FormFile("video")
		if err != nil {
			videoHeader, err = c.FormFile("video_file")
		}
		if err == nil && videoHeader != nil {
			if f, openErr := videoHeader.Open(); openErr == nil {
				rawBytes, readErr := io.ReadAll(io.LimitReader(f, (25<<20)+1))
				_ = f.Close()
				if readErr == nil && len(rawBytes) > 0 {
					savedURL, saveErr := h.service.SaveCrimeMediaEvidence(rawBytes, videoHeader.Filename, videoHeader.Header.Get("Content-Type"), true)
					if saveErr != nil {
						c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": saveErr.Error()})
						return
					}
					req.VideoEvidence = savedURL
				}
			}
		}
	} else {
		_ = c.ShouldBindJSON(&req)
		if req.CrimeCategory == "" && req.IncidentCategory != "" {
			req.CrimeCategory = req.IncidentCategory
		}
		if req.CrimeCategory == "" && req.IncidentType != "" {
			req.CrimeCategory = req.IncidentType
		}
		if req.ChargedAmountIDR <= 0 && (req.OfficialPriceIDR > 0 || req.OverchargeIDR > 0) {
			req.ChargedAmountIDR = req.OfficialPriceIDR + req.OverchargeIDR
		}
		if req.PhotoBase64 != "" {
			uploadFormat = "base64"
		}
	}

	resp, err := h.service.SubmitCrimeReport(req, uploadFormat)
	if err != nil {
		c.JSON(http.StatusBadRequest, gin.H{"status": "error", "message": err.Error()})
		return
	}

	c.JSON(http.StatusCreated, resp)
}

// GetCrimeReportsAdmin GET /api/v1/crime-reports & /api/v1/admin/crime-reports (beserta alias lama)
func (h *Handler) GetCrimeReportsAdmin(c *gin.Context) {
	filter := CrimeReportFilterParams{
		Status:        strings.TrimSpace(c.Query("status")),
		CrimeCategory: strings.TrimSpace(c.Query("crime_category")),
		Severity:      strings.TrimSpace(c.Query("severity")),
		Authority:     strings.TrimSpace(c.Query("authority")),
		DestinationID: strings.TrimSpace(c.Query("destination_id")),
	}
	if filter.CrimeCategory == "" {
		filter.CrimeCategory = strings.TrimSpace(c.Query("category"))
	}
	if filter.Authority == "" {
		filter.Authority = strings.TrimSpace(c.Query("assigned_authority"))
	}

	reports := h.service.GetCrimeReports(filter)

	c.JSON(http.StatusOK, gin.H{
		"status":         "ok",
		"filter_status":  filter.Status,
		"crime_category": filter.CrimeCategory,
		"severity":       filter.Severity,
		"authority":      filter.Authority,
		"total_reports":  len(reports),
		"reports":        reports,
	})
}

// UpdateCrimeStatusAdmin PATCH & PUT /api/v1/crime-reports/:id/status & /api/v1/admin/crime-reports/:id/status
func (h *Handler) UpdateCrimeStatusAdmin(c *gin.Context) {
	idOrTicket := c.Param("id")

	var req UpdateCrimeStatusRequest
	if err := c.ShouldBindJSON(&req); err != nil || strings.TrimSpace(req.Status) == "" {
		c.JSON(http.StatusBadRequest, gin.H{
			"status":  "error",
			"code":    "INVALID_STATUS_PAYLOAD",
			"message": "Field 'status' wajib diisi (Masuk, Diverifikasi, Diteruskan ke Polisi, Ditindaklanjuti, Selesai, atau Ditolak).",
		})
		return
	}

	resp, err := h.service.UpdateReportStatus(idOrTicket, req)
	if err != nil {
		if err.Error() == "INVALID_STATUS_PAYLOAD" {
			c.JSON(http.StatusBadRequest, gin.H{
				"status":  "error",
				"code":    "INVALID_STATUS_PAYLOAD",
				"message": "Nilai 'status' tidak valid. Gunakan: Masuk, Diverifikasi, Diteruskan ke Polisi, Ditindaklanjuti, Selesai, atau Ditolak.",
			})
			return
		}
		c.JSON(http.StatusNotFound, gin.H{
			"status":  "error",
			"code":    "REPORT_NOT_FOUND",
			"message": fmt.Sprintf("Tiket laporan kejahatan '%s' tidak ditemukan.", idOrTicket),
		})
		return
	}

	c.JSON(http.StatusOK, resp)
}
