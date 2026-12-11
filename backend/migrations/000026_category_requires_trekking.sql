-- ============================================================================
-- MIGRATION 000026: Flag requires_trekking pada Master Kategori Destinasi
-- ============================================================================
-- Menentukan kategori destinasi mana yang mewajibkan pengisian Level Jalur
-- (indikator_medan.trekking_level). Admin dapat mengelola kategori dan flag ini
-- secara dinamis melalui endpoint /api/v1/admin/categories.

ALTER TABLE categories
    ADD COLUMN IF NOT EXISTS requires_trekking BOOLEAN NOT NULL DEFAULT FALSE;

-- Pastikan 5 kategori induk destinasi kanonis tersedia
INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order, is_active, requires_trekking)
VALUES
    ('cat-alam-geopark', 'alam-geopark', 'Alam & Geopark', 'destination', 'Wisata bentang alam, tebing granit purba, ngarai, danau pegunungan, dan geopark Sumatera Barat.', '#2E7D32', 1, TRUE, TRUE),
    ('cat-budaya-nagari', 'budaya-nagari', 'Budaya & Nagari', 'destination', 'Wisata warisan budaya Minangkabau, rumah gadang, desa adat terindah, dan sejarah peradaban Minang.', '#C62828', 2, TRUE, FALSE),
    ('cat-hidden-gem', 'hidden-gem', 'Hidden Gem', 'destination', 'Destinasi alami tersembunyi yang asri, minim keramaian, dan membutuhkan edukasi kelestarian tinggi.', '#6A1B9A', 3, TRUE, TRUE),
    ('cat-religi', 'religi', 'Religi', 'destination', 'Wisata masjid bersejarah berarsitektur Minang, surau tarekat, dan jejak peradaban Islam Minangkabau.', '#00695C', 4, TRUE, FALSE),
    ('cat-kuliner', 'kuliner', 'Kuliner', 'destination', 'Sentra kuliner Minangkabau otentik, los lambuang pasar tradisional, rumah makan legendaris, dan sentra rendang.', '#EF6C00', 5, TRUE, FALSE)
ON CONFLICT DO NOTHING;

-- Aktifkan requires_trekking untuk kategori destinasi alam/medan (ID kanonis maupun legacy)
UPDATE categories
SET requires_trekking = TRUE,
    updated_at = CURRENT_TIMESTAMP
WHERE module_type = 'destination'
  AND (
      id IN ('cat-alam-geopark', 'cat-hidden-gem', 'cat_dst_alam', 'cat_dst_geowisata')
      OR LOWER(slug) IN ('alam-geopark', 'hidden-gem', 'geowisata-gua', 'gunung-pendakian')
  );
