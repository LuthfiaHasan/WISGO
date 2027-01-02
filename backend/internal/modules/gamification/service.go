package gamification

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"errors"
	"fmt"
	"log"
	"math"
	"net/url"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/common"
	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
	"github.com/LuthfiaHasan/WISGO/backend/internal/modules/push"
)

const (
	CheckInXPBonus            = 50
	CheckInPointsBonus        = 100
	DefaultCheckInRadiusM     = 200
	MinCheckInRadiusM         = 50
	MaxCheckInRadiusM         = 2000
	MaxCheckInAccuracyMeters  = 150.0
	MinImpossibleTravelMeters = 2000.0
	MaxTravelSpeedMps         = 70.0 // ~252 km/jam batas wajar perjalanan darat antar destinasi
	PointCreatorXPBonus       = 200
	SourcePointCreator        = "POINT_CREATOR"
)

func normalizeCheckInRadiusM(radius int) int {
	if radius < MinCheckInRadiusM {
		return DefaultCheckInRadiusM
	}
	if radius > MaxCheckInRadiusM {
		return MaxCheckInRadiusM
	}
	return radius
}

// GPSCheckInError error saat jarak GPS melampaui batas maksimal radius validasi destinasi
type GPSCheckInError struct {
	Distance  float64
	MaxRadius float64
	SpotName  string
}

func (e *GPSCheckInError) EffectiveMaxRadius() float64 {
	if e.MaxRadius >= float64(MinCheckInRadiusM) {
		return e.MaxRadius
	}
	return float64(DefaultCheckInRadiusM)
}

func (e *GPSCheckInError) Error() string {
	return fmt.Sprintf("Check-in ditolak (Anti-Fake GPS): Lokasi Anda berjarak %.1f meter dari %s (Maksimal radius valid %.0f meter)", e.Distance, e.SpotName, e.EffectiveMaxRadius())
}

// LowGPSAccuracyError error saat sinyal GPS perangkat terlalu meleset (> MaxCheckInAccuracyMeters)
type LowGPSAccuracyError struct {
	AccuracyMeters float64
	MaxMeters      float64
}

func (e *LowGPSAccuracyError) Error() string {
	return fmt.Sprintf("Sinyal GPS terlalu lemah (akurasi %.0f m, maksimal %.0f m). Pindah ke area terbuka lalu coba lagi.", e.AccuracyMeters, e.MaxMeters)
}

// ImpossibleTravelError error saat perpindahan check-in antar destinasi melampaui kecepatan wajar
type ImpossibleTravelError struct {
	DistanceMeters float64
	ElapsedSeconds float64
	SpeedKmh       float64
}

func (e *ImpossibleTravelError) Error() string {
	return fmt.Sprintf("Check-in ditolak (Anti-Fake GPS): perpindahan %.1f km dalam %.0f detik tidak wajar secara fisik.", e.DistanceMeters/1000.0, e.ElapsedSeconds)
}

// IneligibleCertificateError error saat XP belum mencapai ambang Tier 5 untuk penerbitan sertifikat
type IneligibleCertificateError struct {
	Collected int
	Required  int
	TierName  string
}

func (e *IneligibleCertificateError) Error() string {
	tier := strings.TrimSpace(e.TierName)
	if tier == "" {
		tier = "Wanderer"
	}
	remaining := e.Required - e.Collected
	if remaining < 0 {
		remaining = 0
	}
	return fmt.Sprintf(
		"Sertifikat Gubernur belum dapat diterbitkan. Anda memiliki %d XP dari %d XP yang dibutuhkan untuk mencapai Tier 5 (%s) — kurang %d XP lagi.",
		e.Collected, e.Required, tier, remaining,
	)
}

// CertificateNotifier antarmuka pengiriman notifikasi in-app/push saat Sertifikat Gubernur Tier 5 terbit pertama kali
type CertificateNotifier interface {
	NotifyCertificateIssued(ctx context.Context, ev push.CertificateIssuedEvent) error
}

// ChallengeValidationError error validasi payload tantangan admin (400 Bad Request)
type ChallengeValidationError struct {
	Msg string
}

func (e *ChallengeValidationError) Error() string {
	return e.Msg
}

// Service antarmuka logika bisnis Paspor Digital Minang, Anti-Fake GPS, Sertifikat Gubernur, dan Tantangan
type Service interface {
	GetIconicSpots() []models.IconicSpotItem
	UpdateIconicSpots(req UpdateIconicSpotsRequest) ([]models.IconicSpotItem, error)
	ValidateGPSCheckIn(req CheckInRequest) (*CheckInResponse, error)
	GetDigitalPassport(userID string) (*PassportSummaryResponse, error)
	GenerateGovernorCertificate(req CertificateRequest) (*CertificateResponse, bool, error) // bool isAlreadyIssued
	GetIssuedCertificate(userID string) (*CertificateResponse, bool)
	GetLeaderboard(limit int) ([]LeaderboardEntry, error)

	// Tab 1: Challenges CRUD, Progres & Klaim 2-Tahap
	GetChallengesForUser(userID string) ([]UserChallengeView, error)
	ListAdminChallenges() ([]ChallengeItem, error)
	CreateChallenge(adminID string, req UpsertChallengeRequest) (*ChallengeItem, error)
	UpdateChallenge(id string, req UpsertChallengeRequest) (*ChallengeItem, error)
	DeleteChallenge(id string) error
	ClaimChallenge(challengeID, userID string) (*UserChallengeRewardItem, bool, error)
	ListChallengeClaims() ([]UserChallengeRewardItem, error)
	ApproveChallengeClaim(claimID string, req ApproveClaimRequest) (*UserChallengeRewardItem, bool, error)

	// Tab 2, 3, 4: Adventurer Levels, Jejak Profiles + Verify XP, & Share Templates
	GetAdventurerLevels() ([]AdventurerLevelItem, error)
	UpdateAdventurerLevel(level int, req UpdateAdventurerLevelRequest) (*AdventurerLevelItem, error)
	ListAdminProfiles() ([]AdminUserProfileItem, error)
	VerifyUserXP(userID, verifiedBy string, req VerifyUserXPRequest) (*AdminUserProfileItem, error)
	ListShareTemplates() ([]PostingShareTemplateItem, error)
	UpdateShareTemplate(id string, req UpdateShareTemplateRequest) (*PostingShareTemplateItem, error)
	GetUserTrips(userID string) (*GamificationTripsResponse, error)
	AwardPointCreatorXP(userID, destinationID, destinationName string) (bool, error)
}

type service struct {
	repo         Repository
	certNotifier CertificateNotifier
	nowFn        func() time.Time
	checkInLocks sync.Map // key: userID -> *sync.Mutex
}

func (s *service) lockForUser(userID string) *sync.Mutex {
	mu, _ := s.checkInLocks.LoadOrStore(userID, &sync.Mutex{})
	return mu.(*sync.Mutex)
}

// NewService membuat instance service baru
func NewService(repo Repository) Service {
	return &service{repo: repo, nowFn: time.Now}
}

func (s *service) now() time.Time {
	if s.nowFn != nil {
		return s.nowFn()
	}
	return time.Now()
}

func (s *service) setNowFunc(fn func() time.Time) {
	s.nowFn = fn
}

// AttachCertificateNotifier menghubungkan push.Service agar penerbitan sertifikat Tier 5
// langsung mengirim notifikasi in-app/push tanpa membuat jalur notifikasi baru.
func AttachCertificateNotifier(svc Service, notifier CertificateNotifier) {
	if impl, ok := svc.(*service); ok {
		impl.certNotifier = notifier
	}
}

// resolveTier5Threshold membaca ambang min_xp Level 5 secara dinamis dari tabel adventurer_levels.
func resolveTier5Threshold(levels []AdventurerLevelItem) (int, string) {
	for _, lvl := range levels {
		if lvl.Level == 5 {
			name := strings.TrimSpace(lvl.Name)
			if name == "" {
				name = "Wanderer"
			}
			return lvl.MinXP, name
		}
	}
	if len(levels) > 0 {
		top := levels[len(levels)-1]
		name := strings.TrimSpace(top.Name)
		if name == "" {
			name = "Wanderer"
		}
		return top.MinXP, name
	}
	return 2000, "Wanderer"
}

func (s *service) GetIconicSpots() []models.IconicSpotItem {
	return s.repo.GetIconicSpots()
}

func (s *service) UpdateIconicSpots(req UpdateIconicSpotsRequest) ([]models.IconicSpotItem, error) {
	if req.Spots == nil {
		return nil, errors.New("daftar destinasi ikonik (spots) wajib disertakan")
	}
	for _, spot := range req.Spots {
		if spot.XPReward != nil && *spot.XPReward <= 0 {
			return nil, fmt.Errorf("xp_reward untuk destinasi '%s' harus lebih besar dari 0", strings.TrimSpace(spot.DestinationID))
		}
	}
	return s.repo.SetIconicSpots(req.Spots, req.UpdatedBy)
}

func (s *service) ValidateGPSCheckIn(req CheckInRequest) (*CheckInResponse, error) {
	userID := strings.TrimSpace(req.UserID)
	destID := strings.TrimSpace(req.DestinationID)
	if destID == "" {
		destID = strings.TrimSpace(req.QRPlacardCode)
	}
	if userID == "" || destID == "" {
		return nil, errors.New("user_id dan destination_id atau qr_placard_code wajib diisi")
	}

	// Normalisasi koordinat jika dikirim sebagai user_latitude / user_longitude
	if req.Latitude == 0 && req.UserLatitude != 0 {
		req.Latitude = req.UserLatitude
	}
	if req.Longitude == 0 && req.UserLongitude != 0 {
		req.Longitude = req.UserLongitude
	}

	if math.IsNaN(req.Latitude) || math.IsInf(req.Latitude, 0) ||
		math.IsNaN(req.Longitude) || math.IsInf(req.Longitude, 0) ||
		req.Latitude < -90 || req.Latitude > 90 ||
		req.Longitude < -180 || req.Longitude > 180 {
		return nil, errors.New("koordinat GPS (latitude/longitude) berada di luar rentang bumi yang valid")
	}

	if req.Latitude == 0 && req.Longitude == 0 {
		return nil, errors.New("koordinat GPS (latitude dan longitude) wajib disertakan")
	}

	if !math.IsNaN(req.AccuracyMeters) && !math.IsInf(req.AccuracyMeters, 0) && req.AccuracyMeters > MaxCheckInAccuracyMeters {
		return nil, &LowGPSAccuracyError{
			AccuracyMeters: req.AccuracyMeters,
			MaxMeters:      MaxCheckInAccuracyMeters,
		}
	}

	targetSpot, exists := s.repo.GetSpotByID(destID)
	if !exists {
		return nil, fmt.Errorf("titik destinasi '%s' tidak ditemukan, belum aktif untuk check-in, atau sedang ditutup", destID)
	}

	// Hitung jarak Haversine dalam meter
	distance := common.CalculateHaversineDistance(req.Latitude, req.Longitude, targetSpot.Latitude, targetSpot.Longitude)

	// Validasi Anti-Fake GPS menggunakan radius dinamis per destinasi (default 200m)
	maxRadius := float64(normalizeCheckInRadiusM(targetSpot.CheckInRadiusM))
	if distance > maxRadius {
		return nil, &GPSCheckInError{
			Distance:  distance,
			MaxRadius: maxRadius,
			SpotName:  targetSpot.Name,
		}
	}

	// shortcut: in-process per-user mutex serializes single-instance concurrent check-ins; upgrade to pg_advisory_xact_lock when running >1 API replica.
	spotXP := normalizeSpotXPReward(targetSpot.XPReward)
	var (
		now   time.Time
		isNew bool
	)
	if err := func() error {
		userMu := s.lockForUser(userID)
		userMu.Lock()
		defer userMu.Unlock()

		now = s.now()
		// Cek kecepatan perpindahan wajar terhadap stempel terakhir (lewati untuk check-in ulang idempoten).
		// shortcut: impossible-travel checks against active spots from GetSpotByID; deactivated spots skipped until stamp stores coords.
		existingStamps := s.repo.GetUserPassportStamps(userID)
		if _, alreadyVisited := existingStamps[targetSpot.ID]; !alreadyVisited && len(existingStamps) > 0 {
			var latestSpotID string
			var latestTime time.Time
			for sid, st := range existingStamps {
				if st.CheckedInAt.After(latestTime) {
					latestTime = st.CheckedInAt
					latestSpotID = sid
				}
			}
			if latestSpotID != "" && !latestTime.IsZero() {
				if prevSpot, ok := s.repo.GetSpotByID(latestSpotID); ok {
					jumpMeters := common.CalculateHaversineDistance(prevSpot.Latitude, prevSpot.Longitude, targetSpot.Latitude, targetSpot.Longitude)
					elapsedSec := now.Sub(latestTime).Seconds()
					if jumpMeters > MinImpossibleTravelMeters && elapsedSec >= 0 && elapsedSec < jumpMeters/MaxTravelSpeedMps {
						speedKmh := 0.0
						if elapsedSec > 0 {
							speedKmh = (jumpMeters / elapsedSec) * 3.6
						}
						return &ImpossibleTravelError{
							DistanceMeters: jumpMeters,
							ElapsedSeconds: elapsedSec,
							SpeedKmh:       speedKmh,
						}
					}
				}
			}
		}

		var addErr error
		isNew, addErr = s.repo.AddPassportStamp(userID, targetSpot.ID, now, spotXP)
		return addErr
	}(); err != nil {
		return nil, err
	}

	userStamps := s.repo.GetUserPassportStamps(userID)
	allSpots := s.repo.GetIconicSpots()
	activeStampCount := countActiveStamps(allSpots, userStamps)

	xpEarned := 0
	pointsEarned := 0
	checkedInAt := now
	if isNew {
		xpEarned = spotXP
		pointsEarned = CheckInPointsBonus
		s.maybeAutoIssueTier5Certificate(userID)
	} else if existingStamp, ok := userStamps[targetSpot.ID]; ok {
		checkedInAt = existingStamp.CheckedInAt
	}

	return &CheckInResponse{
		DestinationID:    targetSpot.ID,
		DestinationName:  targetSpot.Name,
		DistanceMeters:   math.Round(distance*10) / 10,
		IsWithinRadius:   true,
		AlreadyCheckedIn: !isNew,
		XPEarned:         xpEarned,
		PointsEarned:     pointsEarned,
		CheckedInAt:      checkedInAt,
		BadgeEarned:      targetSpot.BadgeName,
		TotalStamps:      activeStampCount,
		MaxStamps:        len(allSpots),
	}, nil
}

func countActiveStamps(allSpots []models.IconicSpotItem, userStamps map[string]PassportStamp) int {
	count := 0
	for _, spot := range allSpots {
		if _, ok := userStamps[spot.ID]; ok {
			count++
		}
	}
	return count
}

func (s *service) GetDigitalPassport(userID string) (*PassportSummaryResponse, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, errors.New("user_id wajib disertakan untuk memuat Paspor Digital")
	}

	allSpots := s.repo.GetIconicSpots()
	userStamps := s.repo.GetUserPassportStamps(uid)
	totalRequired := len(allSpots)

	spots := make([]models.IconicSpotItem, len(allSpots))
	totalStamps := 0
	for i, spot := range allSpots {
		item := spot
		item.XPReward = normalizeSpotXPReward(item.XPReward)
		item.CheckInRadiusM = normalizeCheckInRadiusM(item.CheckInRadiusM)
		if stamp, ok := userStamps[spot.ID]; ok {
			item.IsCompleted = true
			t := stamp.CheckedInAt
			item.CompletedAt = &t
			item.XPEarned = normalizeStampXP(stamp.XPEarned)
			totalStamps++
		} else {
			item.IsCompleted = false
			item.CompletedAt = nil
			item.XPEarned = 0
		}
		spots[i] = item
	}

	percent := 0.0
	if totalRequired > 0 {
		percent = (float64(totalStamps) / float64(totalRequired)) * 100.0
		if percent > 100.0 {
			percent = 100.0
		}
	}

	levels, err := s.repo.GetAdventurerLevels()
	if err != nil {
		return nil, err
	}
	if levels == nil {
		levels = []AdventurerLevelItem{}
	}

	approvedChallengeXP, manualBonusXP, err := s.repo.GetUserXPExtras(uid)
	if err != nil {
		return nil, err
	}

	stampXP := 0
	for _, st := range userStamps {
		stampXP += normalizeStampXP(st.XPEarned)
	}
	stampPoints := len(userStamps) * CheckInPointsBonus
	totalXP := stampXP + approvedChallengeXP + manualBonusXP
	totalPoints := stampPoints + approvedChallengeXP
	currentLevel, levelName := computeAdventurerLevel(totalXP, levels)
	tier5MinXP, _ := resolveTier5Threshold(levels)
	xpToTier5 := tier5MinXP - totalXP
	if xpToTier5 < 0 {
		xpToTier5 = 0
	}
	cert, certIssued := s.repo.GetCertificate(uid)

	return &PassportSummaryResponse{
		UserID:                   uid,
		TotalStamps:              totalStamps,
		RequiredStamps:           totalRequired,
		CompletionPercentage:     math.Round(percent*10) / 10,
		IsEligibleForCertificate: certIssued || totalXP >= tier5MinXP,
		TotalXP:                  totalXP,
		TotalPoints:              totalPoints,
		ApprovedChallengeXP:      approvedChallengeXP,
		ManualBonusXP:            manualBonusXP,
		CurrentLevel:             currentLevel,
		LevelName:                levelName,
		Tier5MinXP:               tier5MinXP,
		XPToTier5:                xpToTier5,
		CertificateIssued:        certIssued,
		Certificate:              cert,
		Levels:                   levels,
		Spots:                    spots,
	}, nil
}

func (s *service) maybeAutoIssueTier5Certificate(userID string) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return
	}
	if _, _, err := s.issueCertificateIfEligible(uid, ""); err != nil {
		var ineligErr *IneligibleCertificateError
		if !errors.As(err, &ineligErr) {
			log.Printf("[Gamification WARN] auto-issue Tier 5 certificate failed for user %s: %v", uid, err)
		}
	}
}

func generateGovernorCertID(now time.Time) string {
	var raw [4]byte
	if _, err := rand.Read(raw[:]); err == nil {
		return fmt.Sprintf("WISGO-GUB-SB-%d-%s", now.Year(), strings.ToUpper(hex.EncodeToString(raw[:])))
	}
	return fmt.Sprintf("WISGO-GUB-SB-%d-%08X", now.Year(), now.UnixNano()&0xffffffff)
}

func (s *service) issueCertificateIfEligible(userID, preferredName string) (*CertificateResponse, bool, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, false, errors.New("user_id wajib disertakan untuk menerbitkan sertifikat")
	}

	// Idempoten & melindungi user lama: jika sertifikat sudah pernah terbit, langsung kembalikan
	if cert, exists := s.repo.GetCertificate(uid); exists {
		return cert, true, nil
	}

	levels, err := s.repo.GetAdventurerLevels()
	if err != nil {
		return nil, false, err
	}
	tier5MinXP, tier5Name := resolveTier5Threshold(levels)

	userStamps := s.repo.GetUserPassportStamps(uid)
	allSpots := s.repo.GetIconicSpots()
	totalStamps := countActiveStamps(allSpots, userStamps)
	approvedChallengeXP, manualBonusXP, err := s.repo.GetUserXPExtras(uid)
	if err != nil {
		return nil, false, err
	}
	stampXP := 0
	for _, st := range userStamps {
		stampXP += normalizeStampXP(st.XPEarned)
	}
	totalXP := stampXP + approvedChallengeXP + manualBonusXP

	if totalXP < tier5MinXP {
		return nil, false, &IneligibleCertificateError{
			Collected: totalXP,
			Required:  tier5MinXP,
			TierName:  tier5Name,
		}
	}

	fullName := strings.TrimSpace(preferredName)
	if fullName == "" {
		fullName = strings.TrimSpace(s.repo.GetUserDisplayName(uid))
	}
	if fullName == "" {
		fullName = "Wisatawan Teladan Ranah Minang"
	}

	now := time.Now()
	certID := generateGovernorCertID(now)

	cert := CertificateResponse{
		CertificateID:     certID,
		RecipientName:     fullName,
		IssuedAt:          now,
		TotalSpotsVisited: totalStamps,
		SignatoryTitle:    "Gubernur Sumatera Barat & Kepala Dinas Pariwisata Prov. Sumbar",
		SignatoryName:     "H. Mahyeldi Ansharullah, S.P. (Gubernur Sumbar)",
		VerificationURL:   fmt.Sprintf("https://wisgo.sumbarprov.go.id/verify/cert/%s", certID),
		QRCodeURL:         fmt.Sprintf("https://api.wisgo.sumbarprov.go.id/api/v1/certificates/verify-qr?id=%s", certID),
		PDFDownloadURL:    fmt.Sprintf("/api/v1/gamification/certificate/download?user_id=%s", uid),
	}

	inserted, err := s.repo.SaveCertificate(uid, cert)
	if err != nil {
		return nil, false, err
	}
	if !inserted {
		if existing, exists := s.repo.GetCertificate(uid); exists {
			return existing, true, nil
		}
		return &cert, true, nil
	}

	// Kirim notifikasi tepat sekali saat sertifikat pertama kali berhasil disimpan
	if s.certNotifier != nil {
		_ = s.certNotifier.NotifyCertificateIssued(context.Background(), push.CertificateIssuedEvent{
			UserID:        uid,
			CertificateID: cert.CertificateID,
			RecipientName: cert.RecipientName,
			LevelName:     tier5Name,
			TotalXP:       totalXP,
		})
	}
	return &cert, false, nil
}

func (s *service) GenerateGovernorCertificate(req CertificateRequest) (*CertificateResponse, bool, error) {
	return s.issueCertificateIfEligible(req.UserID, req.FullName)
}

func (s *service) GetIssuedCertificate(userID string) (*CertificateResponse, bool) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, false
	}
	return s.repo.GetCertificate(uid)
}

func (s *service) GetLeaderboard(limit int) ([]LeaderboardEntry, error) {
	if limit <= 0 {
		limit = 20
	}
	if limit > 50 {
		limit = 50
	}
	return s.repo.GetLeaderboard(limit)
}

func computeChallengeProgress(targetIDs []string, userStamps map[string]PassportStamp) []string {
	matched := make([]string, 0, len(targetIDs))
	seen := make(map[string]struct{}, len(targetIDs))
	for _, id := range targetIDs {
		if _, dup := seen[id]; dup {
			continue
		}
		seen[id] = struct{}{}
		if _, ok := userStamps[id]; ok {
			matched = append(matched, id)
		}
	}
	return matched
}

func (s *service) resolveChallengeTargets(req UpsertChallengeRequest) ([]string, []string, error) {
	activeSpots := s.repo.GetIconicSpots()
	byID := make(map[string]models.IconicSpotItem, len(activeSpots))
	byName := make(map[string]models.IconicSpotItem, len(activeSpots))
	for _, spot := range activeSpots {
		byID[strings.ToLower(strings.TrimSpace(spot.ID))] = spot
		byName[strings.ToLower(strings.TrimSpace(spot.Name))] = spot
	}

	resolvedIDs := make([]string, 0, len(req.TargetDestinationIDs)+len(req.TargetDestinations))
	resolvedNames := make([]string, 0, len(req.TargetDestinationIDs)+len(req.TargetDestinations))
	seen := make(map[string]struct{})

	appendCandidate := func(raw string) error {
		trimmed := strings.TrimSpace(raw)
		if trimmed == "" {
			return nil
		}
		key := strings.ToLower(trimmed)
		spot, ok := byID[key]
		if !ok {
			spot, ok = byName[key]
		}
		if !ok {
			if checkInSpot, found := s.repo.GetSpotByID(trimmed); found && checkInSpot != nil {
				spot = *checkInSpot
				ok = true
			}
		}
		if !ok {
			return &ChallengeValidationError{
				Msg: fmt.Sprintf("destinasi '%s' tidak termasuk dalam daftar aktif check-in / Paspor Digital", trimmed),
			}
		}
		if _, dup := seen[spot.ID]; dup {
			return nil
		}
		seen[spot.ID] = struct{}{}
		resolvedIDs = append(resolvedIDs, spot.ID)
		resolvedNames = append(resolvedNames, spot.Name)
		return nil
	}

	for _, id := range req.TargetDestinationIDs {
		if err := appendCandidate(id); err != nil {
			return nil, nil, err
		}
	}
	for _, name := range req.TargetDestinations {
		if err := appendCandidate(name); err != nil {
			return nil, nil, err
		}
	}

	if len(resolvedIDs) == 0 {
		return nil, nil, &ChallengeValidationError{
			Msg: "minimal 1 destinasi target dari spot paspor aktif wajib dipilih",
		}
	}
	return resolvedIDs, resolvedNames, nil
}

func (s *service) buildValidatedChallenge(req UpsertChallengeRequest, adminID string, existing *ChallengeItem) (*ChallengeItem, error) {
	title := strings.TrimSpace(req.Title)
	if title == "" {
		return nil, &ChallengeValidationError{Msg: "judul tantangan (title) wajib diisi"}
	}
	rewardTitle := strings.TrimSpace(req.RewardTitle)
	if rewardTitle == "" {
		return nil, &ChallengeValidationError{Msg: "deskripsi hadiah (reward_title) wajib diisi"}
	}
	if req.RewardPoints < 0 {
		return nil, &ChallengeValidationError{Msg: "reward_points tidak boleh negatif"}
	}
	if req.DurationDays < 0 {
		return nil, &ChallengeValidationError{Msg: "duration_days tidak boleh negatif"}
	}

	resolvedIDs, resolvedNames, err := s.resolveChallengeTargets(req)
	if err != nil {
		return nil, err
	}

	targetCount := req.TargetDestinationCount
	if targetCount <= 0 {
		targetCount = len(resolvedIDs)
	}
	if targetCount > len(resolvedIDs) {
		return nil, &ChallengeValidationError{
			Msg: fmt.Sprintf("target_destination_count (%d) tidak boleh melebihi jumlah destinasi target aktif (%d)", targetCount, len(resolvedIDs)),
		}
	}

	category := strings.TrimSpace(req.Category)
	if category == "" {
		category = "Alam & Geopark"
	}
	rewardType := strings.TrimSpace(req.RewardType)
	if rewardType == "" {
		rewardType = "Sertifikat & XP"
	}

	now := time.Now().UTC()
	createdAt := now
	challengeID := generateChallengeID(now)
	createdBy := strings.TrimSpace(adminID)
	if createdBy == "" {
		createdBy = "usr-admin-01"
	}
	isActive := true

	if existing != nil {
		challengeID = existing.ID
		createdBy = existing.CreatedByAdminID
		createdAt = existing.CreatedAt
		isActive = existing.IsActive
	}
	if req.IsActive != nil {
		isActive = *req.IsActive
	}

	var expiresAt *time.Time
	if req.DurationDays > 0 {
		exp := createdAt.Add(time.Duration(req.DurationDays) * 24 * time.Hour)
		expiresAt = &exp
	}

	return &ChallengeItem{
		ID:                     challengeID,
		CreatedByAdminID:       createdBy,
		Title:                  title,
		CheckinTagline:         strings.TrimSpace(req.CheckinTagline),
		Category:               category,
		Description:            strings.TrimSpace(req.Description),
		TargetDestinationCount: targetCount,
		TargetDestinationIDs:   resolvedIDs,
		TargetDestinations:     resolvedNames,
		RewardTitle:            rewardTitle,
		RewardType:             rewardType,
		RewardPoints:           req.RewardPoints,
		DurationDays:           req.DurationDays,
		IsActive:               isActive,
		CreatedAt:              createdAt,
		ExpiresAt:              expiresAt,
	}, nil
}

func (s *service) GetChallengesForUser(userID string) ([]UserChallengeView, error) {
	challenges, err := s.repo.ListChallenges(false)
	if err != nil {
		return nil, err
	}

	uid := strings.TrimSpace(userID)
	var userStamps map[string]PassportStamp
	var rewardsByChallenge map[string]UserChallengeRewardItem
	if uid != "" {
		userStamps = s.repo.GetUserPassportStamps(uid)
		rewardsByChallenge, err = s.repo.GetUserChallengeRewards(uid)
		if err != nil {
			return nil, err
		}
	}

	views := make([]UserChallengeView, 0, len(challenges))
	for _, ch := range challenges {
		matched := make([]string, 0)
		if uid != "" {
			matched = computeChallengeProgress(ch.TargetDestinationIDs, userStamps)
		}
		view := UserChallengeView{
			ChallengeItem:         ch,
			ProgressCount:         len(matched),
			MatchedDestinationIDs: matched,
			ClaimStatus:           ClaimStatusInProgress,
		}
		if rw, ok := rewardsByChallenge[ch.ID]; ok {
			view.ClaimStatus = rw.Status
			view.CertificateCode = rw.CertificateCode
			view.CertificateURL = rw.CertificateURL
			view.RewardNotes = rw.RewardNotes
			view.ClaimedAt = cloneTimePtr(rw.ClaimedAt)
			view.ApprovedAt = cloneTimePtr(rw.ApprovedAt)
		}
		views = append(views, view)
	}
	return views, nil
}

func (s *service) ListAdminChallenges() ([]ChallengeItem, error) {
	return s.repo.ListChallenges(true)
}

func (s *service) CreateChallenge(adminID string, req UpsertChallengeRequest) (*ChallengeItem, error) {
	item, err := s.buildValidatedChallenge(req, adminID, nil)
	if err != nil {
		return nil, err
	}
	return s.repo.CreateChallenge(*item)
}

func (s *service) UpdateChallenge(id string, req UpsertChallengeRequest) (*ChallengeItem, error) {
	cid := strings.TrimSpace(id)
	if cid == "" {
		return nil, ErrChallengeNotFound
	}
	existing, found, err := s.repo.GetChallengeByID(cid)
	if err != nil {
		return nil, err
	}
	if !found || existing == nil {
		return nil, ErrChallengeNotFound
	}

	item, err := s.buildValidatedChallenge(req, existing.CreatedByAdminID, existing)
	if err != nil {
		return nil, err
	}
	return s.repo.UpdateChallenge(cid, *item)
}

func (s *service) DeleteChallenge(id string) error {
	cid := strings.TrimSpace(id)
	if cid == "" {
		return ErrChallengeNotFound
	}
	return s.repo.DeleteChallenge(cid)
}

func (s *service) ClaimChallenge(challengeID, userID string) (*UserChallengeRewardItem, bool, error) {
	cid := strings.TrimSpace(challengeID)
	if cid == "" {
		return nil, false, ErrChallengeNotFound
	}
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, false, &ChallengeValidationError{Msg: "user_id wajib disertakan"}
	}

	ch, found, err := s.repo.GetChallengeByID(cid)
	if err != nil {
		return nil, false, err
	}
	if !found || ch == nil {
		return nil, false, ErrChallengeNotFound
	}

	if !ch.IsActive || (ch.ExpiresAt != nil && ch.ExpiresAt.Before(time.Now().UTC())) {
		return nil, false, ErrChallengeInactive
	}

	stamps := s.repo.GetUserPassportStamps(uid)
	matched := computeChallengeProgress(ch.TargetDestinationIDs, stamps)
	return s.repo.SubmitChallengeClaim(*ch, uid, len(matched))
}

func (s *service) ListChallengeClaims() ([]UserChallengeRewardItem, error) {
	return s.repo.ListChallengeClaims()
}

func (s *service) ApproveChallengeClaim(claimID string, req ApproveClaimRequest) (*UserChallengeRewardItem, bool, error) {
	id := strings.TrimSpace(claimID)
	if id == "" {
		return nil, false, ErrClaimNotFound
	}
	claim, alreadyApproved, err := s.repo.ApproveChallengeClaim(id, req.RewardNotes)
	if err == nil && claim != nil {
		s.maybeAutoIssueTier5Certificate(claim.UserID)
	}
	return claim, alreadyApproved, err
}

func (s *service) GetAdventurerLevels() ([]AdventurerLevelItem, error) {
	levels, err := s.repo.GetAdventurerLevels()
	if err != nil {
		return nil, err
	}
	if levels == nil {
		return []AdventurerLevelItem{}, nil
	}
	return levels, nil
}

func (s *service) UpdateAdventurerLevel(level int, req UpdateAdventurerLevelRequest) (*AdventurerLevelItem, error) {
	if level < 1 || level > 5 {
		return nil, &ChallengeValidationError{Msg: "level petualang harus berada di antara 1 sampai 5"}
	}
	if req.MinXP < 0 || req.MaxXP < 0 || req.MinTrips < 0 || req.MinCheckpoints < 0 {
		return nil, &ChallengeValidationError{Msg: "min_xp, max_xp, min_trips, dan min_checkpoints tidak boleh negatif"}
	}
	if level < 5 && req.MaxXP <= req.MinXP {
		return nil, &ChallengeValidationError{Msg: "untuk level 1 sampai 4, max_xp harus lebih besar dari min_xp"}
	}
	return s.repo.UpdateAdventurerLevel(level, req)
}

func (s *service) ListAdminProfiles() ([]AdminUserProfileItem, error) {
	profiles, err := s.repo.ListAdminProfiles()
	if err != nil {
		return nil, err
	}
	if profiles == nil {
		return []AdminUserProfileItem{}, nil
	}
	return profiles, nil
}

func (s *service) VerifyUserXP(userID, verifiedBy string, req VerifyUserXPRequest) (*AdminUserProfileItem, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return nil, &ChallengeValidationError{Msg: "user_id wajib disertakan"}
	}
	if req.XPDelta <= 0 || req.XPDelta > 10000 {
		return nil, &ChallengeValidationError{Msg: "xp_delta harus bernilai antara 1 hingga 10000"}
	}
	if strings.TrimSpace(req.DestinationName) == "" {
		req.DestinationName = "Verifikasi Jejak Manual Admin"
	}
	profile, err := s.repo.VerifyUserXP(uid, verifiedBy, req)
	if err == nil {
		s.maybeAutoIssueTier5Certificate(uid)
	}
	return profile, err
}

func (s *service) ListShareTemplates() ([]PostingShareTemplateItem, error) {
	templates, err := s.repo.ListShareTemplates()
	if err != nil {
		return nil, err
	}
	if templates == nil {
		return []PostingShareTemplateItem{}, nil
	}
	return templates, nil
}

func isValidHTTPURL(raw string) bool {
	trimmed := strings.TrimSpace(raw)
	lower := strings.ToLower(trimmed)
	if !strings.HasPrefix(lower, "http://") && !strings.HasPrefix(lower, "https://") {
		return false
	}
	parsed, err := url.Parse(trimmed)
	return err == nil && parsed != nil && parsed.Host != ""
}

func (s *service) UpdateShareTemplate(id string, req UpdateShareTemplateRequest) (*PostingShareTemplateItem, error) {
	tid := strings.TrimSpace(id)
	if tid == "" {
		return nil, ErrShareTemplateNotFound
	}
	if strings.TrimSpace(req.WatermarkText) == "" {
		return nil, &ChallengeValidationError{Msg: "watermark_text wajib diisi"}
	}
	if !isValidHTTPURL(req.QRDownloadURL) {
		return nil, &ChallengeValidationError{Msg: "qr_download_url wajib berupa URL http:// atau https:// yang valid"}
	}
	return s.repo.UpdateShareTemplate(tid, req)
}

func (s *service) GetUserTrips(userID string) (*GamificationTripsResponse, error) {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		return &GamificationTripsResponse{
			UserID: "",
			Summary: GamificationTripSummary{
				VisitedCount:      0,
				TotalDestinations: 20,
				Level:             1,
				LevelTitle:        "Wisatawan Pemula",
				TotalXP:           0,
			},
			Trips: []GamificationTripItem{},
		}, nil
	}

	trips, totalDestinations, err := s.repo.GetUserTrips(uid)
	if err != nil {
		return nil, err
	}
	if trips == nil {
		trips = []GamificationTripItem{}
	}

	passport, err := s.GetDigitalPassport(uid)
	if err != nil {
		return nil, err
	}

	levelTitle := strings.TrimSpace(passport.LevelName)
	if levelTitle == "" {
		levelTitle = "Wisatawan Pemula"
	}
	currentLevel := passport.CurrentLevel
	if currentLevel <= 0 {
		currentLevel = 1
	}

	return &GamificationTripsResponse{
		UserID: uid,
		Summary: GamificationTripSummary{
			VisitedCount:      len(trips),
			TotalDestinations: totalDestinations,
			Level:             currentLevel,
			LevelTitle:        levelTitle,
			TotalXP:           passport.TotalXP,
		},
		Trips: trips,
	}, nil
}

// AwardPointCreatorXP memberikan bonus XP satu kali (idempoten) kepada pembuat titik destinasi yang usulannya disetujui.
func (s *service) AwardPointCreatorXP(userID, destinationID, destinationName string) (bool, error) {
	uid := strings.TrimSpace(userID)
	destID := strings.TrimSpace(destinationID)
	if uid == "" || destID == "" {
		return false, nil
	}
	awarded, err := s.repo.AwardPointCreatorXP(uid, destID, strings.TrimSpace(destinationName), PointCreatorXPBonus)
	if err == nil && awarded {
		s.maybeAutoIssueTier5Certificate(uid)
	}
	return awarded, err
}
