-- ============================================================================
-- MIGRATION 000010: Transformasi Lapor Pungli & Fasilitas Rusak -> Lapor Kejahatan
-- Memodifikasi tabel pungli_reports secara idempoten via ALTER TABLE (tanpa
-- membuat tabel baru) untuk mendukung 6 kategori kejahatan wisata, 4 tingkat
-- urgensi (severity), bukti foto & video, anonimitas/kontak opsional,
-- eskalasi instansi (Polisi Pariwisata / Polres, Satpol PP, Pokdarwis),
-- dan pelacakan status laporan.
-- ============================================================================

ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS user_id VARCHAR(80) DEFAULT '';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS crime_category VARCHAR(60) NOT NULL DEFAULT 'kejahatan_lainnya';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS severity VARCHAR(20) NOT NULL DEFAULT 'sedang';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS is_anonymous BOOLEAN NOT NULL DEFAULT TRUE;
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS reporter_contact VARCHAR(80) DEFAULT '';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS incident_time TIMESTAMPTZ DEFAULT NOW();
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS location_detail TEXT DEFAULT '';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS loss_amount_idr NUMERIC(14,2) NOT NULL DEFAULT 0;
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS video_evidence TEXT DEFAULT '';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS assigned_authority VARCHAR(80) NOT NULL DEFAULT 'Polisi Pariwisata / Polres';
ALTER TABLE pungli_reports ADD COLUMN IF NOT EXISTS officer_notes TEXT DEFAULT '';

-- Perluas CHECK constraint status & kategori lama agar mendukung seluruh status & kategori Lapor Kejahatan
ALTER TABLE pungli_reports DROP CONSTRAINT IF EXISTS pungli_reports_status_check;
ALTER TABLE pungli_reports ADD CONSTRAINT pungli_reports_status_check
    CHECK (status IN ('Masuk', 'Diverifikasi', 'Diteruskan ke Polisi', 'Ditindaklanjuti', 'Selesai', 'Ditolak'));
ALTER TABLE pungli_reports DROP CONSTRAINT IF EXISTS pungli_reports_incident_category_check;

-- Backfill data lama (pungli / fasilitas rusak) ke klasifikasi Lapor Kejahatan secara rapi
UPDATE pungli_reports
SET
    crime_category = CASE
        WHEN LOWER(COALESCE(incident_category, '')) IN ('parkir_liar', 'tiket_di_atas_perda', 'paksaan_pemandu', 'pungli') THEN 'penipuan_pemerasan'
        WHEN LOWER(COALESCE(incident_category, '')) IN ('fasilitas_rusak', 'vandalisme') THEN 'perusakan_vandalisme'
        WHEN LOWER(COALESCE(crime_category, '')) IN ('', 'kejahatan_lainnya') AND LOWER(COALESCE(incident_category, '')) <> '' THEN LOWER(incident_category)
        ELSE crime_category
    END,
    loss_amount_idr = CASE
        WHEN COALESCE(loss_amount_idr, 0) = 0 AND COALESCE(charged_amount_idr, 0) > 0 THEN charged_amount_idr
        ELSE COALESCE(loss_amount_idr, 0)
    END,
    officer_notes = CASE
        WHEN COALESCE(officer_notes, '') = '' AND COALESCE(satgas_notes, '') <> '' THEN satgas_notes
        ELSE COALESCE(officer_notes, '')
    END,
    severity = CASE
        WHEN LOWER(COALESCE(severity, '')) IN ('rendah', 'sedang', 'tinggi', 'darurat') THEN LOWER(severity)
        ELSE 'sedang'
    END
WHERE TRUE;

CREATE INDEX IF NOT EXISTS idx_pungli_reports_crime_category_severity
    ON pungli_reports (crime_category, severity);

CREATE INDEX IF NOT EXISTS idx_pungli_reports_status_created
    ON pungli_reports (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_pungli_reports_ticket_code
    ON pungli_reports (ticket_code);

-- Seeder awal sampel Lapor Kejahatan Wisata di Supabase
INSERT INTO pungli_reports (
    id, ticket_code, destination_id, user_id, reporter_name, is_anonymous, reporter_contact,
    incident_category, crime_category, severity, incident_time, location_detail,
    charged_amount_idr, official_perda_price_idr, overcharge_amount_idr, loss_amount_idr,
    photo_evidence, video_evidence, upload_format, latitude, longitude,
    description, status, assigned_authority, satgas_notes, officer_notes, created_at, updated_at
)
VALUES
(
    'crime-001',
    'KJH-202612-0001',
    'dest-002',
    'usr-001',
    'Wisatawan Anonim',
    TRUE,
    '',
    'pencurian_copet',
    'pencurian_copet',
    'tinggi',
    NOW() - INTERVAL '3 hours',
    'Area tangga selatan Plaza Jam Gadang dekat keramaian pedagang suvenir',
    0,
    0,
    0,
    1850000,
    'https://cdn.rancak.in/evidence/crime-jamgadang-cctv.jpg',
    '',
    'url',
    -0.3052,
    100.3692,
    'Dompet dan ponsel wisatawan diduga dicopet saat antre berfoto di kerumunan sore hari.',
    'Diteruskan ke Polisi',
    'Polisi Pariwisata / Polres',
    'Laporan diteruskan ke Unit Polisi Pariwisata Polres Bukittinggi untuk pengecekan CCTV plaza.',
    'Laporan diteruskan ke Unit Polisi Pariwisata Polres Bukittinggi untuk pengecekan CCTV plaza.',
    NOW() - INTERVAL '3 hours',
    NOW() - INTERVAL '40 minutes'
),
(
    'crime-002',
    'KJH-202612-0002',
    'dest-003',
    'usr-001',
    'Rombongan Wisatawan Padang',
    FALSE,
    '0812-7500-xxxx',
    'penipuan_pemerasan',
    'penipuan_pemerasan',
    'sedang',
    NOW() - INTERVAL '1 hour',
    'Akses pintu selatan Pantai Air Manis dekat area parkir non-resmi',
    150000,
    10000,
    140000,
    150000,
    'https://cdn.rancak.in/evidence/crime-airmanis-pemerasan.jpg',
    '',
    'url',
    -0.9841,
    100.3612,
    'Oknum memaksa rombongan membayar uang keamanan Rp150.000 dengan nada mengintimidasi di luar pos resmi.',
    'Diverifikasi',
    'Satpol PP',
    'Tim patroli gabungan Satpol PP & Pokdarwis Pantai Air Manis sedang menuju titik koordinat.',
    'Tim patroli gabungan Satpol PP & Pokdarwis Pantai Air Manis sedang menuju titik koordinat.',
    NOW() - INTERVAL '1 hour',
    NOW() - INTERVAL '20 minutes'
)
ON CONFLICT (id) DO NOTHING;
