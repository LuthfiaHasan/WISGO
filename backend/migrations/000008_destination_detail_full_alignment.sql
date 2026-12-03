-- ============================================================================
-- MIGRASI 000008: SINKRONISASI PENUH DETAIL DESTINASI (3 TAB MOBILE -> DATABASE)
-- 1. Tab Panduan: sub_region, duration_text, perda_ref, terrain_note, facilities_list
-- 2. Tab Tarif & Fasilitas: 5 Chip Lingkup Fasilitas Kawasan + sub_note & fair_max_price_idr di official_tariffs
-- 3. Tab Ulasan: rating, reviews_count, reviewer_name, verified_label, & Ulasan Terverifikasi GPS
-- (Catatan: Kolom Keramaian / crowd_level tidak diubah sesuai instruksi)
-- ============================================================================

-- 1. Tambah kolom pendukung Tab 1, 2, & 3 pada tabel destinations
ALTER TABLE destinations ADD COLUMN IF NOT EXISTS sub_region VARCHAR(160) DEFAULT '';
ALTER TABLE destinations ADD COLUMN IF NOT EXISTS duration_text VARCHAR(160) DEFAULT '';
ALTER TABLE destinations ADD COLUMN IF NOT EXISTS perda_ref VARCHAR(200) DEFAULT '';
ALTER TABLE destinations ADD COLUMN IF NOT EXISTS rating NUMERIC(3,1) NOT NULL DEFAULT 4.9;
ALTER TABLE destinations ADD COLUMN IF NOT EXISTS reviews_count INT NOT NULL DEFAULT 310;

-- 2. Tambah kolom terrain_note & facilities_list (5 Chip Fasilitas Kawasan) pada indikator_medan
ALTER TABLE indikator_medan ADD COLUMN IF NOT EXISTS terrain_note TEXT DEFAULT '';
ALTER TABLE indikator_medan ADD COLUMN IF NOT EXISTS facilities_list JSONB NOT NULL DEFAULT '[]'::jsonb;

-- 3. Tambah kolom sub_note & fair_max_price_idr pada official_tariffs
ALTER TABLE official_tariffs ADD COLUMN IF NOT EXISTS sub_note TEXT DEFAULT '';
ALTER TABLE official_tariffs ADD COLUMN IF NOT EXISTS fair_max_price_idr NUMERIC(12,2) NOT NULL DEFAULT 0;
ALTER TABLE official_tariffs ADD COLUMN IF NOT EXISTS tariff_type VARCHAR(60) DEFAULT 'Resmi Perda';

-- 4. Tambah kolom reviewer_name, verified_label, & real_location_note pada destination_reviews
ALTER TABLE destination_reviews ADD COLUMN IF NOT EXISTS reviewer_name VARCHAR(150) DEFAULT 'Penjelajah WISGO';
ALTER TABLE destination_reviews ADD COLUMN IF NOT EXISTS verified_label VARCHAR(120) DEFAULT 'Terverifikasi • Kemarin';
ALTER TABLE destination_reviews ADD COLUMN IF NOT EXISTS real_location_note TEXT DEFAULT '';

-- 5. Sinkronisasi Data Lembah Harau & Air Terjun Sarasah Bunta (dest-001) 1:1 dengan 5 Screenshot Aplikasi
UPDATE destinations
SET sub_region = 'Kec. Harau, Dekat Payakumbuh',
    duration_text = '25 mnt dari Payakumbuh (3 jam dari Padang)',
    perda_ref = 'Perda Kab. Lima Puluh Kota • Retribusi Daerah',
    distance_km = 14.0,
    estimated_cost = 10000,
    rating = 4.9,
    reviews_count = 310
WHERE id = 'dest-001';

UPDATE indikator_medan
SET vehicle_access = 'Mobil OK',
    trekking_level = 'Mudah (Datar)',
    cellular_signal = 'Sinyal Lemah / Siap Luring',
    guide_need = 'Bisa Mandiri',
    facilities = 'Tempat Parkir Luas Tepi Tebing, Sentra UMKM Makanan & Galamai, +3 lainnya',
    terrain_note = 'Jalan aspal datar di antara tebing granit curam, sangat ramah keluarga, anak-anak, dan lansia.',
    facilities_list = '["Tempat Parkir Luas Tepi Tebing", "Sentra UMKM Makanan & Galamai", "Toilet & Kamar Ganti", "Musholla Harau Asri", "Gazebo Lesehan Tepi Aliran Air"]'::jsonb
WHERE destination_id = 'dest-001';

-- Isi default terrain_note & facilities_list untuk destinasi lainnya yang masih kosong
UPDATE indikator_medan
SET terrain_note = 'Akses jalan kawasan wisata terawat dan ramah keluarga dengan rambu petunjuk resmi Dinas Pariwisata Sumatera Barat.',
    facilities_list = '["Tempat Parkir Resmi Kawasan", "Sentra Kuliner & UMKM Nagari", "Toilet & Kamar Bilas Bersih", "Musholla Kawasan Wisata", "Gazebo & Titik Istirahat"]'::jsonb,
    facilities = 'Tempat Parkir Resmi Kawasan, Sentra Kuliner & UMKM Nagari, +3 lainnya'
WHERE destination_id <> 'dest-001' AND (terrain_note = '' OR terrain_note IS NULL);

-- 6. Sinkronisasi 4 Item Rincian Biaya Resmi Lembah Harau (dest-001) sesuai Tab 2 Tarif & Fasilitas
DELETE FROM official_tariffs WHERE destination_id = 'dest-001';

INSERT INTO official_tariffs (
    id, destination_id, category_id, item_name, sub_note, price, fair_max_price_idr, unit, tariff_type, regulation_ref
) VALUES
    (
        'trf-001-1',
        'dest-001',
        'cat_trf_tiket',
        'Tiket Masuk Gerbang Utama Lembah Harau',
        'Akses seluruh titik air terjun Sarasah & Aka Barayun',
        10000,
        10000,
        'per orang',
        'Resmi Perda',
        'Perda Kab. Lima Puluh Kota • Retribusi Daerah'
    ),
    (
        'trf-001-2',
        'dest-001',
        'cat_trf_parkir',
        'Retribusi Parkir Motor (Roda 2)',
        'Area parkir resmi tepi kolam air terjun',
        3000,
        5000,
        'per kendaraan',
        'Karcis Resmi',
        'Perda Kab. Lima Puluh Kota • Retribusi Daerah'
    ),
    (
        'trf-001-3',
        'dest-001',
        'cat_trf_parkir',
        'Retribusi Parkir Mobil (Roda 4)',
        'Wajib menerima karcis parkir resmi daerah',
        5000,
        10000,
        'per kendaraan',
        'Karcis Resmi',
        'Perda Kab. Lima Puluh Kota • Retribusi Daerah'
    ),
    (
        'trf-001-4',
        'dest-001',
        'cat_trf_sewa',
        'Sewa Gazebo / Pondok Lesehan Keluarga',
        'Durasi sewa 3 jam di tepi aliran air terjun',
        25000,
        35000,
        'per 3 jam',
        'Batas Wajar',
        'Perda Kab. Lima Puluh Kota • Retribusi Daerah'
    )
ON CONFLICT (id) DO UPDATE SET
    item_name = EXCLUDED.item_name,
    sub_note = EXCLUDED.sub_note,
    price = EXCLUDED.price,
    fair_max_price_idr = EXCLUDED.fair_max_price_idr,
    regulation_ref = EXCLUDED.regulation_ref;

-- 7. Sinkronisasi 2 Tips Menjaga Tempat Ini untuk dest-001 sesuai Tab 1 Panduan
INSERT INTO aturan_destinasi (id, destination_id, category_id, title, content)
VALUES
    (
        'tip-harau-01',
        'dest-001',
        'cat_rul_alam',
        'Simpan Tiket QR Digital Sebelum Tiba',
        'Simpan tiket QR digital di perangkat Anda sebelum tiba di lokasi agar tidak terkendala sinyal lemah.'
    ),
    (
        'tip-harau-02',
        'dest-001',
        'cat_rul_alam',
        'Patuhi Tata Tertib & Tarif Resmi Perda',
        'Patuhi tata tertib lokal dan gunakan tarif resmi sesuai Perda Kab. Lima Puluh Kota • Retribusi Daerah.'
    )
ON CONFLICT (id) DO UPDATE SET
    title = EXCLUDED.title,
    content = EXCLUDED.content;

-- 8. Seeder Ulasan Terverifikasi GPS (Hendri Saputra & Siti Aminah) di destination_reviews
INSERT INTO destination_reviews (
    id, destination_id, user_id, rating, review_comment, reviewer_name, verified_label, real_location_note, is_gps_verified, created_at
) VALUES
    (
        'rev-harau-01',
        'dest-001',
        'usr-001',
        5,
        'Tebing granitnya luar biasa megah. Denah lokasinya sangat akurat menunjukkan posisi warung UMKM dan toilet bersih di dekat kolam.',
        'Hendri Saputra',
        'Terverifikasi • Kemarin',
        'GPS Terverifikasi • Kec. Harau, Lima Puluh Kota',
        FALSE,
        NOW() - INTERVAL '1 day'
    ),
    (
        'rev-harau-02',
        'dest-001',
        'usr-002',
        5,
        'Harga makanan di warung warga sangat terjangkau, ada galamai asli Harau. Parkir mobil Rp 5.000 diberi karcis resmi.',
        'Siti Aminah',
        'Terverifikasi • 3 hari lalu',
        'GPS Terverifikasi • Area Parkir Sarasah Bunta',
        FALSE,
        NOW() - INTERVAL '3 days'
    )
ON CONFLICT (id) DO UPDATE SET
    reviewer_name = EXCLUDED.reviewer_name,
    review_comment = EXCLUDED.review_comment,
    verified_label = EXCLUDED.verified_label;
