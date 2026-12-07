package destination

import (
	"encoding/json"
	"fmt"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
)

// TrailCheckpoint satu pos / titik penting di sepanjang jalur trekking jalan kaki wisata terpencil
type TrailCheckpoint struct {
	Name        string  `json:"name"`
	Type        string  `json:"type"` // trailhead | checkpoint | water | danger | destination
	Lat         float64 `json:"lat"`
	Lng         float64 `json:"lng"`
	KmFromStart float64 `json:"km_from_start"`
	Note        string  `json:"note,omitempty"`
}

// DestinationTrail jalur setapak kurasi untuk wisata terpencil (dari Posko/Parkiran Terakhir ke destinasi)
type DestinationTrail struct {
	ID                   string            `json:"id"`
	DestinationID        string            `json:"destination_id"`
	TrailName            string            `json:"trail_name"`
	TrailheadName        string            `json:"trailhead_name"`
	TrailheadLat         float64           `json:"trailhead_lat"`
	TrailheadLng         float64           `json:"trailhead_lng"`
	DistanceKm           float64           `json:"distance_km"`
	EstimatedWalkMinutes int               `json:"estimated_walk_minutes"`
	ElevationGainM       int               `json:"elevation_gain_m"`
	Difficulty           string            `json:"difficulty"`
	GuideRequired        bool              `json:"guide_required"`
	WaterSourcesNote     string            `json:"water_sources_note,omitempty"`
	SafetyNotes          string            `json:"safety_notes,omitempty"`
	Waypoints            [][2]float64      `json:"waypoints"`
	Checkpoints          []TrailCheckpoint `json:"checkpoints"`
	UpdatedAt            string            `json:"updated_at"`
}

// UpsertDestinationTrailRequest payload admin/pokdarwis untuk menambah atau memperbarui jalur trekking
type UpsertDestinationTrailRequest struct {
	TrailName            string            `json:"trail_name"`
	TrailheadName        string            `json:"trailhead_name"`
	TrailheadLat         float64           `json:"trailhead_lat"`
	TrailheadLng         float64           `json:"trailhead_lng"`
	DistanceKm           float64           `json:"distance_km"`
	EstimatedWalkMinutes int               `json:"estimated_walk_minutes"`
	ElevationGainM       int               `json:"elevation_gain_m"`
	Difficulty           string            `json:"difficulty"`
	GuideRequired        bool              `json:"guide_required"`
	WaterSourcesNote     string            `json:"water_sources_note"`
	SafetyNotes          string            `json:"safety_notes"`
	Waypoints            [][2]float64      `json:"waypoints"`
	Checkpoints          []TrailCheckpoint `json:"checkpoints"`
}

var (
	destinationTrailsMu  sync.RWMutex
	destinationTrailsMem = defaultSumbarTrails()
)

func defaultSumbarTrails() []DestinationTrail {
	nowStr := time.Now().Format(time.RFC3339)
	return []DestinationTrail{
		{
			ID:                   "trail-nyarai",
			DestinationID:        "dest_nyarai",
			TrailName:            "Jalur Trekking Hutan Gamaran — Air Terjun Nyarai",
			TrailheadName:        "Posko Pokdarwis Salibutan (Parkiran Terakhir)",
			TrailheadLat:         -0.6845,
			TrailheadLng:         100.3075,
			DistanceKm:           5.2,
			EstimatedWalkMinutes: 110,
			ElevationGainM:       240,
			Difficulty:           "Sedang - Curam",
			GuideRequired:        true,
			WaterSourcesNote:     "Aliran Sungai Gamaran di Pos 1 dan Pos 2 (bawa minimal 1,5L air minum).",
			SafetyNotes:          "Wajib didampingi pemandu lokal Pokdarwis. Jalur menyeberangi anak sungai; hindari saat hujan deras di hulu.",
			Waypoints: [][2]float64{
				{-0.6845, 100.3075},
				{-0.6805, 100.3112},
				{-0.6762, 100.3148},
				{-0.6718, 100.3185},
				{-0.6672, 100.3212},
				{-0.6630, 100.3238},
				{-0.6590, 100.3260},
			},
			Checkpoints: []TrailCheckpoint{
				{Name: "Posko Pokdarwis Salibutan", Type: "trailhead", Lat: -0.6845, Lng: 100.3075, KmFromStart: 0.0, Note: "Registrasi wisatawan, parkir kendaraan, & titik kumpul pemandu resmi."},
				{Name: "Pos 1 — Jembatan Rimba Gamaran", Type: "checkpoint", Lat: -0.6762, Lng: 100.3148, KmFromStart: 1.7, Note: "Area teduh hutan tropis, jalur mulai tanah merah & akar pohon."},
				{Name: "Pos 2 — Penyeberangan Sungai", Type: "water", Lat: -0.6672, Lng: 100.3212, KmFromStart: 3.5, Note: "Cek arus sungai sebelum menyeberang. Sinyal seluler sudah blank spot."},
				{Name: "Air Terjun Nyarai", Type: "destination", Lat: -0.6590, Lng: 100.3260, KmFromStart: 5.2, Note: "Kolam zamrud alami di tengah Hutan Gamaran."},
			},
			UpdatedAt: nowStr,
		},
		{
			ID:                   "trail-harau",
			DestinationID:        "dest-001",
			TrailName:            "Jalur Setapak Lembah Harau — Sarasah Bunta & Aie Luluih",
			TrailheadName:        "Parkiran Utama Lembah Harau (Aka Barayun)",
			TrailheadLat:         -0.1095,
			TrailheadLng:         100.6685,
			DistanceKm:           2.4,
			EstimatedWalkMinutes: 45,
			ElevationGainM:       115,
			Difficulty:           "Mudah - Sedang",
			GuideRequired:        false,
			WaterSourcesNote:     "Warung warga tersedia di sekitar Aka Barayun & Sarasah Bunta.",
			SafetyNotes:          "Batu setapak menuju Sarasah Aie Luluih bisa licin oleh embun pagi; gunakan sandal/sepatu outdoor anti-selip.",
			Waypoints: [][2]float64{
				{-0.1095, 100.6685},
				{-0.1072, 100.6696},
				{-0.1048, 100.6708},
				{-0.1025, 100.6710},
				{-0.0998, 100.6724},
				{-0.0972, 100.6740},
			},
			Checkpoints: []TrailCheckpoint{
				{Name: "Parkiran Utama Lembah Harau", Type: "trailhead", Lat: -0.1095, Lng: 100.6685, KmFromStart: 0.0, Note: "Akses mobil & bus pariwisata berhenti di kawasan Aka Barayun."},
				{Name: "Jembatan Lembah & Sawah Granit", Type: "checkpoint", Lat: -0.1048, Lng: 100.6708, KmFromStart: 0.8, Note: "Spot foto tebing granit Lembah Harau menjulang 100m."},
				{Name: "Air Terjun Sarasah Bunta", Type: "water", Lat: -0.1025, Lng: 100.6710, KmFromStart: 1.3, Note: "Kolam air terjun jernih ramah keluarga di Lembah Harau."},
				{Name: "Air Terjun Sarasah Aie Luluih", Type: "destination", Lat: -0.0972, Lng: 100.6740, KmFromStart: 2.4, Note: "Air terjun alami bertingkat di dalam kawasan Lembah Harau, Kab. Lima Puluh Kota."},
			},
			UpdatedAt: nowStr,
		},
		{
			ID:                   "trail-ngarai",
			DestinationID:        "dest-002",
			TrailName:            "Jalur Jalan Kaki Janjang Koto Gadang — Ngarai Sianok",
			TrailheadName:        "Gerbang Janjang Koto Gadang (Sisi Bukittinggi)",
			TrailheadLat:         -0.3088,
			TrailheadLng:         100.3652,
			DistanceKm:           1.8,
			EstimatedWalkMinutes: 40,
			ElevationGainM:       130,
			Difficulty:           "Sedang",
			GuideRequired:        false,
			WaterSourcesNote:     "Tersedia beberapa pos istirahat & kedai minuman di kedua gerbang.",
			SafetyNotes:          "Anak tangga cukup curam dan bisa licin saat hujan/kabut sore; jaga jarak saat melewati jembatan gantung.",
			Waypoints: [][2]float64{
				{-0.3088, 100.3652},
				{-0.3074, 100.3665},
				{-0.3061, 100.3679},
				{-0.3052, 100.3692},
				{-0.3038, 100.3706},
			},
			Checkpoints: []TrailCheckpoint{
				{Name: "Gerbang Janjang Koto Gadang", Type: "trailhead", Lat: -0.3088, Lng: 100.3652, KmFromStart: 0.0, Note: "Awal jalur anak tangga tembok Koto Gadang."},
				{Name: "Jembatan Gantung Ngarai Sianok", Type: "checkpoint", Lat: -0.3061, Lng: 100.3679, KmFromStart: 0.9, Note: "Menyeberangi sungai di dasar ngarai dengan panorama tebing."},
				{Name: "Puncak Panorama Ngarai Sianok", Type: "destination", Lat: -0.3052, Lng: 100.3692, KmFromStart: 1.8, Note: "Titik pandang utama Ngarai Sianok & Gunung Singgalang."},
			},
			UpdatedAt: nowStr,
		},
		{
			ID:                   "trail-silokek",
			DestinationID:        "dest_silokek",
			TrailName:            "Jalur Geopark Nasional Silokek — Pasir Putih & Gua Basurek",
			TrailheadName:        "Posko Geopark Silokek",
			TrailheadLat:         -0.6425,
			TrailheadLng:         100.9765,
			DistanceKm:           3.1,
			EstimatedWalkMinutes: 65,
			ElevationGainM:       145,
			Difficulty:           "Sedang",
			GuideRequired:        false,
			WaterSourcesNote:     "Bawa air minum dari Posko Silokek; jalur menyusuri tepi Sungai Batang Kuantan.",
			SafetyNotes:          "Jalur karst berbatu dan sinyal sangat lemah di dalam ngarai; bawa senter bila masuk area mulut gua.",
			Waypoints: [][2]float64{
				{-0.6425, 100.9765},
				{-0.6392, 100.9794},
				{-0.6360, 100.9818},
				{-0.6336, 100.9837},
				{-0.6315, 100.9852},
			},
			Checkpoints: []TrailCheckpoint{
				{Name: "Posko Geopark Silokek", Type: "trailhead", Lat: -0.6425, Lng: 100.9765, KmFromStart: 0.0, Note: "Pusat informasi geopark & parkir kendaraan."},
				{Name: "Jembatan Gantung Batang Kuantan", Type: "checkpoint", Lat: -0.6360, Lng: 100.9818, KmFromStart: 1.6, Note: "Jalur menyusuri tebing karst purba."},
				{Name: "Pasir Putih & Gua Basurek Silokek", Type: "destination", Lat: -0.6315, Lng: 100.9852, KmFromStart: 3.1, Note: "Area pasir putih tepi sungai & tebing geopark."},
			},
			UpdatedAt: nowStr,
		},
		{
			ID:                   "trail-mandeh",
			DestinationID:        "dest-005",
			TrailName:            "Jalur Trekking Bukit Puncak Mandeh",
			TrailheadName:        "Pos Parkir Carocok Tarusan",
			TrailheadLat:         -1.2088,
			TrailheadLng:         100.4128,
			DistanceKm:           1.6,
			EstimatedWalkMinutes: 35,
			ElevationGainM:       120,
			Difficulty:           "Mudah - Sedang",
			GuideRequired:        false,
			WaterSourcesNote:     "Warung tersedia di area dermaga dan puncak.",
			SafetyNotes:          "Jalur menanjak terbuka terpapar matahari pesisir; gunakan topi & sunblock.",
			Waypoints: [][2]float64{
				{-1.2088, 100.4128},
				{-1.2064, 100.4146},
				{-1.2040, 100.4164},
				{-1.2015, 100.4180},
			},
			Checkpoints: []TrailCheckpoint{
				{Name: "Pos Parkir Carocok Tarusan", Type: "trailhead", Lat: -1.2088, Lng: 100.4128, KmFromStart: 0.0, Note: "Titik parkir sebelum jalur tanjakan bukit."},
				{Name: "Pos Pandang Teluk Mandeh", Type: "checkpoint", Lat: -1.2040, Lng: 100.4164, KmFromStart: 0.9, Note: "Panorama pulau-pulau gugusan Mandeh."},
				{Name: "Puncak Mandeh", Type: "destination", Lat: -1.2015, Lng: 100.4180, KmFromStart: 1.6, Note: "Titik pandang 360° Teluk Mandeh."},
			},
			UpdatedAt: nowStr,
		},
	}
}

func trailMatchesQuery(t DestinationTrail, query string) bool {
	q := strings.ToLower(strings.TrimSpace(query))
	if q == "" {
		return false
	}
	normQ := strings.ReplaceAll(q, "-", "_")
	normDest := strings.ReplaceAll(strings.ToLower(t.DestinationID), "-", "_")
	if normDest == normQ || strings.ToLower(t.ID) == q {
		return true
	}
	hay := strings.ToLower(t.TrailName + " " + t.TrailheadName + " " + t.DestinationID)
	if strings.Contains(hay, q) {
		return true
	}
	// Alias umum antara ID mobile dan backend
	switch {
	case (strings.Contains(q, "harau") || q == "region-harau-lpk") && normDest == "dest_001":
		return true
	case (strings.Contains(q, "nyarai") || strings.Contains(q, "gamaran")) && normDest == "dest_nyarai":
		return true
	case (strings.Contains(q, "sianok") || strings.Contains(q, "bukittinggi") || strings.Contains(q, "koto gadang")) && normDest == "dest_002":
		return true
	case strings.Contains(q, "silokek") && normDest == "dest_silokek":
		return true
	case strings.Contains(q, "mandeh") && normDest == "dest_005":
		return true
	}
	return false
}

// ListDestinationTrails mengembalikan seluruh jalur trekking wisata alam dari PostgreSQL (atau fallback memori)
func (s *service) ListDestinationTrails() []DestinationTrail {
	if db := database.GetDB(); db != nil && database.IsConnected() {
		rows, err := db.Query(`
			SELECT id, destination_id, trail_name, trailhead_name, trailhead_lat, trailhead_lng,
			       distance_km, estimated_walk_minutes, elevation_gain_m, difficulty, guide_required,
			       COALESCE(water_sources_note, ''), COALESCE(safety_notes, ''),
			       COALESCE(waypoints_json::text, '[]'), COALESCE(checkpoints_json::text, '[]'),
			       updated_at
			FROM destination_trails
			ORDER BY distance_km DESC
		`)
		if err == nil {
			defer rows.Close()
			var list []DestinationTrail
			for rows.Next() {
				var t DestinationTrail
				var wpRaw, cpRaw string
				var updAt time.Time
				if err := rows.Scan(
					&t.ID, &t.DestinationID, &t.TrailName, &t.TrailheadName,
					&t.TrailheadLat, &t.TrailheadLng, &t.DistanceKm, &t.EstimatedWalkMinutes,
					&t.ElevationGainM, &t.Difficulty, &t.GuideRequired,
					&t.WaterSourcesNote, &t.SafetyNotes, &wpRaw, &cpRaw, &updAt,
				); err == nil {
					_ = json.Unmarshal([]byte(wpRaw), &t.Waypoints)
					_ = json.Unmarshal([]byte(cpRaw), &t.Checkpoints)
					t.UpdatedAt = updAt.Format(time.RFC3339)
					list = append(list, t)
				}
			}
			if len(list) > 0 {
				return list
			}
		}
	}

	destinationTrailsMu.RLock()
	defer destinationTrailsMu.RUnlock()
	out := make([]DestinationTrail, len(destinationTrailsMem))
	copy(out, destinationTrailsMem)
	return out
}

// GetDestinationTrail mencari jalur trekking kurasi berdasarkan ID, slug, atau nama destinasi
func (s *service) GetDestinationTrail(idOrSlugOrName string) (*DestinationTrail, bool) {
	all := s.ListDestinationTrails()
	for i := range all {
		if trailMatchesQuery(all[i], idOrSlugOrName) {
			found := all[i]
			return &found, true
		}
	}
	// Coba resolusi lewat repository destinasi jika id berupa slug/UUID
	if dest, err := s.repo.FindByID(idOrSlugOrName, false, 0, 0); err == nil && dest != nil {
		for i := range all {
			if trailMatchesQuery(all[i], dest.ID) || trailMatchesQuery(all[i], dest.Name) || trailMatchesQuery(all[i], dest.Slug) {
				found := all[i]
				return &found, true
			}
		}
	}
	return nil, false
}

// UpsertDestinationTrail menambah atau memperbarui jalur trekking kurasi ke PostgreSQL & cache memori
func (s *service) UpsertDestinationTrail(destID string, req UpsertDestinationTrailRequest) (*DestinationTrail, error) {
	cleanDestID := strings.TrimSpace(destID)
	if cleanDestID == "" {
		return nil, fmt.Errorf("destination_id wajib diisi")
	}
	if strings.TrimSpace(req.TrailName) == "" {
		return nil, fmt.Errorf("field 'trail_name' wajib diisi")
	}
	if strings.TrimSpace(req.TrailheadName) == "" {
		req.TrailheadName = "Posko / Parkiran Terakhir"
	}
	if len(req.Waypoints) < 2 {
		return nil, fmt.Errorf("field 'waypoints' minimal berisi 2 titik koordinat [lat, lng]")
	}
	if req.TrailheadLat == 0 && req.TrailheadLng == 0 {
		req.TrailheadLat = req.Waypoints[0][0]
		req.TrailheadLng = req.Waypoints[0][1]
	}
	if req.EstimatedWalkMinutes <= 0 {
		if req.DistanceKm > 0 {
			req.EstimatedWalkMinutes = int((req.DistanceKm / 3.2) * 60.0)
			if req.EstimatedWalkMinutes < 10 {
				req.EstimatedWalkMinutes = 10
			}
		} else {
			req.EstimatedWalkMinutes = 30
		}
	}
	if strings.TrimSpace(req.Difficulty) == "" {
		req.Difficulty = "Sedang"
	}

	now := time.Now()
	rec := DestinationTrail{
		ID:                   fmt.Sprintf("trail-%s", strings.ToLower(strings.ReplaceAll(cleanDestID, " ", "-"))),
		DestinationID:        cleanDestID,
		TrailName:            strings.TrimSpace(req.TrailName),
		TrailheadName:        strings.TrimSpace(req.TrailheadName),
		TrailheadLat:         req.TrailheadLat,
		TrailheadLng:         req.TrailheadLng,
		DistanceKm:           req.DistanceKm,
		EstimatedWalkMinutes: req.EstimatedWalkMinutes,
		ElevationGainM:       req.ElevationGainM,
		Difficulty:           strings.TrimSpace(req.Difficulty),
		GuideRequired:        req.GuideRequired,
		WaterSourcesNote:     strings.TrimSpace(req.WaterSourcesNote),
		SafetyNotes:          strings.TrimSpace(req.SafetyNotes),
		Waypoints:            req.Waypoints,
		Checkpoints:          req.Checkpoints,
		UpdatedAt:            now.Format(time.RFC3339),
	}

	destinationTrailsMu.Lock()
	updated := make([]DestinationTrail, 0, len(destinationTrailsMem)+1)
	updated = append(updated, rec)
	for _, existing := range destinationTrailsMem {
		if strings.EqualFold(existing.DestinationID, rec.DestinationID) {
			continue
		}
		updated = append(updated, existing)
	}
	destinationTrailsMem = updated
	destinationTrailsMu.Unlock()

	if db := database.GetDB(); db != nil && database.IsConnected() {
		wpBytes, _ := json.Marshal(rec.Waypoints)
		cpBytes, _ := json.Marshal(rec.Checkpoints)
		_, _ = db.Exec(`
			INSERT INTO destination_trails (
				id, destination_id, trail_name, trailhead_name, trailhead_lat, trailhead_lng,
				distance_km, estimated_walk_minutes, elevation_gain_m, difficulty, guide_required,
				water_sources_note, safety_notes, waypoints_json, checkpoints_json, updated_at
			) VALUES (
				$1, $2, $3, $4, $5, $6,
				$7, $8, $9, $10, $11,
				$12, $13, $14::jsonb, $15::jsonb, $16
			)
			ON CONFLICT (destination_id) DO UPDATE SET
				trail_name = EXCLUDED.trail_name,
				trailhead_name = EXCLUDED.trailhead_name,
				trailhead_lat = EXCLUDED.trailhead_lat,
				trailhead_lng = EXCLUDED.trailhead_lng,
				distance_km = EXCLUDED.distance_km,
				estimated_walk_minutes = EXCLUDED.estimated_walk_minutes,
				elevation_gain_m = EXCLUDED.elevation_gain_m,
				difficulty = EXCLUDED.difficulty,
				guide_required = EXCLUDED.guide_required,
				water_sources_note = EXCLUDED.water_sources_note,
				safety_notes = EXCLUDED.safety_notes,
				waypoints_json = EXCLUDED.waypoints_json,
				checkpoints_json = EXCLUDED.checkpoints_json,
				updated_at = NOW();
		`, rec.ID, rec.DestinationID, rec.TrailName, rec.TrailheadName, rec.TrailheadLat, rec.TrailheadLng,
			rec.DistanceKm, rec.EstimatedWalkMinutes, rec.ElevationGainM, rec.Difficulty, rec.GuideRequired,
			rec.WaterSourcesNote, rec.SafetyNotes, string(wpBytes), string(cpBytes), now)
	}

	return &rec, nil
}
