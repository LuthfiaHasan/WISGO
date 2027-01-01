package gamification

import (
	"errors"
	"fmt"
	"net/url"
	"sort"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

var (
	ErrChallengeNotFound     = errors.New("tantangan tidak ditemukan")
	ErrChallengeInactive     = errors.New("tantangan sedang tidak aktif atau masa berlaku telah berakhir")
	ErrUserNotFound          = errors.New("pengguna tidak ditemukan di database")
	ErrClaimNotFound         = errors.New("data klaim hadiah tantangan tidak ditemukan")
	ErrClaimNotReady         = errors.New("klaim belum berstatus SIAP_KLAIM sehingga tidak dapat disetujui")
	ErrLevelNotFound         = errors.New("konfigurasi level petualang tidak ditemukan")
	ErrShareTemplateNotFound = errors.New("template share Jejak WISGO tidak ditemukan")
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

func generateXPAdjustmentID(now time.Time) string {
	seq := challengeIDSeq.Add(1)
	return fmt.Sprintf("xpa-%d-%d", now.UnixNano(), seq)
}

func buildQRImageURL(downloadURL string) string {
	trimmed := strings.TrimSpace(downloadURL)
	if trimmed == "" {
		return ""
	}
	return "https://api.qrserver.com/v1/create-qr-code/?size=250x250&data=" + url.QueryEscape(trimmed)
}

func defaultAdventurerLevels() []AdventurerLevelItem {
	return []AdventurerLevelItem{
		{
			Level:           1,
			Name:            "Beginner",
			Title:           "Level 1 – Beginner",
			MinTrips:        1,
			MinCheckpoints:  1,
			MinXP:           0,
			MaxXP:           300,
			BadgeIcon:       "Compass",
			BadgeColor:      "#64748B",
			PerkDescription: "Akses Peta Wisata & Check-in GPS Pertama",
		},
		{
			Level:           2,
			Name:            "Explorer",
			Title:           "Level 2 – Explorer",
			MinTrips:        3,
			MinCheckpoints:  5,
			MinXP:           300,
			MaxXP:           700,
			BadgeIcon:       "MapPin",
			BadgeColor:      "#2563EB",
			PerkDescription: "Stempel Paspor Digital & Diskon Tiket Nagari 5%",
		},
		{
			Level:           3,
			Name:            "Adventurer",
			Title:           "Level 3 – Adventurer",
			MinTrips:        6,
			MinCheckpoints:  12,
			MinXP:           700,
			MaxXP:           1200,
			BadgeIcon:       "Mountain",
			BadgeColor:      "#16A34A",
			PerkDescription: "Kamus Budaya Audio & Lencana Khusus Geotourist",
		},
		{
			Level:           4,
			Name:            "Trailblazer",
			Title:           "Level 4 – Trailblazer",
			MinTrips:        12,
			MinCheckpoints:  25,
			MinXP:           1200,
			MaxXP:           2000,
			BadgeIcon:       "Flame",
			BadgeColor:      "#D97706",
			PerkDescription: "Tier Platinum Gaode Ranking & Rekomendasi Khusus Dispar",
		},
		{
			Level:           5,
			Name:            "Wanderer",
			Title:           "Level 5 – Wanderer",
			MinTrips:        20,
			MinCheckpoints:  40,
			MinXP:           2000,
			MaxXP:           3000,
			BadgeIcon:       "Award",
			BadgeColor:      "#8B5CF6",
			PerkDescription: "Apresiasi Pemprov Sumbar, Paspor Emas & Peringkat Elit",
		},
	}
}

func defaultShareTemplates() []PostingShareTemplateItem {
	dl := "https://wisgo.sumbarprov.go.id/download"
	qr := buildQRImageURL(dl)
	return []PostingShareTemplateItem{
		{
			ID:                   "tpl-transparent",
			TemplateName:         "Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)",
			WatermarkText:        "Dijelajahi bersama WISGO",
			QRDownloadURL:        dl,
			QRImageURL:           qr,
			BackgroundBannerURL:  "https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1000&q=80",
			BadgePlaceholderText: "Stiker Tipografi 3-Blok Transparan + QR Unduh WISGO",
			PreviewMode:          "transparent_sticker",
		},
		{
			ID:                   "tpl-fullcard",
			TemplateName:         "Jejak WISGO — Kartu Penuh (Full Card Feed Komunitas)",
			WatermarkText:        "Dijelajahi bersama WISGO",
			QRDownloadURL:        dl,
			QRImageURL:           qr,
			BackgroundBannerURL:  "https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=1000&q=80",
			BadgePlaceholderText: "Kartu Foto Destinasi + Lencana Paspor Digital Sumbar",
			PreviewMode:          "full_card",
		},
	}
}

func computeAdventurerLevel(totalXP int, levels []AdventurerLevelItem) (int, string) {
	if len(levels) == 0 {
		return 1, "Beginner"
	}
	sorted := make([]AdventurerLevelItem, len(levels))
	copy(sorted, levels)
	sort.Slice(sorted, func(i, j int) bool {
		return sorted[i].Level < sorted[j].Level
	})

	currentLevel := sorted[0].Level
	levelName := sorted[0].Name
	for _, lvl := range sorted {
		if totalXP >= lvl.MinXP {
			currentLevel = lvl.Level
			levelName = lvl.Name
		}
	}
	return currentLevel, levelName
}

// PassportStamp menyimpan waktu check-in dan snapshot XP yang diperoleh saat check-in pertama.
type PassportStamp struct {
	CheckedInAt time.Time
	XPEarned    int
}

func normalizeSpotXPReward(xp int) int {
	if xp <= 0 {
		return CheckInXPBonus
	}
	return xp
}

func normalizeStampXP(xp int) int {
	if xp <= 0 {
		return CheckInXPBonus
	}
	return xp
}

type stampRecord struct {
	ID              string
	DestinationID   string
	DestinationName string
	CityRegency     string
	BadgeTitle      string
	CheckedInAt     time.Time
	XPEarned        int
}

type approvedRewardRecord struct {
	ID             string
	ChallengeTitle string
	RewardPoints   int
	RewardTitle    string
	RewardNotes    string
	ApprovedAt     time.Time
}

type xpAdjustmentRecord struct {
	ID              string
	UserID          string
	DestinationID   string
	DestinationName string
	XPDelta         int
	Source          string
	BadgeTitle      string
	Notes           string
	VerifiedBy      string
	CreatedAt       time.Time
}

type profileAssemblyInput struct {
	UserID           string
	FullName         string
	PhoneNumber      string
	FallbackActiveAt time.Time
	Stamps           []stampRecord
	ApprovedRewards  []approvedRewardRecord
	Adjustments      []xpAdjustmentRecord
}

type datedHistoryItem struct {
	item JejakHistoryItem
	ts   time.Time
}

func assembleAdminUserProfile(in profileAssemblyInput, levels []AdventurerLevelItem) AdminUserProfileItem {
	stamps := make([]stampRecord, len(in.Stamps))
	copy(stamps, in.Stamps)
	sort.Slice(stamps, func(i, j int) bool {
		if !stamps[i].CheckedInAt.Equal(stamps[j].CheckedInAt) {
			return stamps[i].CheckedInAt.Before(stamps[j].CheckedInAt)
		}
		return stamps[i].DestinationID < stamps[j].DestinationID
	})

	entries := make([]datedHistoryItem, 0, len(stamps)+len(in.ApprovedRewards)+len(in.Adjustments))
	var lastActive time.Time
	recordTS := func(t time.Time) {
		if t.After(lastActive) {
			lastActive = t
		}
	}

	stampXP := 0
	for idx, st := range stamps {
		ts := st.CheckedInAt.UTC()
		recordTS(ts)
		xp := normalizeStampXP(st.XPEarned)
		stampXP += xp
		entries = append(entries, datedHistoryItem{
			ts: ts,
			item: JejakHistoryItem{
				ID:              st.ID,
				Date:            ts.Format(time.RFC3339),
				DestinationID:   st.DestinationID,
				DestinationName: st.DestinationName,
				CityRegency:     st.CityRegency,
				Source:          "GPS_CHECKIN",
				StampNumber:     idx + 1,
				XPEarned:        xp,
				BadgeTitle:      st.BadgeTitle,
				Status:          "verified",
			},
		})
	}

	approvedXP := 0
	for _, rw := range in.ApprovedRewards {
		approvedXP += rw.RewardPoints
		ts := rw.ApprovedAt.UTC()
		recordTS(ts)
		entries = append(entries, datedHistoryItem{
			ts: ts,
			item: JejakHistoryItem{
				ID:              rw.ID,
				Date:            ts.Format(time.RFC3339),
				DestinationName: rw.ChallengeTitle,
				Source:          "CHALLENGE_REWARD",
				StampNumber:     0,
				XPEarned:        rw.RewardPoints,
				BadgeTitle:      rw.RewardTitle,
				Notes:           rw.RewardNotes,
				Status:          "verified",
			},
		})
	}

	manualXP := 0
	for _, adj := range in.Adjustments {
		manualXP += adj.XPDelta
		ts := adj.CreatedAt.UTC()
		recordTS(ts)
		src := strings.TrimSpace(adj.Source)
		if src == "" {
			src = "ADMIN_VERIFY"
		}
		entries = append(entries, datedHistoryItem{
			ts: ts,
			item: JejakHistoryItem{
				ID:              adj.ID,
				Date:            ts.Format(time.RFC3339),
				DestinationID:   adj.DestinationID,
				DestinationName: adj.DestinationName,
				Source:          src,
				StampNumber:     0,
				XPEarned:        adj.XPDelta,
				BadgeTitle:      adj.BadgeTitle,
				Notes:           adj.Notes,
				Status:          "verified",
			},
		})
	}

	sort.Slice(entries, func(i, j int) bool {
		if !entries[i].ts.Equal(entries[j].ts) {
			return entries[i].ts.After(entries[j].ts)
		}
		return entries[i].item.ID > entries[j].item.ID
	})

	history := make([]JejakHistoryItem, len(entries))
	for i := range entries {
		history[i] = entries[i].item
	}

	if lastActive.IsZero() {
		if !in.FallbackActiveAt.IsZero() {
			lastActive = in.FallbackActiveAt.UTC()
		} else {
			lastActive = time.Now().UTC()
		}
	}

	totalXP := stampXP + approvedXP + manualXP
	currentLevel, levelName := computeAdventurerLevel(totalXP, levels)
	fullName := strings.TrimSpace(in.FullName)
	if fullName == "" {
		fullName = "Penjelajah " + in.UserID
	}

	return AdminUserProfileItem{
		ID:                in.UserID,
		UserID:            in.UserID,
		FullName:          fullName,
		Email:             "",
		PhoneNumber:       in.PhoneNumber,
		CurrentLevel:      currentLevel,
		LevelName:         levelName,
		VisitedCount:      len(stamps),
		TotalTrips:        len(stamps),
		TotalCheckpoints:  len(stamps),
		TotalXP:           totalXP,
		LastActiveAt:      lastActive.Format(time.RFC3339),
		ExperienceHistory: history,
	}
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
	AddPassportStamp(userID, spotID string, t time.Time, xpEarned int) (bool, error)
	GetUserPassportStamps(userID string) map[string]PassportStamp
	SaveCertificate(userID string, cert CertificateResponse) (bool, error)
	GetCertificate(userID string) (*CertificateResponse, bool)
	GetUserDisplayName(userID string) string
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

	// Tab 2, 3, 4 & Live Passport XP
	GetAdventurerLevels() ([]AdventurerLevelItem, error)
	UpdateAdventurerLevel(level int, req UpdateAdventurerLevelRequest) (*AdventurerLevelItem, error)
	GetUserXPExtras(userID string) (approvedChallengeXP int, manualBonusXP int, err error)
	ListAdminProfiles() ([]AdminUserProfileItem, error)
	VerifyUserXP(userID, verifiedBy string, req VerifyUserXPRequest) (*AdminUserProfileItem, error)
	ListShareTemplates() ([]PostingShareTemplateItem, error)
	UpdateShareTemplate(id string, req UpdateShareTemplateRequest) (*PostingShareTemplateItem, error)
	GetUserTrips(userID string) ([]GamificationTripItem, int, error)
	AwardPointCreatorXP(userID, destinationID, destinationName string, xpDelta int) (bool, error)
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
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-002",
			Name:          "Jam Gadang & Taman Panorama Bukittinggi",
			Regency:       "Kota Bukittinggi",
			Latitude:      -0.30519,
			Longitude:     100.36947,
			BadgeName:     "Lencana Penjaga Waktu Minang",
			QRPlacardCode: "QR-SMBR-BKT-002",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-003",
			Name:          "Istano Basa Pagaruyung Batusangkar",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.47126,
			Longitude:     100.62142,
			BadgeName:     "Lencana Pusaka Pagaruyung",
			QRPlacardCode: "QR-SMBR-TND-003",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-005",
			Name:          "Kawasan Bahari Terpadu Mandeh",
			Regency:       "Kab. Pesisir Selatan",
			Latitude:      -1.2186,
			Longitude:     100.4192,
			BadgeName:     "Lencana Raja Ampat Ranah Minang",
			QRPlacardCode: "QR-SMBR-PSL-005",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-006",
			Name:          "Jembatan Layang & Panorama Kelok 9",
			Regency:       "Kab. Lima Puluh Kota",
			Latitude:      -0.0681,
			Longitude:     100.6978,
			BadgeName:     "Lencana Ikon Kelok Sembilan",
			QRPlacardCode: "QR-SMBR-LPK-006",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-007",
			Name:          "Puncak Lawang & Panorama Danau Maninjau",
			Regency:       "Kab. Agam",
			Latitude:      -0.2683,
			Longitude:     100.2375,
			BadgeName:     "Lencana Panorama Danau Maninjau",
			QRPlacardCode: "QR-SMBR-AGM-007",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-009",
			Name:          "Pantai Air Manis & Batu Malin Kundang",
			Regency:       "Kota Padang",
			Latitude:      -0.9897,
			Longitude:     100.3592,
			BadgeName:     "Lencana Legenda Pantai Air Manis",
			QRPlacardCode: "QR-SMBR-PDG-009",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-013",
			Name:          "Nagari Tuo Pariangan (Desa Terindah)",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.4578,
			Longitude:     100.4936,
			BadgeName:     "Lencana Nagari Tuo Pariangan",
			QRPlacardCode: "QR-SMBR-TND-013",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-018",
			Name:          "Danau Singkarak & Sentra Kuliner Ikan Bilih",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.6175,
			Longitude:     100.5367,
			BadgeName:     "Lencana Danau Singkarak",
			QRPlacardCode: "QR-SMBR-TND-018",
			XPReward:      CheckInXPBonus,
		},
		{
			ID:            "dest-019",
			Name:          "Cagar Alam & Air Terjun Lembah Anai",
			Regency:       "Kab. Tanah Datar",
			Latitude:      -0.4836,
			Longitude:     100.3389,
			BadgeName:     "Lencana Pesona Lembah Anai",
			QRPlacardCode: "QR-SMBR-TND-019",
			XPReward:      CheckInXPBonus,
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
	extraCheckInSpots  map[string]models.IconicSpotItem   // destinasi check-in aktif di luar 10 spot ikonik
	blockedSpots       map[string]bool                    // destinasi pending/rejected/closed untuk pengujian
	passports          map[string]map[string]PassportStamp // key: user_id -> destination_id -> stamp snapshot
	certificates       map[string]CertificateResponse     // key: user_id -> cert
	challenges         map[string]ChallengeItem           // key: challenge_id
	challengeRewards   map[string]UserChallengeRewardItem // key: claim_id
	userChallengeIndex map[string]string                  // key: challenge_id::user_id -> claim_id
	levels             map[int]AdventurerLevelItem        // key: level 1..5
	xpAdjustments      map[string][]xpAdjustmentRecord    // key: user_id
	shareTemplates     map[string]PostingShareTemplateItem
}

// NewRepository membuat instance repository gamifikasi in-memory
func NewRepository() Repository {
	repo := &inMemoryRepository{
		iconicSpots:        make([]models.IconicSpotItem, 0),
		allCatalog:         make(map[string]models.IconicSpotItem),
		extraCheckInSpots:  make(map[string]models.IconicSpotItem),
		blockedSpots:       make(map[string]bool),
		passports:          make(map[string]map[string]PassportStamp),
		certificates:       make(map[string]CertificateResponse),
		challenges:         make(map[string]ChallengeItem),
		challengeRewards:   make(map[string]UserChallengeRewardItem),
		userChallengeIndex: make(map[string]string),
		levels:             make(map[int]AdventurerLevelItem),
		xpAdjustments:      make(map[string][]xpAdjustmentRecord),
		shareTemplates:     make(map[string]PostingShareTemplateItem),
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

	for _, lvl := range defaultAdventurerLevels() {
		r.levels[lvl.Level] = lvl
	}
	for _, tpl := range defaultShareTemplates() {
		r.shareTemplates[tpl.ID] = tpl
	}
}

func (r *inMemoryRepository) GetIconicSpots() []models.IconicSpotItem {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make([]models.IconicSpotItem, 0, len(r.iconicSpots))
	for _, s := range r.iconicSpots {
		if r.blockedSpots[strings.ToLower(s.ID)] {
			continue
		}
		s.XPReward = normalizeSpotXPReward(s.XPReward)
		s.CheckInRadiusM = normalizeCheckInRadiusM(s.CheckInRadiusM)
		result = append(result, s)
	}
	return result
}

func (r *inMemoryRepository) GetSpotByID(id string) (*models.IconicSpotItem, bool) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	trimmed := strings.TrimSpace(id)
	normID := normalizeSpotLookupID(trimmed)
	for i := range r.iconicSpots {
		sp := r.iconicSpots[i]
		if r.blockedSpots[strings.ToLower(sp.ID)] {
			continue
		}
		if strings.ToLower(sp.ID) == normID ||
			(sp.QRPlacardCode != "" && strings.EqualFold(sp.QRPlacardCode, trimmed)) ||
			strings.EqualFold(sp.Name, trimmed) {
			sp.XPReward = normalizeSpotXPReward(sp.XPReward)
			sp.CheckInRadiusM = normalizeCheckInRadiusM(sp.CheckInRadiusM)
			return &sp, true
		}
	}
	for _, sp := range r.extraCheckInSpots {
		if r.blockedSpots[strings.ToLower(sp.ID)] {
			continue
		}
		if strings.ToLower(sp.ID) == normID ||
			(sp.QRPlacardCode != "" && strings.EqualFold(sp.QRPlacardCode, trimmed)) ||
			strings.EqualFold(sp.Name, trimmed) {
			cp := sp
			cp.XPReward = normalizeSpotXPReward(cp.XPReward)
			cp.CheckInRadiusM = normalizeCheckInRadiusM(cp.CheckInRadiusM)
			return &cp, true
		}
	}
	return nil, false
}

func (r *inMemoryRepository) SetIconicSpots(spots []AdminIconicSpotInput, updatedBy string) ([]models.IconicSpotItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	existingXP := make(map[string]int, len(r.iconicSpots))
	for _, s := range r.iconicSpots {
		if s.XPReward > 0 {
			existingXP[strings.ToLower(s.ID)] = s.XPReward
		}
	}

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
		if in.XPReward != nil {
			if *in.XPReward <= 0 {
				return nil, fmt.Errorf("xp_reward untuk destinasi '%s' harus lebih besar dari 0", in.DestinationID)
			}
			base.XPReward = *in.XPReward
		} else if curXP, hasExisting := existingXP[destID]; hasExisting {
			base.XPReward = curXP
		} else {
			base.XPReward = normalizeSpotXPReward(base.XPReward)
		}
		next = append(next, base)
	}
	r.iconicSpots = next
	result := make([]models.IconicSpotItem, len(next))
	copy(result, next)
	return result, nil
}

func (r *inMemoryRepository) AddPassportStamp(userID, spotID string, t time.Time, xpEarned int) (bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	if r.passports[userID] == nil {
		r.passports[userID] = make(map[string]PassportStamp)
	}
	if _, exists := r.passports[userID][spotID]; exists {
		return false, nil
	}
	r.passports[userID][spotID] = PassportStamp{
		CheckedInAt: t,
		XPEarned:    normalizeSpotXPReward(xpEarned),
	}
	return true, nil
}

func (r *inMemoryRepository) GetUserPassportStamps(userID string) map[string]PassportStamp {
	r.mu.RLock()
	defer r.mu.RUnlock()

	result := make(map[string]PassportStamp)
	if stamps, ok := r.passports[userID]; ok {
		for k, v := range stamps {
			result[k] = v
		}
	}
	return result
}

func (r *inMemoryRepository) SaveCertificate(userID string, cert CertificateResponse) (bool, error) {
	r.mu.Lock()
	defer r.mu.Unlock()
	if _, exists := r.certificates[userID]; exists {
		return false, nil
	}
	r.certificates[userID] = cert
	return true, nil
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

func (r *inMemoryRepository) GetUserDisplayName(userID string) string {
	return ""
}

func (r *inMemoryRepository) GetLeaderboard(limit int) ([]LeaderboardEntry, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	if limit <= 0 {
		limit = 20
	}
	required := len(r.iconicSpots)

	entries := make([]LeaderboardEntry, 0, len(r.passports))
	for uid, stamps := range r.passports {
		if len(stamps) == 0 {
			continue
		}
		var lastAt time.Time
		for _, st := range stamps {
			if st.CheckedInAt.After(lastAt) {
				lastAt = st.CheckedInAt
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

func (r *inMemoryRepository) sortedLevelsLocked() []AdventurerLevelItem {
	levels := make([]AdventurerLevelItem, 0, len(r.levels))
	for _, lvl := range r.levels {
		levels = append(levels, lvl)
	}
	sort.Slice(levels, func(i, j int) bool {
		return levels[i].Level < levels[j].Level
	})
	return levels
}

func (r *inMemoryRepository) GetAdventurerLevels() ([]AdventurerLevelItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	return r.sortedLevelsLocked(), nil
}

func (r *inMemoryRepository) UpdateAdventurerLevel(level int, req UpdateAdventurerLevelRequest) (*AdventurerLevelItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	existing, ok := r.levels[level]
	if !ok {
		return nil, ErrLevelNotFound
	}
	if s := strings.TrimSpace(req.Name); s != "" {
		existing.Name = s
	}
	if s := strings.TrimSpace(req.Title); s != "" {
		existing.Title = s
	}
	if s := strings.TrimSpace(req.BadgeIcon); s != "" {
		existing.BadgeIcon = s
	}
	if s := strings.TrimSpace(req.BadgeColor); s != "" {
		existing.BadgeColor = s
	}
	if s := strings.TrimSpace(req.PerkDescription); s != "" {
		existing.PerkDescription = s
	}
	existing.MinTrips = req.MinTrips
	existing.MinCheckpoints = req.MinCheckpoints
	existing.MinXP = req.MinXP
	existing.MaxXP = req.MaxXP

	r.levels[level] = existing
	cp := existing
	return &cp, nil
}

func (r *inMemoryRepository) GetUserXPExtras(userID string) (int, int, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	approvedXP := 0
	for _, rw := range r.challengeRewards {
		if rw.UserID == userID && rw.Status == ClaimStatusDelivered {
			if ch, ok := r.challenges[rw.ChallengeID]; ok {
				approvedXP += ch.RewardPoints
			}
		}
	}

	manualXP := 0
	for _, adj := range r.xpAdjustments[userID] {
		manualXP += adj.XPDelta
	}
	return approvedXP, manualXP, nil
}

func (r *inMemoryRepository) buildAdminProfileLocked(userID string, levels []AdventurerLevelItem) AdminUserProfileItem {
	stampsMap := r.passports[userID]
	stamps := make([]stampRecord, 0, len(stampsMap))
	for destID, stamp := range stampsMap {
		destName := destID
		city := ""
		badge := ""
		if spot, ok := r.allCatalog[strings.ToLower(destID)]; ok {
			destName = spot.Name
			city = spot.Regency
			badge = spot.BadgeName
		} else {
			for _, sp := range r.iconicSpots {
				if strings.EqualFold(sp.ID, destID) {
					destName = sp.Name
					city = sp.Regency
					badge = sp.BadgeName
					break
				}
			}
		}
		stamps = append(stamps, stampRecord{
			ID:              fmt.Sprintf("gps-%s-%s", userID, destID),
			DestinationID:   destID,
			DestinationName: destName,
			CityRegency:     city,
			BadgeTitle:      badge,
			CheckedInAt:     stamp.CheckedInAt,
			XPEarned:        normalizeStampXP(stamp.XPEarned),
		})
	}

	approved := make([]approvedRewardRecord, 0)
	for _, rw := range r.challengeRewards {
		if rw.UserID != userID || rw.Status != ClaimStatusDelivered {
			continue
		}
		pts := 0
		title := rw.ChallengeTitle
		if ch, ok := r.challenges[rw.ChallengeID]; ok {
			pts = ch.RewardPoints
			if title == "" {
				title = ch.Title
			}
		}
		ts := time.Now().UTC()
		if rw.ApprovedAt != nil {
			ts = *rw.ApprovedAt
		} else if rw.ClaimedAt != nil {
			ts = *rw.ClaimedAt
		} else if rw.CompletedAt != nil {
			ts = *rw.CompletedAt
		}
		approved = append(approved, approvedRewardRecord{
			ID:             rw.ID,
			ChallengeTitle: title,
			RewardPoints:   pts,
			RewardTitle:    rw.Reward,
			RewardNotes:    rw.RewardNotes,
			ApprovedAt:     ts,
		})
	}

	adjs := append([]xpAdjustmentRecord{}, r.xpAdjustments[userID]...)

	fullName := "Penjelajah " + userID
	if cert, ok := r.certificates[userID]; ok && strings.TrimSpace(cert.RecipientName) != "" {
		fullName = cert.RecipientName
	}

	return assembleAdminUserProfile(profileAssemblyInput{
		UserID:          userID,
		FullName:        fullName,
		PhoneNumber:     "",
		Stamps:          stamps,
		ApprovedRewards: approved,
		Adjustments:     adjs,
	}, levels)
}

func (r *inMemoryRepository) ListAdminProfiles() ([]AdminUserProfileItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	userSet := make(map[string]struct{})
	for uid := range r.passports {
		userSet[uid] = struct{}{}
	}
	for _, rw := range r.challengeRewards {
		userSet[rw.UserID] = struct{}{}
	}
	for uid := range r.xpAdjustments {
		userSet[uid] = struct{}{}
	}
	for uid := range r.certificates {
		userSet[uid] = struct{}{}
	}

	levels := r.sortedLevelsLocked()
	profiles := make([]AdminUserProfileItem, 0, len(userSet))
	for uid := range userSet {
		profiles = append(profiles, r.buildAdminProfileLocked(uid, levels))
	}

	sort.Slice(profiles, func(i, j int) bool {
		if profiles[i].TotalXP != profiles[j].TotalXP {
			return profiles[i].TotalXP > profiles[j].TotalXP
		}
		if profiles[i].LastActiveAt != profiles[j].LastActiveAt {
			return profiles[i].LastActiveAt > profiles[j].LastActiveAt
		}
		return profiles[i].UserID < profiles[j].UserID
	})
	return profiles, nil
}

func (r *inMemoryRepository) VerifyUserXP(userID, verifiedBy string, req VerifyUserXPRequest) (*AdminUserProfileItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	now := time.Now().UTC()
	actor := strings.TrimSpace(verifiedBy)
	if actor == "" {
		actor = "admin"
	}
	rec := xpAdjustmentRecord{
		ID:              generateXPAdjustmentID(now),
		UserID:          userID,
		DestinationID:   strings.TrimSpace(req.DestinationID),
		DestinationName: strings.TrimSpace(req.DestinationName),
		XPDelta:         req.XPDelta,
		Source:          "ADMIN_VERIFY",
		BadgeTitle:      strings.TrimSpace(req.BadgeTitle),
		Notes:           strings.TrimSpace(req.Notes),
		VerifiedBy:      actor,
		CreatedAt:       now,
	}
	r.xpAdjustments[userID] = append(r.xpAdjustments[userID], rec)

	levels := r.sortedLevelsLocked()
	profile := r.buildAdminProfileLocked(userID, levels)
	return &profile, nil
}

func (r *inMemoryRepository) AwardPointCreatorXP(userID, destinationID, destinationName string, xpDelta int) (bool, error) {
	uid := strings.TrimSpace(userID)
	destID := strings.TrimSpace(destinationID)
	if uid == "" || destID == "" || xpDelta <= 0 {
		return false, nil
	}

	r.mu.Lock()
	defer r.mu.Unlock()

	for _, adj := range r.xpAdjustments[uid] {
		if strings.EqualFold(strings.TrimSpace(adj.Source), SourcePointCreator) &&
			strings.EqualFold(strings.TrimSpace(adj.DestinationID), destID) {
			return false, nil
		}
	}

	destName := strings.TrimSpace(destinationName)
	if destName == "" {
		destName = "Destinasi Sumatera Barat"
	}
	now := time.Now().UTC()
	rec := xpAdjustmentRecord{
		ID:              generateXPAdjustmentID(now),
		UserID:          uid,
		DestinationID:   destID,
		DestinationName: destName,
		XPDelta:         xpDelta,
		Source:          SourcePointCreator,
		BadgeTitle:      "Pembuat Titik Destinasi",
		Notes:           fmt.Sprintf("Bonus Pembuat Titik: %s (+%d XP).", destName, xpDelta),
		VerifiedBy:      "system",
		CreatedAt:       now,
	}
	r.xpAdjustments[uid] = append(r.xpAdjustments[uid], rec)
	return true, nil
}

func (r *inMemoryRepository) ListShareTemplates() ([]PostingShareTemplateItem, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	out := make([]PostingShareTemplateItem, 0, len(r.shareTemplates))
	for _, tpl := range r.shareTemplates {
		cp := tpl
		if strings.TrimSpace(cp.QRImageURL) == "" {
			cp.QRImageURL = buildQRImageURL(cp.QRDownloadURL)
		}
		out = append(out, cp)
	}

	sort.Slice(out, func(i, j int) bool {
		rank := func(id string) int {
			switch id {
			case "tpl-transparent":
				return 0
			case "tpl-fullcard":
				return 1
			default:
				return 2
			}
		}
		ri, rj := rank(out[i].ID), rank(out[j].ID)
		if ri != rj {
			return ri < rj
		}
		return out[i].ID < out[j].ID
	})
	return out, nil
}

func (r *inMemoryRepository) UpdateShareTemplate(id string, req UpdateShareTemplateRequest) (*PostingShareTemplateItem, error) {
	r.mu.Lock()
	defer r.mu.Unlock()

	existing, ok := r.shareTemplates[id]
	if !ok {
		return nil, ErrShareTemplateNotFound
	}
	if s := strings.TrimSpace(req.TemplateName); s != "" {
		existing.TemplateName = s
	}
	existing.WatermarkText = strings.TrimSpace(req.WatermarkText)
	existing.QRDownloadURL = strings.TrimSpace(req.QRDownloadURL)
	existing.QRImageURL = buildQRImageURL(existing.QRDownloadURL)
	if s := strings.TrimSpace(req.BackgroundBannerURL); s != "" {
		existing.BackgroundBannerURL = s
	}
	if s := strings.TrimSpace(req.BadgePlaceholderText); s != "" {
		existing.BadgePlaceholderText = s
	}

	r.shareTemplates[id] = existing
	cp := existing
	return &cp, nil
}

func (r *inMemoryRepository) GetUserTrips(userID string) ([]GamificationTripItem, int, error) {
	r.mu.RLock()
	defer r.mu.RUnlock()

	type stampedTrip struct {
		item GamificationTripItem
		ts   time.Time
	}

	entries := make([]stampedTrip, 0)
	if stamps, ok := r.passports[userID]; ok {
		for spotID, stamp := range stamps {
			name := spotID
			regency := "Sumatera Barat"
			badge := "Penjelajah Nagari"
			if spot, exists := r.allCatalog[strings.ToLower(spotID)]; exists {
				name = spot.Name
				if strings.TrimSpace(spot.Regency) != "" {
					regency = spot.Regency
				}
				if strings.TrimSpace(spot.BadgeName) != "" {
					badge = spot.BadgeName
				}
			}
			entries = append(entries, stampedTrip{
				ts: stamp.CheckedInAt,
				item: GamificationTripItem{
					ID:              "trip-gps-" + spotID,
					DestinationID:   spotID,
					DestinationName: name,
					CityRegency:     regency,
					Category:        "Wisata Sumbar",
					VisitedAt:       stamp.CheckedInAt.UTC().Format(time.RFC3339),
					CoverImage:      "",
					Source:          "GPS_CHECKIN",
					StoryNotes:      fmt.Sprintf("Check-in GPS terverifikasi di %s (%s).", name, regency),
					BadgeTitle:      badge,
					XPEarned:        normalizeStampXP(stamp.XPEarned),
				},
			})
		}
	}

	for _, adj := range r.xpAdjustments[userID] {
		name := strings.TrimSpace(adj.DestinationName)
		if name == "" {
			name = "Destinasi Sumatera Barat"
		}
		badge := strings.TrimSpace(adj.BadgeTitle)
		if badge == "" {
			badge = "Penjelajah Terverifikasi"
		}
		notes := strings.TrimSpace(adj.Notes)
		if notes == "" {
			notes = fmt.Sprintf("Kunjungan terverifikasi admin (+%d XP).", adj.XPDelta)
		}
		entries = append(entries, stampedTrip{
			ts: adj.CreatedAt,
			item: GamificationTripItem{
				ID:              adj.ID,
				DestinationID:   adj.DestinationID,
				DestinationName: name,
				CityRegency:     "Sumatera Barat",
				Category:        "Wisata Sumbar",
				VisitedAt:       adj.CreatedAt.UTC().Format(time.RFC3339),
				CoverImage:      "",
				Source:          adj.Source,
				StoryNotes:      notes,
				BadgeTitle:      badge,
				XPEarned:        adj.XPDelta,
			},
		})
	}

	sort.Slice(entries, func(i, j int) bool {
		if !entries[i].ts.Equal(entries[j].ts) {
			return entries[i].ts.After(entries[j].ts)
		}
		return entries[i].item.ID < entries[j].item.ID
	})

	trips := make([]GamificationTripItem, len(entries))
	for i := range entries {
		trips[i] = entries[i].item
	}
	totalDest := len(r.allCatalog)
	if totalDest < 20 {
		totalDest = 20
	}
	return trips, totalDest, nil
}
