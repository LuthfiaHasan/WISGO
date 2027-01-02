package gamification

import (
	"bytes"
	"errors"
	"fmt"
	"html/template"
	"io"
	"math"
	"net/http"
	"strconv"
	"strings"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/middleware"
	"github.com/gin-gonic/gin"
)

// Handler menangani request HTTP untuk domain Paspor Digital Minang, Anti-Fake GPS, dan Sertifikat Gubernur (Gin Framework)
type Handler struct {
	service     Service
	rateLimiter *middleware.TokenBucketRateLimiter
}

// NewHandler membuat instance handler baru
func NewHandler(service Service) *Handler {
	return &Handler{service: service}
}

// WithRateLimiter memasang TokenBucketRateLimiter pada endpoint sensitif gamifikasi (POST /checkin)
func (h *Handler) WithRateLimiter(rl *middleware.TokenBucketRateLimiter) *Handler {
	h.rateLimiter = rl
	return h
}

// RegisterRoutes mendaftarkan rute-rute gamifikasi ke Gin RouterGroup
func (h *Handler) RegisterRoutes(rg *gin.RouterGroup) {
	adminOnly := middleware.RequireRoles("admin_dispar", "admin_utama")
	requireAuth := middleware.RequireAuth()
	checkinHandlers := []gin.HandlerFunc{requireAuth}
	if h.rateLimiter != nil {
		checkinHandlers = append(checkinHandlers, h.rateLimiter.Protect("gamification_checkin"))
	}
	checkinHandlers = append(checkinHandlers, h.ValidateGPSCheckIn)

	rg.GET("/gamification/spots", h.GetIconicSpots)
	rg.PUT("/gamification/admin/iconic-spots", adminOnly, h.UpdateIconicSpots)
	rg.POST("/gamification/checkin", checkinHandlers...)
	rg.GET("/gamification/passport", h.GetDigitalPassport)
	rg.GET("/gamification/trips", h.GetUserTrips)
	rg.POST("/gamification/certificate", requireAuth, h.GenerateGovernorCertificate)
	rg.GET("/gamification/certificate", requireAuth, h.GenerateGovernorCertificate)
	rg.GET("/gamification/certificate/download", h.DownloadGovernorCertificateHTML)
	rg.GET("/gamification/leaderboard", h.GetLeaderboard)

	// Tab 1: Challenges CRUD, Progres & Klaim 2-Tahap
	rg.GET("/gamification/challenges", h.GetChallenges)
	rg.POST("/gamification/challenges/:id/claim", requireAuth, h.ClaimChallenge)
	rg.GET("/gamification/admin/challenges", adminOnly, h.ListAdminChallenges)
	rg.POST("/gamification/admin/challenges", adminOnly, h.CreateChallenge)
	rg.PUT("/gamification/admin/challenges/:id", adminOnly, h.UpdateChallenge)
	rg.DELETE("/gamification/admin/challenges/:id", adminOnly, h.DeleteChallenge)
	rg.GET("/gamification/admin/challenge-claims", adminOnly, h.ListChallengeClaims)
	rg.PUT("/gamification/admin/challenge-claims/:id/approve", adminOnly, h.ApproveChallengeClaim)

	// Tab 2, 3, 4: Adventurer Levels, Jejak Profiles + Verify XP, & Share Templates
	rg.GET("/gamification/levels", h.GetAdventurerLevels)
	rg.PUT("/gamification/admin/levels/:level", adminOnly, h.UpdateAdventurerLevel)
	rg.GET("/gamification/admin/profiles", adminOnly, h.ListAdminProfiles)
	rg.POST("/gamification/admin/profiles/:userId/verify-xp", adminOnly, h.VerifyUserXP)
	rg.GET("/gamification/share-templates", h.ListShareTemplates)
	rg.PUT("/gamification/admin/share-templates/:id", adminOnly, h.UpdateShareTemplate)
}

// extractAuthenticatedUserID mengekstrak user_id dari Bearer JWT atau HttpOnly cookie yang terverifikasi.
func extractAuthenticatedUserID(c *gin.Context) string {
	if ctxUID := strings.TrimSpace(c.GetString("user_id")); ctxUID != "" {
		return ctxUID
	}
	token := middleware.ExtractBearerOrCookieToken(c)
	if token == "" {
		return ""
	}
	if _, uid, ok := middleware.ResolveTokenRole(token); ok {
		return strings.TrimSpace(uid)
	}
	return ""
}

// resolveVerifiedUserID memastikan user_id pada payload/query cocok dengan sesi autentikasi (Bearer atau Cookie).
func resolveVerifiedUserID(c *gin.Context, requestedUserID string) (string, int, string) {
	reqUID := strings.TrimSpace(requestedUserID)
	tokenUID := extractAuthenticatedUserID(c)
	if tokenUID != "" {
		if reqUID == "" {
			return tokenUID, 0, ""
		}
		if !strings.EqualFold(reqUID, tokenUID) {
			return "", http.StatusForbidden, "user_id tidak sesuai dengan sesi token autentikasi"
		}
		return tokenUID, 0, ""
	}
	return reqUID, 0, ""
}

// GetIconicSpots menangani GET /api/v1/gamification/spots
func (h *Handler) GetIconicSpots(c *gin.Context) {
	spots := h.service.GetIconicSpots()
	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d destinasi ikonik Paspor Digital Minang berhasil dimuat", len(spots)), map[string]interface{}{
		"total": len(spots),
		"spots": spots,
	})
}

// UpdateIconicSpots menangani PUT /api/v1/gamification/admin/iconic-spots (Admin Dispar)
func (h *Handler) UpdateIconicSpots(c *gin.Context) {
	var req UpdateIconicSpotsRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload daftar destinasi ikonik tidak valid")
		return
	}

	updated, err := h.service.UpdateIconicSpots(req)
	if err != nil {
		if strings.Contains(err.Error(), "tidak ditemukan") {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}
		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d destinasi ikonik Paspor Digital berhasil diperbarui oleh Admin", len(updated)), map[string]interface{}{
		"total": len(updated),
		"spots": updated,
	})
}

// ValidateGPSCheckIn menangani POST /api/v1/gamification/checkin
func (h *Handler) ValidateGPSCheckIn(c *gin.Context) {
	var req CheckInRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload check-in tidak valid atau user_id belum diisi")
		return
	}

	verifiedUID, statusCode, errMsg := resolveVerifiedUserID(c, req.UserID)
	if statusCode != 0 {
		common.Error(c, statusCode, errMsg, gin.H{"code": "USER_ID_MISMATCH"})
		return
	}
	req.UserID = verifiedUID

	if strings.TrimSpace(req.UserID) == "" {
		common.Error(c, http.StatusBadRequest, "user_id wajib disertakan untuk melakukan check-in GPS paspor digital", gin.H{
			"code": "MISSING_USER_ID",
		})
		return
	}

	res, err := h.service.ValidateGPSCheckIn(req)
	if err != nil {
		var gpsErr *GPSCheckInError
		if errors.As(err, &gpsErr) {
			common.Error(c, http.StatusBadRequest, gpsErr.Error(), map[string]interface{}{
				"is_within_radius": false,
				"distance_meters":  math.Round(gpsErr.Distance*10) / 10,
				"max_radius":       gpsErr.EffectiveMaxRadius(),
				"destination_name": gpsErr.SpotName,
			})
			return
		}

		var lowAccErr *LowGPSAccuracyError
		if errors.As(err, &lowAccErr) {
			common.Error(c, http.StatusBadRequest, lowAccErr.Error(), map[string]interface{}{
				"code":            "LOW_GPS_ACCURACY",
				"accuracy_meters": math.Round(lowAccErr.AccuracyMeters*10) / 10,
				"max_accuracy":    lowAccErr.MaxMeters,
			})
			return
		}

		var travelErr *ImpossibleTravelError
		if errors.As(err, &travelErr) {
			common.Error(c, http.StatusBadRequest, travelErr.Error(), map[string]interface{}{
				"code":            "IMPOSSIBLE_TRAVEL_SPEED",
				"distance_meters": math.Round(travelErr.DistanceMeters*10) / 10,
				"elapsed_seconds": math.Round(travelErr.ElapsedSeconds*10) / 10,
			})
			return
		}

		if strings.Contains(err.Error(), "tidak ditemukan") {
			common.Error(c, http.StatusNotFound, err.Error())
			return
		}

		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	if res.AlreadyCheckedIn {
		common.Success(
			c,
			http.StatusOK,
			fmt.Sprintf("Anda sudah pernah check-in di '%s' sebelumnya (%d/%d titik)", res.DestinationName, res.TotalStamps, res.MaxStamps),
			res,
		)
		return
	}

	common.Success(
		c,
		http.StatusOK,
		fmt.Sprintf("Check-in GPS Valid! Anda berhasil membuka stempel '%s' (%d/%d titik)", res.BadgeEarned, res.TotalStamps, res.MaxStamps),
		res,
	)
}

// GetDigitalPassport menangani GET /api/v1/gamification/passport
func (h *Handler) GetDigitalPassport(c *gin.Context) {
	userID, statusCode, errMsg := resolveVerifiedUserID(c, c.Query("user_id"))
	if statusCode != 0 {
		common.Error(c, statusCode, errMsg, gin.H{"code": "USER_ID_MISMATCH"})
		return
	}
	if userID == "" {
		common.Error(c, http.StatusBadRequest, "user_id wajib disertakan untuk memuat Paspor Digital", gin.H{
			"code": "MISSING_USER_ID",
		})
		return
	}

	res, err := h.service.GetDigitalPassport(userID)
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses gamifikasi.", err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Rekapitulasi Paspor Digital Minang: %d dari %d titik ikonik terkumpul", res.TotalStamps, res.RequiredStamps), res)
}

// GenerateGovernorCertificate menangani POST & GET /api/v1/gamification/certificate
func (h *Handler) GenerateGovernorCertificate(c *gin.Context) {
	var req CertificateRequest
	if c.Request.Method == http.MethodPost {
		_ = c.ShouldBindJSON(&req)
	}
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}
	if strings.TrimSpace(req.FullName) == "" {
		req.FullName = strings.TrimSpace(c.Query("full_name"))
	}
	verifiedUID, statusCode, errMsg := resolveVerifiedUserID(c, req.UserID)
	if statusCode != 0 {
		common.Error(c, statusCode, errMsg, gin.H{"code": "USER_ID_MISMATCH"})
		return
	}
	req.UserID = verifiedUID

	if strings.TrimSpace(req.UserID) == "" {
		common.Error(c, http.StatusBadRequest, "user_id wajib disertakan untuk menerbitkan sertifikat", gin.H{
			"code": "MISSING_USER_ID",
		})
		return
	}

	cert, isAlreadyIssued, err := h.service.GenerateGovernorCertificate(req)
	if err != nil {
		var ineligErr *IneligibleCertificateError
		if errors.As(err, &ineligErr) {
			common.Error(c, http.StatusBadRequest, ineligErr.Error(), map[string]interface{}{
				"xp_current":  ineligErr.Collected,
				"xp_required": ineligErr.Required,
				"tier_name":   ineligErr.TierName,
				"is_eligible": false,
			})
			return
		}

		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}

	if isAlreadyIssued {
		common.Success(c, http.StatusOK, "Sertifikat Digital Gubernur Anda sudah aktif dan terverifikasi", cert)
		return
	}

	common.Success(c, http.StatusCreated, "Selamat! Sertifikat Digital Resmi Gubernur Sumatera Barat berhasil diterbitkan", cert)
}

// GetLeaderboard menangani GET /api/v1/gamification/leaderboard
func (h *Handler) GetLeaderboard(c *gin.Context) {
	limit := 20
	if raw := strings.TrimSpace(c.Query("limit")); raw != "" {
		if parsed, err := strconv.Atoi(raw); err == nil && parsed > 0 {
			limit = parsed
		}
	}

	entries, err := h.service.GetLeaderboard(limit)
	if err != nil {
		common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses gamifikasi.", err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Papan peringkat penjelajah (%d peserta) berhasil dimuat", len(entries)), map[string]interface{}{
		"total":       len(entries),
		"leaderboard": entries,
	})
}

var governorCertificateHTMLTmpl = template.Must(template.New("gov_cert").Parse(`<!DOCTYPE html>
<html lang="id">
<head>
<meta charset="utf-8" />
<meta name="viewport" content="width=device-width, initial-scale=1" />
<title>Sertifikat Digital Gubernur Sumbar — {{.CertificateID}}</title>
<style>
  body { font-family: Georgia, "Times New Roman", serif; background: #f6f2e8; color: #1b281e; margin: 0; padding: 24px; }
  .sheet { max-width: 820px; margin: 0 auto; background: #fffdf8; border: 6px double #c89242; border-radius: 16px; padding: 40px 44px; box-shadow: 0 10px 30px rgba(0,0,0,.08); }
  .eyebrow { text-align: center; font-family: system-ui, sans-serif; font-size: 12px; font-weight: 800; letter-spacing: 2px; color: #5b695e; }
  .agency { text-align: center; font-family: system-ui, sans-serif; font-size: 20px; font-weight: 900; letter-spacing: 2px; color: #183a24; margin-top: 4px; }
  .divider { width: 120px; height: 3px; background: #c89242; margin: 16px auto 22px; }
  .title { text-align: center; font-size: 30px; font-weight: 900; color: #b57e2e; letter-spacing: 1.5px; margin: 0; }
  .subtitle { text-align: center; font-family: system-ui, sans-serif; font-size: 13px; font-weight: 800; color: #1b281e; margin-top: 6px; }
  .given { text-align: center; font-style: italic; color: #5b695e; margin-top: 26px; font-size: 14px; }
  .recipient { text-align: center; font-size: 32px; font-weight: 700; color: #183a24; margin: 10px 0 16px; }
  .desc { text-align: center; font-size: 14px; line-height: 1.65; max-width: 640px; margin: 0 auto; color: #2f3b32; }
  .footer { display: flex; justify-content: space-between; align-items: flex-end; margin-top: 44px; gap: 24px; font-family: system-ui, sans-serif; }
  .meta { font-size: 11px; color: #5b695e; line-height: 1.7; }
  .meta strong { color: #183a24; }
  .sig { text-align: center; min-width: 240px; }
  .sig-title { font-size: 11px; font-weight: 700; color: #1b281e; }
  .sig-line { border-top: 1px solid #444; margin: 44px 0 6px; }
  .sig-name { font-size: 12px; font-weight: 800; color: #183a24; }
  .actions { text-align: center; margin-top: 24px; }
  .btn-print { background: #183a24; color: #fff; border: 0; border-radius: 10px; padding: 12px 22px; font-family: system-ui, sans-serif; font-weight: 700; font-size: 13px; cursor: pointer; }
  @media print {
    body { background: #fff; padding: 0; }
    .sheet { box-shadow: none; border-radius: 0; }
    .actions { display: none; }
  }
</style>
</head>
<body>
  <div class="sheet">
    <div class="eyebrow">PEMERINTAH PROVINSI SUMATERA BARAT</div>
    <div class="agency">DINAS PARIWISATA · WISGO RANCAK.IN</div>
    <div class="divider"></div>
    <h1 class="title">PIAGAM PENGHARGAAN</h1>
    <div class="subtitle">{{if gt .TotalSpotsVisited 0}}PENAKLUK {{.TotalSpotsVisited}} DESTINASI IKONIK PASPOR DIGITAL RANAH MINANG{{else}}PENJELAJAH TIER 5 PASPOR DIGITAL RANAH MINANG{{end}}</div>
    <div class="given">Diberikan dengan hormat kepada:</div>
    <div class="recipient">{{.RecipientName}}</div>
    <p class="desc">
      {{if gt .TotalSpotsVisited 0}}Telah berhasil menuntaskan penjelajahan <strong>{{.TotalSpotsVisited}} Destinasi Ikonik Sumatera Barat</strong> dan mencapai kualifikasi resmi Paspor Digital Dinas Pariwisata Provinsi Sumatera Barat.{{else}}Telah berhasil mencapai peringkat <strong>Tier 5 Paspor Digital WISGO</strong> melalui kontribusi penjelajahan resmi Dinas Pariwisata Provinsi Sumatera Barat.{{end}}
    </p>
    <div class="footer">
      <div class="meta">
        <div>No. Sertifikat: <strong>{{.CertificateID}}</strong></div>
        <div>Tanggal Terbit: <strong>{{.IssuedAtFormatted}}</strong></div>
        <div>Verifikasi: <strong>{{.VerificationURL}}</strong></div>
      </div>
      <div class="sig">
        <div class="sig-title">{{.SignatoryTitle}}</div>
        <div class="sig-line"></div>
        <div class="sig-name">{{.SignatoryName}}</div>
      </div>
    </div>
  </div>
  <div class="actions">
    <button class="btn-print" onclick="window.print()">Cetak / Simpan sebagai PDF</button>
  </div>
</body>
</html>`))

// DownloadGovernorCertificateHTML menangani GET /api/v1/gamification/certificate/download?user_id=...
func (h *Handler) DownloadGovernorCertificateHTML(c *gin.Context) {
	userID, statusCode, errMsg := resolveVerifiedUserID(c, c.Query("user_id"))
	if statusCode != 0 {
		common.Error(c, statusCode, errMsg, gin.H{"code": "USER_ID_MISMATCH"})
		return
	}
	if userID == "" {
		common.Error(c, http.StatusBadRequest, "user_id wajib disertakan untuk mengunduh sertifikat", gin.H{
			"code": "MISSING_USER_ID",
		})
		return
	}

	cert, exists := h.service.GetIssuedCertificate(userID)
	if !exists || cert == nil {
		common.Error(c, http.StatusNotFound, "Sertifikat Gubernur belum diterbitkan untuk pengguna ini")
		return
	}

	view := struct {
		CertificateID     string
		RecipientName     string
		TotalSpotsVisited int
		IssuedAtFormatted string
		SignatoryTitle    string
		SignatoryName     string
		VerificationURL   string
	}{
		CertificateID:     cert.CertificateID,
		RecipientName:     cert.RecipientName,
		TotalSpotsVisited: cert.TotalSpotsVisited,
		IssuedAtFormatted: cert.IssuedAt.Format("02 Jan 2006"),
		SignatoryTitle:    cert.SignatoryTitle,
		SignatoryName:     cert.SignatoryName,
		VerificationURL:   cert.VerificationURL,
	}

	var buf bytes.Buffer
	if err := governorCertificateHTMLTmpl.Execute(&buf, view); err != nil {
		common.Error(c, http.StatusInternalServerError, "Gagal merender halaman cetak sertifikat")
		return
	}

	c.Data(http.StatusOK, "text/html; charset=utf-8", buf.Bytes())
}

func respondChallengeError(c *gin.Context, err error) {
	var valErr *ChallengeValidationError
	if errors.As(err, &valErr) {
		common.Error(c, http.StatusBadRequest, valErr.Error())
		return
	}
	var ineligErr *IneligibleChallengeClaimError
	if errors.As(err, &ineligErr) {
		remaining := ineligErr.Required - ineligErr.Collected
		if remaining < 0 {
			remaining = 0
		}
		common.Error(c, http.StatusBadRequest, ineligErr.Error(), map[string]interface{}{
			"progress_count":           ineligErr.Collected,
			"target_destination_count": ineligErr.Required,
			"remaining_destinations":   remaining,
		})
		return
	}
	if errors.Is(err, ErrChallengeNotFound) || errors.Is(err, ErrUserNotFound) || errors.Is(err, ErrClaimNotFound) || errors.Is(err, ErrLevelNotFound) || errors.Is(err, ErrShareTemplateNotFound) {
		common.Error(c, http.StatusNotFound, err.Error())
		return
	}
	if errors.Is(err, ErrChallengeInactive) || errors.Is(err, ErrClaimNotReady) {
		common.Error(c, http.StatusBadRequest, err.Error())
		return
	}
	common.LogAndRespondInternalError(c, "Terjadi kesalahan internal saat memproses gamifikasi.", err)
}

// GetChallenges menangani GET /api/v1/gamification/challenges
func (h *Handler) GetChallenges(c *gin.Context) {
	userID, statusCode, errMsg := resolveVerifiedUserID(c, c.Query("user_id"))
	if statusCode != 0 {
		common.Error(c, statusCode, errMsg, gin.H{"code": "USER_ID_MISMATCH"})
		return
	}

	challenges, err := h.service.GetChallengesForUser(userID)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d tantangan Paspor Digital berhasil dimuat", len(challenges)), map[string]interface{}{
		"total":      len(challenges),
		"challenges": challenges,
	})
}

// ClaimChallenge menangani POST /api/v1/gamification/challenges/:id/claim
func (h *Handler) ClaimChallenge(c *gin.Context) {
	challengeID := strings.TrimSpace(c.Param("id"))

	var req ClaimChallengeRequest
	if err := c.ShouldBindJSON(&req); err != nil && !errors.Is(err, io.EOF) {
		common.Error(c, http.StatusBadRequest, "Payload klaim tantangan tidak valid")
		return
	}
	if strings.TrimSpace(req.UserID) == "" {
		req.UserID = strings.TrimSpace(c.Query("user_id"))
	}

	verifiedUID, statusCode, errMsg := resolveVerifiedUserID(c, req.UserID)
	if statusCode != 0 {
		common.Error(c, statusCode, errMsg, gin.H{"code": "USER_ID_MISMATCH"})
		return
	}
	if strings.TrimSpace(verifiedUID) == "" {
		common.Error(c, http.StatusBadRequest, "user_id wajib disertakan untuk mengklaim hadiah tantangan", gin.H{
			"code": "MISSING_USER_ID",
		})
		return
	}

	claim, alreadyClaimed, err := h.service.ClaimChallenge(challengeID, verifiedUID)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	if alreadyClaimed {
		msg := "Klaim hadiah sudah diajukan dan menunggu verifikasi Admin Dispar"
		if claim.Status == ClaimStatusDelivered {
			msg = "Hadiah sudah diterbitkan oleh Admin Dispar"
		}
		common.Success(c, http.StatusOK, msg, claim)
		return
	}

	common.Success(c, http.StatusCreated, "Klaim hadiah berhasil diajukan, menunggu verifikasi Admin Dispar", claim)
}

// ListAdminChallenges menangani GET /api/v1/gamification/admin/challenges
func (h *Handler) ListAdminChallenges(c *gin.Context) {
	challenges, err := h.service.ListAdminChallenges()
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d tantangan admin berhasil dimuat", len(challenges)), map[string]interface{}{
		"total":      len(challenges),
		"challenges": challenges,
	})
}

// CreateChallenge menangani POST /api/v1/gamification/admin/challenges
func (h *Handler) CreateChallenge(c *gin.Context) {
	var req UpsertChallengeRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembuatan tantangan tidak valid")
		return
	}

	adminID := strings.TrimSpace(c.GetString("user_id"))
	if adminID == "" {
		adminID = "usr-admin-01"
	}

	created, err := h.service.CreateChallenge(adminID, req)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusCreated, fmt.Sprintf("Tantangan '%s' berhasil dibuat", created.Title), created)
}

// UpdateChallenge menangani PUT /api/v1/gamification/admin/challenges/:id
func (h *Handler) UpdateChallenge(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req UpsertChallengeRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembaruan tantangan tidak valid")
		return
	}

	updated, err := h.service.UpdateChallenge(id, req)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Tantangan '%s' berhasil diperbarui", updated.Title), updated)
}

// DeleteChallenge menangani DELETE /api/v1/gamification/admin/challenges/:id
func (h *Handler) DeleteChallenge(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	if err := h.service.DeleteChallenge(id); err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, "Tantangan berhasil dihapus", map[string]interface{}{
		"deleted_id": id,
	})
}

// ListChallengeClaims menangani GET /api/v1/gamification/admin/challenge-claims
func (h *Handler) ListChallengeClaims(c *gin.Context) {
	claims, err := h.service.ListChallengeClaims()
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d klaim hadiah tantangan berhasil dimuat", len(claims)), map[string]interface{}{
		"total":  len(claims),
		"claims": claims,
	})
}

// ApproveChallengeClaim menangani PUT /api/v1/gamification/admin/challenge-claims/:id/approve
func (h *Handler) ApproveChallengeClaim(c *gin.Context) {
	claimID := strings.TrimSpace(c.Param("id"))

	var req ApproveClaimRequest
	if err := c.ShouldBindJSON(&req); err != nil && !errors.Is(err, io.EOF) {
		common.Error(c, http.StatusBadRequest, "Payload persetujuan klaim hadiah tidak valid")
		return
	}

	claim, alreadyApproved, err := h.service.ApproveChallengeClaim(claimID, req)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	msg := "Hadiah tantangan berhasil disetujui dan diterbitkan (HADIAH_TERKIRIM)"
	if alreadyApproved {
		msg = "Hadiah tantangan sudah diterbitkan sebelumnya"
	}
	common.Success(c, http.StatusOK, msg, claim)
}

// GetAdventurerLevels menangani GET /api/v1/gamification/levels
func (h *Handler) GetAdventurerLevels(c *gin.Context) {
	levels, err := h.service.GetAdventurerLevels()
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d tingkatan level petualang berhasil dimuat", len(levels)), map[string]interface{}{
		"total":  len(levels),
		"levels": levels,
	})
}

// UpdateAdventurerLevel menangani PUT /api/v1/gamification/admin/levels/:level
func (h *Handler) UpdateAdventurerLevel(c *gin.Context) {
	levelNum, err := strconv.Atoi(strings.TrimSpace(c.Param("level")))
	if err != nil || levelNum < 1 || levelNum > 5 {
		common.Error(c, http.StatusBadRequest, "Parameter level harus berupa angka 1 sampai 5")
		return
	}

	var req UpdateAdventurerLevelRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembaruan kriteria level petualang tidak valid")
		return
	}

	updated, err := h.service.UpdateAdventurerLevel(levelNum, req)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Kriteria Level %d (%s) berhasil diperbarui", updated.Level, updated.Name), updated)
}

// ListAdminProfiles menangani GET /api/v1/gamification/admin/profiles
func (h *Handler) ListAdminProfiles(c *gin.Context) {
	profiles, err := h.service.ListAdminProfiles()
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d profil Jejak WISGO berhasil dimuat", len(profiles)), map[string]interface{}{
		"total":    len(profiles),
		"profiles": profiles,
	})
}

// VerifyUserXP menangani POST /api/v1/gamification/admin/profiles/:userId/verify-xp
func (h *Handler) VerifyUserXP(c *gin.Context) {
	userID := strings.TrimSpace(c.Param("userId"))

	var req VerifyUserXPRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload verifikasi XP manual tidak valid")
		return
	}

	adminID := strings.TrimSpace(c.GetString("user_id"))
	if adminID == "" {
		adminID = "admin"
	}

	profile, err := h.service.VerifyUserXP(userID, adminID, req)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusCreated, fmt.Sprintf("Verifikasi jejak manual (+%d XP) berhasil dicatat untuk %s", req.XPDelta, profile.FullName), profile)
}

// ListShareTemplates menangani GET /api/v1/gamification/share-templates
func (h *Handler) ListShareTemplates(c *gin.Context) {
	templates, err := h.service.ListShareTemplates()
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Daftar %d template share Jejak WISGO berhasil dimuat", len(templates)), map[string]interface{}{
		"total":     len(templates),
		"templates": templates,
	})
}

// UpdateShareTemplate menangani PUT /api/v1/gamification/admin/share-templates/:id
func (h *Handler) UpdateShareTemplate(c *gin.Context) {
	id := strings.TrimSpace(c.Param("id"))

	var req UpdateShareTemplateRequest
	if err := c.ShouldBindJSON(&req); err != nil {
		common.Error(c, http.StatusBadRequest, "Payload pembaruan template share Jejak WISGO tidak valid")
		return
	}

	updated, err := h.service.UpdateShareTemplate(id, req)
	if err != nil {
		respondChallengeError(c, err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Template '%s' berhasil diperbarui", updated.TemplateName), updated)
}

// GetUserTrips menangani GET /api/v1/gamification/trips?user_id=<uid> (anti-IDOR)
func (h *Handler) GetUserTrips(c *gin.Context) {
	uid, errCode, errMsg := resolveVerifiedUserID(c, c.Query("user_id"))
	if errCode != 0 {
		common.Error(c, errCode, errMsg)
		return
	}

	resp, err := h.service.GetUserTrips(uid)
	if err != nil {
		common.LogAndRespondInternalError(c, "Gagal memuat riwayat Jejak WISGO wisatawan.", err)
		return
	}

	common.Success(c, http.StatusOK, fmt.Sprintf("Berhasil memuat %d riwayat Jejak WISGO", len(resp.Trips)), resp)
}
