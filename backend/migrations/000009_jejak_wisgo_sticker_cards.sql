-- ============================================================================
-- MIGRATION 000009: Jejak WISGO — Stiker Transparan (PNG) & Kartu Penuh
-- Memastikan tabel posting_share_templates menyimpan konfigurasi lengkap:
-- mode (transparent_sticker | full_card | explorer_footprint_card),
-- show_qr_code, custom_photo_url, proposer_name, facilities_json, caption,
-- serta tautan render SVG/PNG untuk riwayat kartu di cloud.
-- ============================================================================

CREATE TABLE IF NOT EXISTS posting_share_templates (
    id VARCHAR(80) PRIMARY KEY,
    user_id VARCHAR(80) NOT NULL DEFAULT 'usr-001',
    trip_id VARCHAR(80) DEFAULT '',
    destination_id VARCHAR(80) DEFAULT '',
    mode VARCHAR(40) NOT NULL DEFAULT 'full_card',
    show_qr_code BOOLEAN NOT NULL DEFAULT TRUE,
    custom_photo_url TEXT DEFAULT '',
    proposer_name VARCHAR(120) DEFAULT '',
    caption TEXT DEFAULT '',
    facilities_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    svg_url TEXT DEFAULT '',
    png_url TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Upgrade idempoten bila tabel posting_share_templates versi sebelumnya sudah ada
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS user_id VARCHAR(80) NOT NULL DEFAULT 'usr-001';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS trip_id VARCHAR(80) DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS destination_id VARCHAR(80) DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS mode VARCHAR(40) NOT NULL DEFAULT 'full_card';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS show_qr_code BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS custom_photo_url TEXT DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS proposer_name VARCHAR(120) DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS caption TEXT DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS facilities_json JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS svg_url TEXT DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS png_url TEXT DEFAULT '';
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS created_at TIMESTAMPTZ NOT NULL DEFAULT NOW();
ALTER TABLE posting_share_templates ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

CREATE INDEX IF NOT EXISTS idx_posting_share_templates_user_created
    ON posting_share_templates (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_posting_share_templates_destination
    ON posting_share_templates (destination_id);

-- Tabel riwayat kartu & stiker user (terpisah bersih dari katalog template jika template punya NOT NULL constraint lain)
CREATE TABLE IF NOT EXISTS user_share_cards (
    id VARCHAR(80) PRIMARY KEY,
    user_id VARCHAR(80) NOT NULL DEFAULT 'usr-001',
    trip_id VARCHAR(80) DEFAULT '',
    destination_id VARCHAR(80) DEFAULT '',
    destination_name VARCHAR(160) DEFAULT '',
    location_region VARCHAR(160) DEFAULT '',
    category_badge VARCHAR(80) DEFAULT '',
    mode VARCHAR(40) NOT NULL DEFAULT 'full_card',
    show_qr_code BOOLEAN NOT NULL DEFAULT TRUE,
    custom_photo_url TEXT DEFAULT '',
    proposer_name VARCHAR(120) DEFAULT '',
    caption TEXT DEFAULT '',
    tagline VARCHAR(200) DEFAULT 'Jelajahi tanpa sinyal di WISGO',
    rating_score NUMERIC(3,1) NOT NULL DEFAULT 4.9,
    explorer_count INT NOT NULL DEFAULT 240,
    facilities_json JSONB NOT NULL DEFAULT '[]'::jsonb,
    svg_url TEXT DEFAULT '',
    png_url TEXT DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_share_cards_user_created
    ON user_share_cards (user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_user_share_cards_destination
    ON user_share_cards (destination_id);

-- Seeder awal Kartu Jejak WISGO Lembah Harau agar riwayat cloud langsung siap diuji
INSERT INTO user_share_cards (
    id, user_id, trip_id, destination_id, destination_name, location_region,
    category_badge, mode, show_qr_code, custom_photo_url, proposer_name,
    caption, tagline, rating_score, explorer_count, facilities_json,
    svg_url, png_url, created_at, updated_at
)
VALUES (
    'share-dest-001-seed',
    'usr-001',
    'dest-001',
    'dest-001',
    'Lembah Harau',
    'Kab. Lima Puluh Kota, Sumatera Barat',
    'Wisata Alam',
    'full_card',
    TRUE,
    'https://images.unsplash.com/photo-1506744038136-46273834b3fb?auto=format&fit=crop&w=1200&q=80',
    'fia',
    'Menikmati megahnya tebing granit Lembah Harau tanpa khawatir hilang sinyal bersama WISGO!',
    'Jelajahi tanpa sinyal di WISGO',
    4.9,
    240,
    '[{"key":"parking","label":"Parkir","icon":"parking"},{"key":"musholla","label":"Musholla","icon":"mosque"},{"key":"toilet","label":"Toilet","icon":"wc"},{"key":"photo_spot","label":"Spot Foto","icon":"camera"}]'::jsonb,
    '/api/v1/destinations/dest-001/share-card.svg?mode=full_card&show_qr_code=true',
    '/api/v1/destinations/dest-001/share-card.png?mode=full_card&show_qr_code=true',
    NOW(),
    NOW()
)
ON CONFLICT (id) DO NOTHING;
