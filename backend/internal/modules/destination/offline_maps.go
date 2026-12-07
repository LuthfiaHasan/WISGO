package destination

import (
	"crypto/sha256"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"math"
	"os"
	"strings"
	"sync"
	"time"

	"github.com/LuthfiaHasan/WISGO/backend/internal/database"
)

const (
	DefaultFallbackTopoTileURL   = "https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}"
	DefaultFallbackStreetTileURL = "https://server.arcgisonline.com/ArcGIS/rest/services/World_Street_Map/MapServer/tile/{z}/{y}/{x}"
	OfflineMapBundleVersion      = "v2.2-hybrid-offline"
)

// SupportedOfflineRadiiKm pilihan radius cakupan peta offline yang sinkron dengan Mobile Flutter (5..100 km)
var SupportedOfflineRadiiKm = []float64{5, 15, 30, 50, 100}

// OfflineMapBBox batas koordinat geografis area peta offline
type OfflineMapBBox struct {
	North float64 `json:"north"`
	South float64 `json:"south"`
	West  float64 `json:"west"`
	East  float64 `json:"east"`
}

// OfflineMapPackMetadata metadata peta hybrid yang dikirim Backend agar HP mengunduh ubin langsung
type OfflineMapPackMetadata struct {
	Provider          string         `json:"provider"`
	TileURLTemplate   string         `json:"tile_url_template"`
	FallbackTileURL   string         `json:"fallback_tile_url"`
	StreetFallbackURL string         `json:"street_fallback_url"`
	CenterLat         float64        `json:"center_lat"`
	CenterLng         float64        `json:"center_lng"`
	RadiusKm          float64        `json:"radius_km"`
	SupportedRadiiKm  []float64      `json:"supported_radii_km"`
	ScopeLabel        string         `json:"scope_label"`
	MinZoom           int            `json:"min_zoom"`
	MaxZoom           int            `json:"max_zoom"`
	EstimatedTiles    int            `json:"estimated_tiles"`
	EstimatedMB       float64        `json:"estimated_mb"`
	BoundingBox       OfflineMapBBox `json:"bounding_box"`
	DownloadStrategy  string         `json:"download_strategy"` // HYBRID_CLIENT_TILE_DOWNLOAD
	ChecksumSHA256    string         `json:"checksum_sha256,omitempty"`
}

// OfflineMapRegionPreset katalog paket wilayah Sumatera Barat siap unduh offline
type OfflineMapRegionPreset struct {
	RegionID      string                  `json:"region_id"`
	Title         string                  `json:"title"`
	Regency       string                  `json:"regency"`
	Category      string                  `json:"category"`
	Description   string                  `json:"description"`
	DestinationID string                  `json:"destination_id,omitempty"`
	MapPack       *OfflineMapPackMetadata `json:"map_pack"`
}

// UserOfflineMapArea satu baris riwayat "Peta Lokasi Offline Saya" milik pengguna (tabel user_offline_maps)
type UserOfflineMapArea struct {
	ID              string  `json:"id"`
	UserID          string  `json:"user_id"`
	AreaID          string  `json:"area_id"`
	AreaName        string  `json:"area_name"`
	Regency         string  `json:"regency"`
	Category        string  `json:"category"`
	CenterLat       float64 `json:"center_lat"`
	CenterLng       float64 `json:"center_lng"`
	RadiusKm        float64 `json:"radius_km"`
	ScopeLabel      string  `json:"scope_label"`
	MinZoom         int     `json:"min_zoom"`
	MaxZoom         int     `json:"max_zoom"`
	TileCount       int     `json:"tile_count"`
	SizeBytes       int64   `json:"size_bytes"`
	SizeMB          float64 `json:"size_mb"`
	TileProvider    string  `json:"tile_provider"`
	TileURLTemplate string  `json:"tile_url_template"`
	BundleVersion   string  `json:"bundle_version"`
	DownloadedAt    string  `json:"downloaded_at"`
	UpdatedAt       string  `json:"updated_at"`
}

// SaveUserOfflineMapRequest payload saat HP selesai mengunduh peta offline & menyinkronkan ke cloud
type SaveUserOfflineMapRequest struct {
	UserID          string  `json:"user_id,omitempty"`
	AreaID          string  `json:"area_id"`
	AreaName        string  `json:"area_name"`
	Regency         string  `json:"regency,omitempty"`
	Category        string  `json:"category,omitempty"`
	CenterLat       float64 `json:"center_lat"`
	CenterLng       float64 `json:"center_lng"`
	RadiusKm        float64 `json:"radius_km"`
	MinZoom         int     `json:"min_zoom,omitempty"`
	MaxZoom         int     `json:"max_zoom,omitempty"`
	TileCount       int     `json:"tile_count,omitempty"`
	SizeBytes       int64   `json:"size_bytes,omitempty"`
	TileProvider    string  `json:"tile_provider,omitempty"`
	TileURLTemplate string  `json:"tile_url_template,omitempty"`
}

// UserOfflineMapsSummaryResponse respon GET /api/v1/offline-maps/my-areas
type UserOfflineMapsSummaryResponse struct {
	Status      string               `json:"status"`
	Table       string               `json:"table"`
	UserID      string               `json:"user_id"`
	TotalAreas  int                  `json:"total_areas"`
	TotalTiles  int                  `json:"total_tiles"`
	TotalSizeMB float64              `json:"total_size_mb"`
	Areas       []UserOfflineMapArea `json:"areas"`
}

var (
	userOfflineMapsMu  sync.RWMutex
	userOfflineMapsMem = []UserOfflineMapArea{
		{
			ID:              "uom-seed-harau",
			UserID:          "usr-001",
			AreaID:          "dest-001",
			AreaName:        "Lembah Harau (Aka Barayun & Sarasah Bunta)",
			Regency:         "Kab. Lima Puluh Kota",
			Category:        "Alam & Geopark",
			CenterLat:       -0.1023,
			CenterLng:       100.6728,
			RadiusKm:        15.0,
			ScopeLabel:      "Area Kecamatan & Akses Jalan",
			MinZoom:         10,
			MaxZoom:         13,
			TileCount:       148,
			SizeBytes:       3031040,
			SizeMB:          2.89,
			TileProvider:    "Esri World Topo Map",
			TileURLTemplate: DefaultFallbackTopoTileURL,
			BundleVersion:   OfflineMapBundleVersion,
			DownloadedAt:    time.Now().Add(-1 * time.Hour).Format(time.RFC3339),
			UpdatedAt:       time.Now().Add(-1 * time.Hour).Format(time.RFC3339),
		},
	}
)

// ResolveMapboxPublicToken mengembalikan Mapbox Public Access Token (hanya yang berawalan pk.)
// dari environment MAPBOX_ACCESS_TOKEN; token rahasia (sk.) tidak pernah diekspos ke klien.
func ResolveMapboxPublicToken() string {
	token := strings.TrimSpace(os.Getenv("MAPBOX_ACCESS_TOKEN"))
	if strings.HasPrefix(token, "pk.") {
		return token
	}
	return ""
}

// ResolveActiveOfflineTileConfig memilih URL Mapbox Outdoors jika MAPBOX_ACCESS_TOKEN valid (pk.*),
// atau fallback gratis bebas API Key ke Esri World Topo Map.
func ResolveActiveOfflineTileConfig() (provider, tileURL string) {
	if token := ResolveMapboxPublicToken(); token != "" {
		return "Mapbox Outdoors v12", fmt.Sprintf("https://api.mapbox.com/styles/v1/mapbox/outdoors-v12/tiles/256/{z}/{x}/{y}@2x?access_token=%s", token)
	}
	return "Esri World Topo Map", DefaultFallbackTopoTileURL
}

// OfflineRadiusScopeLabel label cakupan yang 100% sinkron dengan Mobile OfflineMapTileService
func OfflineRadiusScopeLabel(radiusKm float64) string {
	switch {
	case radiusKm <= 5:
		return "Kawasan Wisata (Detail Penuh)"
	case radiusKm <= 15:
		return "Area Kecamatan & Akses Jalan"
	case radiusKm <= 30:
		return "1 Kabupaten / Koridor Wisata"
	case radiusKm <= 50:
		return "Lintas Kota / Jalur Panjang"
	default:
		return "1 Provinsi / Lintas Sumatera Barat"
	}
}

// ZoomRangeForOfflineRadius rentang zoom adaptif yang 100% sinkron dengan Mobile OfflineMapTileService
func ZoomRangeForOfflineRadius(radiusKm float64) (minZoom, maxZoom int) {
	switch {
	case radiusKm <= 5:
		return 11, 14
	case radiusKm <= 15:
		return 10, 13
	case radiusKm <= 30:
		return 9, 13
	case radiusKm <= 50:
		return 9, 12
	default:
		return 8, 11
	}
}

func latLngToSlippyTile(lat, lng float64, zoom int) (int, int) {
	n := math.Exp2(float64(zoom))
	x := int(math.Floor(((lng + 180.0) / 360.0) * n))
	latRad := lat * math.Pi / 180.0
	y := int(math.Floor((1.0 - math.Log(math.Tan(latRad)+1.0/math.Cos(latRad))/math.Pi) / 2.0 * n))
	maxTile := int(n) - 1
	if x < 0 {
		x = 0
	} else if x > maxTile {
		x = maxTile
	}
	if y < 0 {
		y = 0
	} else if y > maxTile {
		y = maxTile
	}
	return x, y
}

// ComputeOfflineMapPack menghitung bounding box, jumlah ubin Web Mercator, estimasi MB, & konfigurasi tile
func ComputeOfflineMapPack(lat, lng, radiusKm float64) *OfflineMapPackMetadata {
	if lat == 0 && lng == 0 {
		lat, lng = -0.9471, 100.4172
	}
	if radiusKm <= 0 {
		radiusKm = 15.0
	}
	if radiusKm > 100.0 {
		radiusKm = 100.0
	}

	minZ, maxZ := ZoomRangeForOfflineRadius(radiusKm)
	latDelta := radiusKm / 111.0
	cosLat := math.Abs(math.Cos(lat * math.Pi / 180.0))
	if cosLat < 0.2 {
		cosLat = 0.2
	}
	lngDelta := radiusKm / (111.32 * cosLat)

	north := math.Min(85.0, lat+latDelta)
	south := math.Max(-85.0, lat-latDelta)
	west := math.Max(-180.0, lng-lngDelta)
	east := math.Min(180.0, lng+lngDelta)

	totalTiles := 0
	for z := minZ; z <= maxZ; z++ {
		tlX, tlY := latLngToSlippyTile(north, west, z)
		brX, brY := latLngToSlippyTile(south, east, z)
		minX, maxX := tlX, brX
		if minX > maxX {
			minX, maxX = maxX, minX
		}
		minY, maxY := tlY, brY
		if minY > maxY {
			minY, maxY = maxY, minY
		}
		totalTiles += (maxX - minX + 1) * (maxY - minY + 1)
	}

	estimatedMB := math.Round((float64(totalTiles)*20.0/1024.0)*100) / 100
	provider, tileURL := ResolveActiveOfflineTileConfig()

	bbox := OfflineMapBBox{
		North: math.Round(north*100000) / 100000,
		South: math.Round(south*100000) / 100000,
		West:  math.Round(west*100000) / 100000,
		East:  math.Round(east*100000) / 100000,
	}

	return &OfflineMapPackMetadata{
		Provider:          provider,
		TileURLTemplate:   tileURL,
		FallbackTileURL:   DefaultFallbackTopoTileURL,
		StreetFallbackURL: DefaultFallbackStreetTileURL,
		CenterLat:         lat,
		CenterLng:         lng,
		RadiusKm:          radiusKm,
		SupportedRadiiKm:  SupportedOfflineRadiiKm,
		ScopeLabel:        OfflineRadiusScopeLabel(radiusKm),
		MinZoom:           minZ,
		MaxZoom:           maxZ,
		EstimatedTiles:    totalTiles,
		EstimatedMB:       estimatedMB,
		BoundingBox:       bbox,
		DownloadStrategy:  "HYBRID_CLIENT_TILE_DOWNLOAD",
	}
}

// GetOfflineMapRegions mengembalikan katalog 6 paket wilayah peta offline Sumatera Barat
func (s *service) GetOfflineMapRegions() []OfflineMapRegionPreset {
	specs := []struct {
		id, title, regency, cat, desc, destID string
		lat, lng, radiusKm                    float64
	}{
		{
			id: "region-harau-lpk", title: "Kawasan Lembah Harau & Kelok 9", regency: "Kab. Lima Puluh Kota",
			cat: "Alam & Geopark", desc: "Mencakup tebing granit Harau, Sarasah Bunta, Aka Barayun, dan jembatan layang Kelok 9.",
			destID: "dest-001", lat: -0.1023, lng: 100.6728, radiusKm: 15,
		},
		{
			id: "region-bukittinggi-agam", title: "Bukittinggi, Ngarai Sianok & Danau Maninjau", regency: "Kota Bukittinggi & Kab. Agam",
			cat: "Budaya & Panorama", desc: "Koridor wisata Jam Gadang, Ngarai Sianok, Kelok 44, Puncak Lawang, dan Danau Maninjau.",
			destID: "dest-002", lat: -0.3052, lng: 100.3692, radiusKm: 30,
		},
		{
			id: "region-tanah-datar-anai", title: "Lembah Anai, Padang Panjang & Pagaruyung", regency: "Kab. Tanah Datar",
			cat: "Sejarah & Jalur Ekstrem", desc: "Jalur wisata Air Terjun Lembah Anai, Danau Singkarak, Nagari Pariangan, dan Istano Basa Pagaruyung.",
			destID: "dest-004", lat: -0.4712, lng: 100.6215, radiusKm: 30,
		},
		{
			id: "region-padang-pantai", title: "Kota Padang, Pantai Air Manis & Sitinjau Lauik", regency: "Kota Padang",
			cat: "Bahari & Kuliner", desc: "Mencakup Kota Tua Padang, Batu Malin Kundang, Pantai Padang, Bungus, dan jalur Sitinjau Lauik.",
			destID: "dest-003", lat: -0.9471, lng: 100.4172, radiusKm: 15,
		},
		{
			id: "region-mandeh-pessel", title: "Kawasan Bahari Mandeh & Pantai Carocok Painan", regency: "Kab. Pesisir Selatan",
			cat: "Bahari & Pulau", desc: "Peta pesisir selatan, Puncak Mandeh, Pulau Cubadak, dan Pantai Carocok siap blank spot.",
			destID: "dest-005", lat: -1.2421, lng: 100.4250, radiusKm: 30,
		},
		{
			id: "region-sumbar-full", title: "Paket Lintas Provinsi Sumatera Barat (100 km)", regency: "Seluruh Sumatera Barat",
			cat: "Lintas Provinsi", desc: "Cakupan luas lintas kota/kabupaten Sumatera Barat dengan zoom adaptif hemat memori.",
			destID: "dest-002", lat: -0.5500, lng: 100.4500, radiusKm: 100,
		},
	}

	out := make([]OfflineMapRegionPreset, 0, len(specs))
	for _, sp := range specs {
		pack := ComputeOfflineMapPack(sp.lat, sp.lng, sp.radiusKm)
		out = append(out, OfflineMapRegionPreset{
			RegionID:      sp.id,
			Title:         sp.title,
			Regency:       sp.regency,
			Category:      sp.cat,
			Description:   sp.desc,
			DestinationID: sp.destID,
			MapPack:       pack,
		})
	}
	return out
}

// EstimateOfflineMapArea menghitung estimasi tile & MB dari destination_id atau koordinat lat/lng + radius_km
func (s *service) EstimateOfflineMapArea(destID string, lat, lng, radiusKm float64) (*OfflineMapPackMetadata, string) {
	label := "Titik Koordinat Kustom"
	if strings.TrimSpace(destID) != "" {
		if dest, err := s.repo.FindByID(destID, false, 0, 0); err == nil && dest != nil {
			lat = dest.Latitude
			lng = dest.Longitude
			label = dest.Name
		}
	}
	pack := ComputeOfflineMapPack(lat, lng, radiusKm)
	return pack, label
}

// UpsertUserOfflineMap menyimpan / menyinkronkan area peta offline yang selesai diunduh user ke tabel user_offline_maps
func (s *service) UpsertUserOfflineMap(req SaveUserOfflineMapRequest) (*UserOfflineMapArea, error) {
	areaID := strings.TrimSpace(req.AreaID)
	areaName := strings.TrimSpace(req.AreaName)
	if areaID == "" {
		return nil, fmt.Errorf("field 'area_id' wajib diisi")
	}

	if dest, err := s.repo.FindByID(areaID, false, 0, 0); err == nil && dest != nil {
		if areaName == "" {
			areaName = dest.Name
		}
		if req.Regency == "" {
			req.Regency = dest.CityRegency
		}
		if req.Category == "" {
			req.Category = dest.Category
		}
		if req.CenterLat == 0 && req.CenterLng == 0 {
			req.CenterLat = dest.Latitude
			req.CenterLng = dest.Longitude
		}
	}
	if areaName == "" {
		return nil, fmt.Errorf("field 'area_name' wajib diisi")
	}

	uid := strings.TrimSpace(req.UserID)
	if uid == "" {
		uid = "usr-001"
	}
	radiusKm := req.RadiusKm
	if radiusKm <= 0 {
		radiusKm = 15.0
	}
	pack := ComputeOfflineMapPack(req.CenterLat, req.CenterLng, radiusKm)

	minZ := req.MinZoom
	maxZ := req.MaxZoom
	if minZ <= 0 || maxZ <= 0 {
		minZ, maxZ = pack.MinZoom, pack.MaxZoom
	}
	tileCount := req.TileCount
	if tileCount <= 0 {
		tileCount = pack.EstimatedTiles
	}
	sizeBytes := req.SizeBytes
	if sizeBytes <= 0 {
		sizeBytes = int64(tileCount) * 20480
	}
	provider := strings.TrimSpace(req.TileProvider)
	if provider == "" {
		provider = pack.Provider
	}
	tileURL := strings.TrimSpace(req.TileURLTemplate)
	if tileURL == "" {
		tileURL = pack.TileURLTemplate
	}
	regency := strings.TrimSpace(req.Regency)
	if regency == "" {
		regency = "Sumatera Barat"
	}
	category := strings.TrimSpace(req.Category)
	if category == "" {
		category = "Alam & Geopark"
	}

	now := time.Now()
	nowStr := now.Format(time.RFC3339)
	rec := UserOfflineMapArea{
		ID:              fmt.Sprintf("uom-%s-%s", uid, strings.ToLower(strings.ReplaceAll(areaID, " ", "-"))),
		UserID:          uid,
		AreaID:          areaID,
		AreaName:        areaName,
		Regency:         regency,
		Category:        category,
		CenterLat:       pack.CenterLat,
		CenterLng:       pack.CenterLng,
		RadiusKm:        pack.RadiusKm,
		ScopeLabel:      pack.ScopeLabel,
		MinZoom:         minZ,
		MaxZoom:         maxZ,
		TileCount:       tileCount,
		SizeBytes:       sizeBytes,
		SizeMB:          math.Round((float64(sizeBytes)/(1024*1024))*100) / 100,
		TileProvider:    provider,
		TileURLTemplate: tileURL,
		BundleVersion:   OfflineMapBundleVersion,
		DownloadedAt:    nowStr,
		UpdatedAt:       nowStr,
	}

	userOfflineMapsMu.Lock()
	filtered := make([]UserOfflineMapArea, 0, len(userOfflineMapsMem)+1)
	filtered = append(filtered, rec)
	for _, existing := range userOfflineMapsMem {
		if strings.EqualFold(existing.UserID, rec.UserID) && strings.EqualFold(existing.AreaID, rec.AreaID) {
			continue
		}
		filtered = append(filtered, existing)
	}
	userOfflineMapsMem = filtered
	userOfflineMapsMu.Unlock()

	if db := database.GetDB(); db != nil && database.IsConnected() {
		_, _ = db.Exec(`
			INSERT INTO user_offline_maps (
				id, user_id, area_id, area_name, regency, category,
				center_lat, center_lng, radius_km, min_zoom, max_zoom,
				tile_count, size_bytes, tile_provider, tile_url_template,
				bundle_version, downloaded_at, updated_at
			) VALUES (
				$1, $2, $3, $4, $5, $6,
				$7, $8, $9, $10, $11,
				$12, $13, $14, $15,
				$16, $17, $17
			)
			ON CONFLICT (user_id, area_id) DO UPDATE SET
				area_name = EXCLUDED.area_name,
				regency = EXCLUDED.regency,
				category = EXCLUDED.category,
				center_lat = EXCLUDED.center_lat,
				center_lng = EXCLUDED.center_lng,
				radius_km = EXCLUDED.radius_km,
				min_zoom = EXCLUDED.min_zoom,
				max_zoom = EXCLUDED.max_zoom,
				tile_count = EXCLUDED.tile_count,
				size_bytes = EXCLUDED.size_bytes,
				tile_provider = EXCLUDED.tile_provider,
				tile_url_template = EXCLUDED.tile_url_template,
				bundle_version = EXCLUDED.bundle_version,
				downloaded_at = EXCLUDED.downloaded_at,
				updated_at = NOW();
		`, rec.ID, rec.UserID, rec.AreaID, rec.AreaName, rec.Regency, rec.Category,
			rec.CenterLat, rec.CenterLng, rec.RadiusKm, rec.MinZoom, rec.MaxZoom,
			rec.TileCount, rec.SizeBytes, rec.TileProvider, rec.TileURLTemplate,
			rec.BundleVersion, now)
	}

	return &rec, nil
}

// ListUserOfflineMaps mengambil daftar "Peta Lokasi Offline Saya" beserta ringkasan total ukuran
func (s *service) ListUserOfflineMaps(userID string) *UserOfflineMapsSummaryResponse {
	uid := strings.TrimSpace(userID)
	if uid == "" {
		uid = "usr-001"
	}

	var areas []UserOfflineMapArea

	if db := database.GetDB(); db != nil && database.IsConnected() {
		rows, err := db.Query(`
			SELECT id, user_id, area_id, area_name, regency, category,
			       center_lat, center_lng, radius_km, min_zoom, max_zoom,
			       tile_count, size_bytes, tile_provider, tile_url_template,
			       bundle_version, downloaded_at, updated_at
			FROM user_offline_maps
			WHERE user_id = $1
			ORDER BY downloaded_at DESC;
		`, uid)
		if err == nil {
			defer rows.Close()
			for rows.Next() {
				var a UserOfflineMapArea
				var dlAt, upAt time.Time
				if err := rows.Scan(
					&a.ID, &a.UserID, &a.AreaID, &a.AreaName, &a.Regency, &a.Category,
					&a.CenterLat, &a.CenterLng, &a.RadiusKm, &a.MinZoom, &a.MaxZoom,
					&a.TileCount, &a.SizeBytes, &a.TileProvider, &a.TileURLTemplate,
					&a.BundleVersion, &dlAt, &upAt,
				); err == nil {
					a.ScopeLabel = OfflineRadiusScopeLabel(a.RadiusKm)
					a.SizeMB = math.Round((float64(a.SizeBytes)/(1024*1024))*100) / 100
					a.DownloadedAt = dlAt.Format(time.RFC3339)
					a.UpdatedAt = upAt.Format(time.RFC3339)
					areas = append(areas, a)
				}
			}
		}
	}

	if areas == nil {
		userOfflineMapsMu.RLock()
		for _, a := range userOfflineMapsMem {
			if strings.EqualFold(a.UserID, uid) {
				areas = append(areas, a)
			}
		}
		userOfflineMapsMu.RUnlock()
	}
	if areas == nil {
		areas = []UserOfflineMapArea{}
	}

	totalTiles := 0
	var totalBytes int64
	for _, a := range areas {
		totalTiles += a.TileCount
		totalBytes += a.SizeBytes
	}

	return &UserOfflineMapsSummaryResponse{
		Status:      "ok",
		Table:       "user_offline_maps",
		UserID:      uid,
		TotalAreas:  len(areas),
		TotalTiles:  totalTiles,
		TotalSizeMB: math.Round((float64(totalBytes)/(1024*1024))*100) / 100,
		Areas:       areas,
	}
}

// DeleteUserOfflineMap menghapus satu area peta offline dari daftar cloud user
func (s *service) DeleteUserOfflineMap(idOrAreaID, userID string) error {
	target := strings.TrimSpace(idOrAreaID)
	uid := strings.TrimSpace(userID)
	if uid == "" {
		uid = "usr-001"
	}
	if target == "" {
		return fmt.Errorf("id atau area_id tidak boleh kosong")
	}

	deleted := false
	if db := database.GetDB(); db != nil && database.IsConnected() {
		res, err := db.Exec(`
			DELETE FROM user_offline_maps
			WHERE user_id = $1 AND (LOWER(id) = LOWER($2) OR LOWER(area_id) = LOWER($2));
		`, uid, target)
		if err == nil {
			if n, _ := res.RowsAffected(); n > 0 {
				deleted = true
			}
		}
	}

	userOfflineMapsMu.Lock()
	kept := make([]UserOfflineMapArea, 0, len(userOfflineMapsMem))
	for _, a := range userOfflineMapsMem {
		if strings.EqualFold(a.UserID, uid) &&
			(strings.EqualFold(a.ID, target) || strings.EqualFold(a.AreaID, target)) {
			deleted = true
			continue
		}
		kept = append(kept, a)
	}
	userOfflineMapsMem = kept
	userOfflineMapsMu.Unlock()

	if !deleted {
		return fmt.Errorf("area peta offline '%s' tidak ditemukan untuk user '%s'", target, uid)
	}
	return nil
}

func persistOfflineBundleMapMetadata(destID string, pack *OfflineMapPackMetadata, rawBundleBytes []byte) {
	if pack == nil {
		return
	}
	sum := sha256.Sum256(rawBundleBytes)
	pack.ChecksumSHA256 = hex.EncodeToString(sum[:])

	db := database.GetDB()
	if db == nil || !database.IsConnected() {
		return
	}
	bboxBytes, _ := json.Marshal(pack.BoundingBox)
	_, _ = db.Exec(`
		UPDATE offline_bundles
		SET map_tiles_url = $2,
		    default_radius_km = $3,
		    min_zoom = $4,
		    max_zoom = $5,
		    estimated_tiles = $6,
		    bbox_json = $7::jsonb,
		    checksum_sha256 = $8,
		    updated_at = NOW()
		WHERE destination_id = $1;
	`, destID, pack.TileURLTemplate, pack.RadiusKm, pack.MinZoom, pack.MaxZoom, pack.EstimatedTiles, string(bboxBytes), pack.ChecksumSHA256)
}
