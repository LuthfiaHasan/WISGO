package gamification

import (
	"fmt"
	"sort"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/models"
)

// Repository antarmuka penyimpanan data stempel paspor digital, titik ikonik, dan sertifikat
type Repository interface {
	GetIconicSpots() []models.IconicSpotItem
	GetSpotByID(id string) (*models.IconicSpotItem, bool)
	SetIconicSpots(spots []AdminIconicSpotInput, updatedBy string) ([]models.IconicSpotItem, error)
	AddPassportStamp(userID, spotID string, t time.Time) (bool, error)
	GetUserPassportStamps(userID string) map[string]time.Time
	SaveCertificate(userID string, cert CertificateResponse) error
	GetCertificate(userID string) (*CertificateResponse, bool)
	GetLeaderboard(limit int) ([]LeaderboardEntry, error)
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
	mu           sync.RWMutex
	iconicSpots  []models.IconicSpotItem
	allCatalog   map[string]models.IconicSpotItem
	passports    map[string]map[string]time.Time // key: user_id -> destination_id -> time
	certificates map[string]CertificateResponse  // key: user_id -> cert
}

// NewRepository membuat instance repository gamifikasi in-memory
func NewRepository() Repository {
	repo := &inMemoryRepository{
		iconicSpots:  make([]models.IconicSpotItem, 0),
		allCatalog:   make(map[string]models.IconicSpotItem),
		passports:    make(map[string]map[string]time.Time),
		certificates: make(map[string]CertificateResponse),
	}
	repo.seedData()
	return repo
}

func (r *inMemoryRepository) seedData() {
	r.iconicSpots = defaultIconicSpots()
	for _, s := range r.iconicSpots {
		r.allCatalog[strings.ToLower(s.ID)] = s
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
