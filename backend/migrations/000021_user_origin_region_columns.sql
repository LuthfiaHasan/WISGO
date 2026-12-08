-- =============================================================================
-- Migration 000021: Kolom Wilayah Asal Wisatawan Terstruktur pada Tabel users
-- Mendukung Analitik Asal Wisatawan Dispar Sumbar (Provinsi & Kab/Kota Kemendagri)
-- 100% Backward Compatible (kolom legacy `origin` tetap dipertahankan)
-- =============================================================================

ALTER TABLE IF EXISTS users
    ADD COLUMN IF NOT EXISTS origin_province_id VARCHAR(16) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS origin_province_name VARCHAR(120) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS origin_city_id VARCHAR(16) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS origin_city_name VARCHAR(150) NOT NULL DEFAULT '';

-- Backfill ringan untuk baris lama yang sudah memiliki format "<Kota/Kab>, <Provinsi>"
UPDATE users
SET
    origin_city_name = TRIM(SPLIT_PART(origin, ',', 1)),
    origin_province_name = TRIM(SPLIT_PART(origin, ',', 2))
WHERE TRIM(COALESCE(origin, '')) LIKE '%,%'
  AND TRIM(COALESCE(origin_province_name, '')) = ''
  AND TRIM(COALESCE(origin_city_name, '')) = '';

CREATE INDEX IF NOT EXISTS idx_users_origin_province
    ON users (origin_province_id, origin_province_name);

CREATE INDEX IF NOT EXISTS idx_users_origin_city
    ON users (origin_city_id, origin_city_name);
