-- ============================================================================
-- MIGRATION 000011: Backend Unduh Maps Hybrid (offline_bundles + user_offline_maps)
-- 1. Upgrade tabel offline_bundles (metadata radius, zoom adaptif, estimasi tile, bbox)
-- 2. Buat tabel user_offline_maps untuk sinkronisasi riwayat "Peta Lokasi Offline Saya"
--    per pengguna (radius 5 / 15 / 30 / 50 / 100 km, jumlah ubin, ukuran byte/MB).
-- ============================================================================

ALTER TABLE offline_bundles ADD COLUMN IF NOT EXISTS default_radius_km DOUBLE PRECISION NOT NULL DEFAULT 15.0;
ALTER TABLE offline_bundles ADD COLUMN IF NOT EXISTS min_zoom INT NOT NULL DEFAULT 10;
ALTER TABLE offline_bundles ADD COLUMN IF NOT EXISTS max_zoom INT NOT NULL DEFAULT 13;
ALTER TABLE offline_bundles ADD COLUMN IF NOT EXISTS estimated_tiles INT NOT NULL DEFAULT 0;
ALTER TABLE offline_bundles ADD COLUMN IF NOT EXISTS bbox_json JSONB NOT NULL DEFAULT '{}'::jsonb;

CREATE TABLE IF NOT EXISTS user_offline_maps (
    id VARCHAR(80) PRIMARY KEY,
    user_id VARCHAR(80) NOT NULL DEFAULT 'usr-001',
    area_id VARCHAR(80) NOT NULL,
    area_name VARCHAR(200) NOT NULL,
    regency VARCHAR(120) NOT NULL DEFAULT 'Sumatera Barat',
    category VARCHAR(80) NOT NULL DEFAULT 'Alam & Geopark',
    center_lat DOUBLE PRECISION NOT NULL,
    center_lng DOUBLE PRECISION NOT NULL,
    radius_km DOUBLE PRECISION NOT NULL DEFAULT 15.0,
    min_zoom INT NOT NULL DEFAULT 10,
    max_zoom INT NOT NULL DEFAULT 13,
    tile_count INT NOT NULL DEFAULT 0,
    size_bytes BIGINT NOT NULL DEFAULT 0,
    tile_provider VARCHAR(80) NOT NULL DEFAULT 'Esri World Topo Map',
    tile_url_template TEXT NOT NULL DEFAULT '',
    bundle_version VARCHAR(32) NOT NULL DEFAULT 'v2.2-hybrid-offline',
    downloaded_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    CONSTRAINT uq_user_offline_maps_user_area UNIQUE (user_id, area_id)
);

CREATE INDEX IF NOT EXISTS idx_user_offline_maps_user_downloaded
    ON user_offline_maps (user_id, downloaded_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_offline_maps_area
    ON user_offline_maps (area_id);

-- Seeder awal 1 kawasan peta offline milik usr-001 (Lembah Harau radius 15 km)
INSERT INTO user_offline_maps (
    id, user_id, area_id, area_name, regency, category,
    center_lat, center_lng, radius_km, min_zoom, max_zoom,
    tile_count, size_bytes, tile_provider, tile_url_template,
    bundle_version, downloaded_at, updated_at
)
VALUES (
    'uom-seed-harau',
    'usr-001',
    'dest-001',
    'Lembah Harau (Aka Barayun & Sarasah Bunta)',
    'Kab. Lima Puluh Kota',
    'Alam & Geopark',
    -0.1023,
    100.6728,
    15.0,
    10,
    13,
    148,
    3031040,
    'Esri World Topo Map',
    'https://server.arcgisonline.com/ArcGIS/rest/services/World_Topo_Map/MapServer/tile/{z}/{y}/{x}',
    'v2.2-hybrid-offline',
    NOW() - INTERVAL '1 hour',
    NOW() - INTERVAL '1 hour'
)
ON CONFLICT (user_id, area_id) DO NOTHING;
