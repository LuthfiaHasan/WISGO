-- ============================================================================
-- MIGRATION 000009: Master Categories (trip_readiness) & Tabel Kesiapan Trip
-- Domain: BE-2 Komunitas (Host-Only Operational Readiness)
-- ============================================================================

-- 1. Seed Kategori Awal Kesiapan Trip di Tabel Master categories (Siap dikelola Admin)
INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order) VALUES
    ('cat_rdy_transportasi', 'transportasi', 'Transportasi', 'trip_readiness', 'Armada, driver, bahan bakar, dan koordinasi titik kumpul', '#1565C0', 1),
    ('cat_rdy_perizinan', 'perizinan', 'Perizinan', 'trip_readiness', 'Tiket masuk resmi Perda, izin Pokdarwis, dan administrasi', '#6A1B9A', 2),
    ('cat_rdy_akomodasi', 'akomodasi', 'Akomodasi', 'trip_readiness', 'Homestay, tenda, basecamp, dan fasilitas istirahat', '#2E7D32', 3),
    ('cat_rdy_logistik', 'logistik', 'Logistik', 'trip_readiness', 'Konsumsi, air minum, perlengkapan rombongan, dan P3K umum', '#EF6C00', 4),
    ('cat_rdy_keamanan', 'keamanan', 'Keamanan', 'trip_readiness', 'Cek cuaca BMKG, briefing keselamatan, dan kontak darurat', '#C62828', 5)
ON CONFLICT (id) DO NOTHING;

-- 2. Tabel Item Kesiapan Operasional Open Trip (Host-Only)
CREATE TABLE IF NOT EXISTS open_trip_readiness_items (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    sort_order INT NOT NULL DEFAULT 0,
    title VARCHAR(200) NOT NULL,
    description TEXT DEFAULT '',
    category_id VARCHAR(64) REFERENCES categories(id) ON DELETE SET NULL,
    category VARCHAR(100) NOT NULL DEFAULT 'Logistik',
    is_done BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

ALTER TABLE open_trip_readiness_items
    ADD COLUMN IF NOT EXISTS category_id VARCHAR(64) REFERENCES categories(id) ON DELETE SET NULL;

CREATE INDEX IF NOT EXISTS idx_open_trip_readiness_trip_order
    ON open_trip_readiness_items (trip_id, sort_order);
