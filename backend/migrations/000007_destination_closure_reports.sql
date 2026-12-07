-- ============================================================================
-- MIGRASI 000007: TABEL destination_closure_reports
-- Sistem Pelaporan & Penutupan Lokasi Wisata yang Sudah Hilang / Tertutup Bencana
-- (Misal: Tertutup Galodo, Hilang karena Banjir, Longsor, atau Tutup Permanen)
-- Relasi: destinations.id < destination_closure_reports.destination_id
--         users.id < destination_closure_reports.user_id
--         destination_closure_reports.id < notifikasi.reference_id
-- ============================================================================

ALTER TABLE destinations ADD COLUMN IF NOT EXISTS closure_reason VARCHAR(100) DEFAULT '';
ALTER TABLE destinations ADD COLUMN IF NOT EXISTS closed_at TIMESTAMPTZ;

CREATE TABLE IF NOT EXISTS destination_closure_reports (
    id VARCHAR(100) PRIMARY KEY NOT NULL,
    destination_id VARCHAR(100) NOT NULL,
    destination_name VARCHAR(200) NOT NULL,
    city_regency VARCHAR(100) NOT NULL,
    user_id VARCHAR(100) NOT NULL DEFAULT 'usr-001',
    reporter_name VARCHAR(150) NOT NULL,
    reporter_phone VARCHAR(50) NOT NULL DEFAULT '',
    closure_reason VARCHAR(50) NOT NULL DEFAULT 'GALODO',
    description TEXT NOT NULL,
    photo_evidence_url TEXT NOT NULL DEFAULT '',
    latitude DOUBLE PRECISION NOT NULL DEFAULT 0,
    longitude DOUBLE PRECISION NOT NULL DEFAULT 0,
    is_permanent BOOLEAN NOT NULL DEFAULT TRUE,
    status VARCHAR(30) NOT NULL DEFAULT 'PENDING_REVIEW',
    admin_notes TEXT NOT NULL DEFAULT '',
    reviewed_by VARCHAR(100) NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    reviewed_at TIMESTAMPTZ
);

ALTER TABLE destination_closure_reports ADD COLUMN IF NOT EXISTS video_evidence_url TEXT NOT NULL DEFAULT '';
ALTER TABLE destination_closure_reports ADD COLUMN IF NOT EXISTS incident_date VARCHAR(40) NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_dest_closure_reports_status
    ON destination_closure_reports (status, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_dest_closure_reports_dest_id
    ON destination_closure_reports (destination_id);

-- ============================================================================
-- SEEDER AWAL LAPORAN PENUTUPAN LOKASI WISATA (GALODO & BANJIR)
-- ============================================================================
INSERT INTO destination_closure_reports (
    id, destination_id, destination_name, city_regency, user_id, reporter_name, reporter_phone,
    closure_reason, description, photo_evidence_url, latitude, longitude, is_permanent, status, admin_notes, created_at
) VALUES
    (
        'cr-001',
        'dest-015',
        'Air Terjun Lembah Anai',
        'Kab. Tanah Datar',
        'usr-tourist-01',
        'Doni Pratama',
        '6281234567890',
        'GALODO',
        'Kolam pemandian dan jembatan akses air terjun sudah tertutup material batu besar akibat banjir bandang (galodo) lahar dingin Marapi. Lokasi wisata belum bisa dikunjungi.',
        'https://images.unsplash.com/photo-1547683905-f686c993aae5?auto=format&fit=crop&w=900&q=80',
        -0.4833,
        100.3389,
        FALSE,
        'PENDING_REVIEW',
        'Menunggu verifikasi lapangan Tim TRC BPBD & Dispar Sumbar.',
        NOW() - INTERVAL '4 hours'
    ),
    (
        'cr-002',
        'dest-018',
        'Taman Tepi Sungai Batang Arau',
        'Kota Padang',
        'usr-tourist-02',
        'Siti Rahma',
        '6281398765432',
        'BANJIR',
        'Area dek taman kayu di tepi sungai sudah hilang terbawa arus banjir besar minggu lalu, sehingga lokasi taman ini sudah tidak ada lagi di lapangan.',
        'https://images.unsplash.com/photo-1469854523086-cc02fe5d8800?auto=format&fit=crop&w=900&q=80',
        -0.9642,
        100.3591,
        TRUE,
        'PENDING_REVIEW',
        'Menunggu pengecekan Pokdarwis Kota Tua Padang.',
        NOW() - INTERVAL '2 hours'
    )
ON CONFLICT (id) DO NOTHING;
