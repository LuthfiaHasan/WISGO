package gamification

import (
	"errors"
	"fmt"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

var (
	ErrChallengeNotFound = errors.New("tantangan tidak ditemukan")
	ErrChallengeInactive = errors.New("tantangan sedang tidak aktif atau masa berlaku telah berakhir")
	ErrUserNotFound      = errors.New("pengguna tidak ditemukan di database")
	ErrClaimNotFound     = errors.New("data klaim hadiah tantangan tidak ditemukan")
	ErrClaimNotReady     = errors.New("klaim belum berstatus SIAP_KLAIM sehingga tidak dapat disetujui")
)

// IneligibleChallengeClaimError error saat progres destinasi belum memenuhi target tantangan
type IneligibleChallengeClaimError struct {
	Collected int
	Required  int
}

func (e *IneligibleChallengeClaimError) Error() string {
	remaining := e.Required - e.Collected
	if remaining < 0 {
		remaining = 0
	}
	return fmt.Sprintf("Progres tantangan belum mencukupi (%d dari %d destinasi). Kunjungi %d destinasi target lagi untuk klaim hadiah.", e.Collected, e.Required, remaining)
}

var challengeIDSeq atomic.Int64

func generateChallengeID(now time.Time) string {
	seq := challengeIDSeq.Add(1)
	return fmt.Sprintf("chl-%d-%d", now.UnixNano(), seq)
}

func generateClaimID(now time.Time) string {
	seq := challengeIDSeq.Add(1)
	return fmt.Sprintf("ucr-%d-%d", now.UnixNano(), seq)
}

func generateChallengeCertCode(now time.Time) string {
	seq := challengeIDSeq.Add(1)
	suffix := ((now.UnixNano() / 1000) + seq) % 100000
	if suffix < 0 {
		suffix = -suffix
	}
	return fmt.Sprintf("WG-CERT-%d-%05d", now.Year(), suffix)
}

func challengeCertURL(userID string) string {
	return fmt.Sprintf("/api/v1/gamification/certificate/download?user_id=%s", userID)
}

func defaultRewardNotes(notes string) string {
	trimmed := strings.TrimSpace(notes)
	if trimmed != "" {
		return trimmed
	}
	return "E-Sertifikat & hadiah tantangan telah diterbitkan resmi oleh Admin Dispar Sumbar."
}

func normalizeChallengeRewardFields(ch ChallengeItem) (string, string) {
	jenisReward := strings.TrimSpace(ch.RewardType)
	if jenisReward == "" {
		jenisReward = "Hadiah Tantangan"
	}
	reward := strings.TrimSpace(ch.RewardTitle)
	if reward == "" {
		reward = strings.TrimSpace(ch.Title)
	}
	return jenisReward, reward
}

func cloneTimePtr(t *time.Time) *time.Time {
	if t == nil {
		return nil
	}
	cp := *t
	return &cp
}

func cloneChallengeItem(ch ChallengeItem) ChallengeItem {
	cp := ch
	cp.TargetDestinationIDs = append([]string{}, ch.TargetDestinationIDs...)
	cp.TargetDestinations = append([]string{}, ch.TargetDestinations...)
	cp.ExpiresAt = cloneTimePtr(ch.ExpiresAt)
	return cp
}

func cloneRewardItem(rw UserChallengeRewardItem) UserChallengeRewardItem {
	cp := rw
	cp.CompletedAt = cloneTimePtr(rw.CompletedAt)
	cp.ClaimedAt = cloneTimePtr(rw.ClaimedAt)
	cp.ApprovedAt = cloneTimePtr(rw.ApprovedAt)
	return cp
}

// Repository antarmuka penyimpanan data stempel paspor digital, titik ikonik, sertifikat, dan tantangan
type Repository interface {
	GetIconicSpots() []models.IconicSpotItem
	GetSpotByID(id string) (*models.IconicSpotItem, bool)
	SetIconicSpots(spots []AdminIconicSpotInput, updatedBy string) ([]models.IconicSpotItem, error)
	AddPassportStamp(userID, spotID string, t time.Time) (bool, error)
	GetUserPassportStamps(userID string) map[string]time.Time
	SaveCertificate(userID string, cert CertificateResponse) error
	GetCertificate(userID string) (*CertificateResponse, bool)
	GetLeaderboard(limit int) ([]LeaderboardEntry, error)

	// Tab 1: Challenges CRUD, Progres & Klaim 2-Tahap
	ListChallenges(includeInactive bool) ([]ChallengeItem, error)
	GetChallengeByID(id string) (*ChallengeItem, bool, error)
	CreateChallenge(item ChallengeItem) (*ChallengeItem, error)
	UpdateChallenge(id string, item ChallengeItem) (*ChallengeItem, error)
	DeleteChallenge(id string) error
	GetUserChallengeRewards(userID string) (map[string]UserChallengeRewardItem, error)
	SubmitChallengeClaim(challenge ChallengeItem, userID string, progressCount int) (*UserChallengeRewardItem, bool, error)
	ListChallengeClaims() ([]UserChallengeRewardItem, error)
	ApproveChallengeClaim(claimID, rewardNotes string) (*UserChallengeRewardItem, bool, error)
}

func computeGeodeTier(stamps, required int) string {
	if required > 0 && stamps >= required {
		return "Diamond"
	}
	switch {
	case stamps >= 7:
		return "Platinum"
	case stamps >= 4:
		return "Gold"
	case stamps >= 1:
		return "Silver"
	default:
		return "Bronze"
	}
}

func computeGeodePoints(stamps, required int) int {
	pts := stamps * CheckInPointsBonus
	if required > 0 && stamps >= required {
		pts += 500
	}
	return pts
}

// legacySpotAliasToDestID memetakan ID spot legacy ("spot-*") ke ID resmi tabel `destinations` ("dest-*")
var legacySpotAliasToDestID = map[string]string{
	"spot-lembah-harau":     "dest-001",
	"spot-jam-gadang":       "dest-002",
	"spot-pagaruyung":       "dest-003",
	"spot-kawasan-mandeh":   "dest-005",
	"spot-pulau-mandeh":     "dest-005",
	"spot-kelok-9":          "dest-006",
	"spot-danau-maninjau":   "dest-007",
	"spot-puncak-lawang":    "dest-007",
	"spot-ngarai-sianok":    "dest-008",
	"spot-pantai-air-manis": "dest-009",
	"spot-kota-tua-padang":  "dest-009",
	"spot-desa-pariangan":   "dest-013",
	"spot-tambang-ombilin":  "dest-016",
	"spot-danau-singkarak":  "dest-018",
	"spot-lembah-anai":      "dest-019",
}

func defaultIconicSpots() []models.IconicSpotItem {
	return []models.IconicSpotItem{
		{
			ID:            "dest-001",
			Name:          "Lembah Harau (Aka Barayun & Sarasah Bunta)",
			Regency:       "Kab. Lima Puluh Kota",
			Latitude:      -0.1023,
			Longitude:     100.6728,
			BadgeName:     "Lencana Geopark Lembah Harau",
			QRPlacardCode: "QR-SMBR-LPK-001",
		},
		{
			ID:            "dest-002",
			Name:          "Jam Gadang & Taman Panorama Bukittinggi",
			Regency:       "Kota Bukittinggi",
			Latitude:      -0.30519,
			Longitude:     100.36947,
			BadgeName:     "Lencana Penjaga Waktu Minang",
			QRPlacardCode: "QR-SMBR-BKT-002",
		},
		{
			ID:            "dest-003",
			Name:          "Istano Basa Pagaruyung Batusangkar",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.47126,
			Longitude:     100.62142,
			BadgeName:     "Lencana Pusaka Pagaruyung",
			QRPlacardCode: "QR-SMBR-TND-003",
		},
		{
			ID:            "dest-005",
			Name:          "Kawasan Bahari Terpadu Mandeh",
			Regency:       "Kab. Pesisir Selatan",
			Latitude:      -1.2186,
			Longitude:     100.4192,
			BadgeName:     "Lencana Raja Ampat Ranah Minang",
			QRPlacardCode: "QR-SMBR-PSL-005",
		},
		{
			ID:            "dest-006",
			Name:          "Jembatan Layang & Panorama Kelok 9",
			Regency:       "Kab. Lima Puluh Kota",
			Latitude:      -0.0681,
			Longitude:     100.6978,
			BadgeName:     "Lencana Ikon Kelok Sembilan",
			QRPlacardCode: "QR-SMBR-LPK-006",
		},
		{
			ID:            "dest-007",
			Name:          "Puncak Lawang & Panorama Danau Maninjau",
			Regency:       "Kab. Agam",
			Latitude:      -0.2683,
			Longitude:     100.2375,
			BadgeName:     "Lencana Panorama Danau Maninjau",
			QRPlacardCode: "QR-SMBR-AGM-007",
		},
		{
			ID:            "dest-009",
			Name:          "Pantai Air Manis & Batu Malin Kundang",
			Regency:       "Kota Padang",
			Latitude:      -0.9897,
			Longitude:     100.3592,
			BadgeName:     "Lencana Legenda Pantai Air Manis",
			QRPlacardCode: "QR-SMBR-PDG-009",
		},
		{
			ID:            "dest-013",
			Name:          "Nagari Tuo Pariangan (Desa Terindah)",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.4578,
			Longitude:     100.4936,
			BadgeName:     "Lencana Nagari Tuo Pariangan",
			QRPlacardCode: "QR-SMBR-TND-013",
		},
		{
			ID:            "dest-018",
			Name:          "Danau Singkarak & Sentra Kuliner Ikan Bilih",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.6175,
			Longitude:     100.5367,
			BadgeName:     "Lencana Danau Singkarak",
			QRPlacardCode: "QR-SMBR-TND-018",
		},
		{
			ID:            "dest-019",
			Name:          "Cagar Alam & Air Terjun Lembah Anai",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.4836,
			Longitude:     100.3389,
			BadgeName:     "Lencana Pesona Lembah Anai",
			QRPlacardCode: "QR-SMBR-TND-019",
		},
	}
}

func normalizeSpotLookupID(id string) string {
	norm := strings.ToLower(strings.TrimSpace(id))
	if mapped, ok := legacySpotAliasToDestID[norm]; ok {
		return mapped
	}
	return norm
}

type inMemoryRepository struct {
	mu                 sync.RWMutex
	iconicSpots        []models.IconicSpotItem
	allCatalog         map[string]models.IconicSpotItem
	passports          map[string]map[string]time.Time    // key: user_id -> destination_id -> time
	certificates       map[string]CertificateResponse     // key: user_id -> cert
	challenges         map[string]ChallengeItem           // key: challenge_id
	challengeRewards   map[string]UserChallengeRewardItem // key: claim_id
	userChallengeIndex map[string]string                  // key: challenge_id::user_id -> claim_id
}

// NewRepository membuat instance repository gamifikasi in-memory
func NewRepository() Repository {
	repo := &inMemoryRepository{
		iconicSpots:        make([]models.IconicSpotItem, 0),
		allCatalog:         make(map[string]models.IconicSpotItem),
		passports:          make(map[string]map[string]time.Time),
		certificates:       make(map[string]CertificateResponse),
		challenges:         make(map[string]ChallengeItem),
		challengeRewards:   make(map[string]UserChallengeRewardItem),
		userChallengeIndex: make(map[string]string),
	}
	repo.seedData()
	return repo
}

func (r *inMemoryRepository) seedData() {
	r.iconicSpots = defaultIconicSpots()
	for _, s := range r.iconicSpots {
		r.allCatalog[strings.ToLower(s.ID)] = s
	}

	resolveNames := func(ids []string) []string {
		names := make([]string, 0, len(ids))
		for _, id := range ids {
			if s, ok := r.allCatalog[strings.ToLower(id)]; ok {
				names = append(names, s.Name)
			} else {
				names = append(names, id)
			}
		}
		return names
	}

	baseTime := time.Now().UTC().Add(-24 * time.Hour)
	seeds := []ChallengeItem{
		{
			ID:                     "chl-10-destinasi",
			CreatedByAdminID:       "usr-admin-01",
			Title:                  "Tantangan 10 Destinasi Nagari",
			CheckinTagline:         "Kumpulkan 10 Stempel Paspor Digital Sumbar",
			Category:               "Alam & Geopark",
			Description:            "Lakukan check-in GPS (<500m) atau scan Plang Smart QR pada 10 destinasi resmi pilihan Dispar Sumbar untuk membuka E-Sertifikat Gubernur.",
			TargetDestinationCount: 10,
			TargetDestinationIDs:   []string{"dest-001", "dest-002", "dest-003", "dest-005", "dest-006", "dest-007", "dest-009", "dest-013", "dest-018", "dest-019"},
			RewardTitle:            "500 XP + E-Sertifikat Gubernur & Lencana Wanderer",
			RewardType:             "Sertifikat & XP",
			RewardPoints:           500,
			DurationDays:           90,
			IsActive:               true,
			CreatedAt:              baseTime,
		},
		{
			ID:                     "chl-rute-geotourist",
			CreatedByAdminID:       "usr-admin-01",
			Title:                  "Rute Geotourist Lembah & Danau",
			CheckinTagline:         "Taklukkan 5 Ikon Geopark & Danau Vulkanik",
			Category:               "Alam & Geopark",
			Description:            "Selesaikan kunjungan terverifikasi di Lembah Harau, Kelok Sembilan, Danau Maninjau, Danau Singkarak, dan Lembah Anai.",
			TargetDestinationCount: 5,
			TargetDestinationIDs:   []string{"dest-001", "dest-006", "dest-007", "dest-018", "dest-019"},
			RewardTitle:            "350 XP + Lencana Khusus Geotourist Sumbar",
			RewardType:             "Badge Khusus",
			RewardPoints:           350,
			DurationDays:           60,
			IsActive:               true,
			CreatedAt:              baseTime.Add(time.Second),
		},
		{
			ID:                     "chl-luhak-nan-tuo",
			CreatedByAdminID:       "usr-admin-01",
			Title:                  "Jejak Adat Luhak Nan Tuo",
			CheckinTagline:         "Jelajahi 3 Warisan Sejarah & Nagari Adat",
			Category:               "Budaya & Nagari",
			Description:            "Kunjungi Jam Gadang Bukittinggi, Istano Basa Pagaruyung, dan Nagari Tuo Pariangan.",
			TargetDestinationCount: 3,
			TargetDestinationIDs:   []string{"dest-002", "dest-003", "dest-013"},
			RewardTitle:            "300 XP + Voucher Tenun Nagari & Lencana Pariangan",
			RewardType:             "Voucher",
			RewardPoints:           300,
			DurationDays:           45,
			IsActive:               true,
			CreatedAt:              baseTime.Add(2 * time.Second),
		},
	}

	for _, ch := range seeds {
		ch.TargetDestinations = resolveNames(ch.TargetDestinationIDs)
		exp := ch.CreatedAt.Add(time.Duration(ch.DurationDays) * 24 * time.Hour)
		ch.ExpiresAt = &exp
		r.challenges[ch.ID] = ch
	}
}

func (r *inMemoryRepository) GetIconicSpots() []models.IconicSpotItem {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make([]models.IconicSpotItem, len(r.iconicSpots))
	copy(result, r.iconicSpots)
	return result
}

func (r *inMemoryRepository) GetSpotByID(id string) (*models.IconicSpotItem, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	trimmed := strings.TrimSpace(id)
	normID := normalizeSpotLookupID(trimmed)
	for i := range r.iconicSpots {
		if strings.ToLower(r.iconicSpots[i].ID) == normID ||
			(r.iconicSpots[i].QRPlacardCode != "" && strings.EqualFold(r.iconicSpots[i].QRPlacardCode, trimmed)) ||
			strings.EqualFold(r.iconicSpots[i].Name, trimmed) {
			spot := r.iconicSpots[i]
			return &spot, true
		}
	}
	return nil, false
}

func (r *inMemoryRepository) SetIconicSpots(spots []AdminIconicSpotInput, updatedBy string) ([]models.IconicSpotItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	next := make([]models.IconicSpotItem, 0, len(spots))
	seen := make(map[string]struct{}, len(spots))
	for _, in := range spots {
		destID := normalizeSpotLookupID(in.DestinationID)
		if destID == "" {
			return nil, fmt.Errorf("destination_id wajib diisi")
		}
		if _, dup := seen[destID]; dup {
			continue
		}
		seen[destID] = struct{}{}

		base, ok := r.allCatalog[destID]
		if !ok {
			return nil, fmt.Errorf("destinasi '%s' tidak ditemukan di katalog destinasi", in.DestinationID)
		}
		badge := strings.TrimSpace(in.BadgeName)
		if badge != "" {
			base.BadgeName = badge
		}
		next = append(next, base)
	}
	if len(next) == 0 {
		return nil, fmt.Errorf("minimal 1 destinasi ikonik harus dipilih")
	}

	r.iconicSpots = next
	result := make([]models.IconicSpotItem, len(next))
	copy(result, next)
	return result, nil
}

func (r *inMemoryRepository) AddPassportStamp(userID, spotID string, t time.Time) (bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if r.passports[userID] == nil {
		r.passports[userID] = make(map[string]time.Time)
	}
	if _, exists := r.passports[userID][spotID]; exists {
		return false, nil
	}
	r.passports[userID][spotID] = t
	return true, nil
}

func (r *inMemoryRepository) GetUserPassportStamps(userID string) map[string]time.Time {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make(map[string]time.Time)
	if stamps, ok := r.passports[userID]; ok {
		for k, v := range stamps {
			result[k] = v
		}
	}
	return result
}

func (r *inMemoryRepository) SaveCertificate(userID string, cert CertificateResponse) error {
	r.mu.Lock()
	defer r.mu.Unlock()
	r.certificates[userID] = cert
	return nil
}

func (r *inMemoryRepository) GetCertificate(userID string) (*CertificateResponse, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	cert, ok := r.certificates[userID]
	if !ok {
		return nil, false
	}
	return &cert, true
}

func (r *inMemoryRepository) GetLeaderboard(limit int) ([]LeaderboardEntry, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	if limit <= 0 {
		limit = 20
	}
	required := len(r.iconicSpots)
	if required == 0 {
		required = 10
	}

	entries := make([]LeaderboardEntry, 0, len(r.passports))
	for uid, stamps := range r.passports {
		if len(stamps) == 0 {
			continue
		}
		var lastAt time.Time
		for _, ts := range stamps {
			if ts.After(lastAt) {
				lastAt = ts
			}
		}
		name := "Penjelajah " + uid
		if cert, ok := r.certificates[uid]; ok && strings.TrimSpace(cert.RecipientName) != "" {
			name = cert.RecipientName
		}
		entries = append(entries, LeaderboardEntry{
			UserID:         uid,
			FullName:       name,
			TotalStamps:    len(stamps),
			RequiredStamps: required,
			GeodePoints:    computeGeodePoints(len(stamps), required),
			Tier:           computeGeodeTier(len(stamps), required),
			LastCheckInAt:  lastAt,
		})
	}

	sort.Slice(entries, func(i, j int) bool {
		if entries[i].TotalStamps != entries[j].TotalStamps {
			return entries[i].TotalStamps > entries[j].TotalStamps
		}
		if !entries[i].LastCheckInAt.Equal(entries[j].LastCheckInAt) {
			return entries[i].LastCheckInAt.Before(entries[j].LastCheckInAt)
		}
		return entries[i].UserID < entries[j].UserID
	})

	if len(entries) > limit {
		entries = entries[:limit]
	}
	for i := range entries {
		entries[i].Rank = i + 1
	}
	return entries, nil
}

func (r *inMemoryRepository) challengeStatsLocked(challengeID string) (int, int) {
	participants := 0
	completed := 0
	for _, rw := range r.challengeRewards {
		if rw.ChallengeID != challengeID {
			continue
		}
		participants++
		if rw.Status == ClaimStatusReady || rw.Status == ClaimStatusDelivered {
			completed++
		}
	}
	return participants, completed
}

func (r *inMemoryRepository) ListChallenges(includeInactive bool) ([]ChallengeItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	items := make([]ChallengeItem, 0, len(r.challenges))
	for _, ch := range r.challenges {
		if !includeInactive && !ch.IsActive {
			continue
		}
		cp := cloneChallengeItem(ch)
		cp.ParticipantCount, cp.CompletedCount = r.challengeStatsLocked(ch.ID)
		items = append(items, cp)
	}

	sort.Slice(items, func(i, j int) bool {
		if !items[i].CreatedAt.Equal(items[j].CreatedAt) {
			return items[i].CreatedAt.Before(items[j].CreatedAt)
		}
		return items[i].ID < items[j].ID
	})
	return items, nil
}

func (r *inMemoryRepository) GetChallengeByID(id string) (*ChallengeItem, bool, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	ch, ok := r.challenges[id]
	if !ok {
		return nil, false, nil
	}
	cp := cloneChallengeItem(ch)
	cp.ParticipantCount, cp.CompletedCount = r.challengeStatsLocked(ch.ID)
	return &cp, true, nil
}

func (r *inMemoryRepository) CreateChallenge(item ChallengeItem) (*ChallengeItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	cp := cloneChallengeItem(item)
	r.challenges[cp.ID] = cp
	res := cloneChallengeItem(cp)
	return &res, nil
}

func (r *inMemoryRepository) UpdateChallenge(id string, item ChallengeItem) (*ChallengeItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	existing, ok := r.challenges[id]
	if !ok {
		return nil, ErrChallengeNotFound
	}
	cp := cloneChallengeItem(item)
	cp.ID = existing.ID
	cp.CreatedByAdminID = existing.CreatedByAdminID
	cp.CreatedAt = existing.CreatedAt
	r.challenges[id] = cp

	res := cloneChallengeItem(cp)
	res.ParticipantCount, res.CompletedCount = r.challengeStatsLocked(id)
	return &res, nil
}

func (r *inMemoryRepository) DeleteChallenge(id string) error {
	r.mu.Lock()
	defer r.mu.Unlock()

	if _, ok := r.challenges[id]; !ok {
		return ErrChallengeNotFound
	}
	delete(r.challenges, id)
	for claimID, rw := range r.challengeRewards {
		if rw.ChallengeID == id {
			delete(r.challengeRewards, claimID)
			delete(r.userChallengeIndex, id+"::"+rw.UserID)
		}
	}
	return nil
}

func (r *inMemoryRepository) GetUserChallengeRewards(userID string) (map[string]UserChallengeRewardItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	out := make(map[string]UserChallengeRewardItem)
	for _, rw := range r.challengeRewards {
		if rw.UserID == userID {
			out[rw.ChallengeID] = cloneRewardItem(rw)
		}
	}
	return out, nil
}

func (r *inMemoryRepository) SubmitChallengeClaim(challenge ChallengeItem, userID string, progressCount int) (*UserChallengeRewardItem, bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	key := challenge.ID + "::" + userID
	if existingID, ok := r.userChallengeIndex[key]; ok {
		if existing, exists := r.challengeRewards[existingID]; exists {
			if existing.Status == ClaimStatusReady || existing.Status == ClaimStatusDelivered {
				cp := cloneRewardItem(existing)
				return &cp, true, nil
			}
		}
	}

	if progressCount < challenge.TargetDestinationCount {
		return nil, false, &IneligibleChallengeClaimError{
			Collected: progressCount,
			Required:  challenge.TargetDestinationCount,
		}
	}

	now := time.Now().UTC()
	jenisReward, reward := normalizeChallengeRewardFields(challenge)
	touristName := "Penjelajah " + userID
	if cert, ok := r.certificates[userID]; ok && strings.TrimSpace(cert.RecipientName) != "" {
		touristName = cert.RecipientName
	}

	claimID := r.userChallengeIndex[key]
	if claimID == "" {
		claimID = generateClaimID(now)
	}
	item := UserChallengeRewardItem{
		ID:                     claimID,
		ChallengeID:            challenge.ID,
		ChallengeTitle:         challenge.Title,
		UserID:                 userID,
		TouristName:            touristName,
		TouristPhone:           "",
		ProgressCount:          progressCount,
		TargetDestinationCount: challenge.TargetDestinationCount,
		Status:                 ClaimStatusReady,
		JenisReward:            jenisReward,
		Reward:                 reward,
		CompletedAt:            &now,
		ClaimedAt:              &now,
	}
	r.challengeRewards[claimID] = item
	r.userChallengeIndex[key] = claimID

	cp := cloneRewardItem(item)
	return &cp, false, nil
}

func (r *inMemoryRepository) ListChallengeClaims() ([]UserChallengeRewardItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	out := make([]UserChallengeRewardItem, 0, len(r.challengeRewards))
	for _, rw := range r.challengeRewards {
		cp := cloneRewardItem(rw)
		if ch, ok := r.challenges[rw.ChallengeID]; ok {
			cp.ChallengeTitle = ch.Title
			cp.TargetDestinationCount = ch.TargetDestinationCount
		}
		out = append(out, cp)
	}

	sort.Slice(out, func(i, j int) bool {
		ti := out[i].ClaimedAt
		if ti == nil {
			ti = out[i].CompletedAt
		}
		tj := out[j].ClaimedAt
		if tj == nil {
			tj = out[j].CompletedAt
		}
		if ti != nil && tj != nil && !ti.Equal(*tj) {
			return ti.After(*tj)
		}
		if (ti != nil) != (tj != nil) {
			return ti != nil
		}
		return out[i].ID > out[j].ID
	})
	return out, nil
}

func (r *inMemoryRepository) ApproveChallengeClaim(claimID, rewardNotes string) (*UserChallengeRewardItem, bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	rw, ok := r.challengeRewards[claimID]
	if !ok {
		return nil, false, ErrClaimNotFound
	}
	if rw.Status == ClaimStatusDelivered {
		cp := cloneRewardItem(rw)
		return &cp, true, nil
	}
	if rw.Status != ClaimStatusReady {
		return nil, false, ErrClaimNotReady
	}

	now := time.Now().UTC()
	if strings.TrimSpace(rw.CertificateCode) == "" {
		rw.CertificateCode = generateChallengeCertCode(now)
	}
	rw.CertificateURL = challengeCertURL(rw.UserID)
	rw.RewardNotes = defaultRewardNotes(rewardNotes)
	rw.Status = ClaimStatusDelivered
	rw.ApprovedAt = &now

	r.challengeRewards[claimID] = rw
	cp := cloneRewardItem(rw)
	return &cp, false, nil
}
