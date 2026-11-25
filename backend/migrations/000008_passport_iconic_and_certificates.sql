-- ============================================================================
-- MIGRASI BE-2: PASPOR DIGITAL 10 DESTINASI IKONIK (ADMIN-READY) & SERTIFIKAT GUBERNUR
-- File: backend/migrations/000008_passport_iconic_and_certificates.sql
-- Catatan:
--   1. Tidak mengubah struktur tabel induk `destinations` milik BE-1 (Zero Merge Conflict).
--   2. `passport_iconic_spots` menyimpan daftar 10 destinasi ikonik pilihan Admin Dispar
--      yang berelasi FK ke `destinations(id)` dan menjadi acuan stempel `stemp_visit`.
--   3. `governor_certificates` menyimpan Sertifikat Digital Gubernur secara persisten.
-- ============================================================================

BEGIN;

CREATE TABLE IF NOT EXISTS passport_iconic_spots (
    destination_id VARCHAR(64) PRIMARY KEY REFERENCES destinations(id) ON DELETE CASCADE,
    badge_name VARCHAR(120) NOT NULL,
    sort_order INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    updated_by VARCHAR(64) NOT NULL DEFAULT 'admin',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_passport_iconic_spots_active
    ON passport_iconic_spots (is_active, sort_order);

-- Seed awal 10 destinasi ikonik resmi dari tabel destinations (hanya bila ID ada di destinations)
INSERT INTO passport_iconic_spots (destination_id, badge_name, sort_order, is_active, updated_by)
SELECT v.destination_id, v.badge_name, v.sort_order, TRUE, 'system_seed'
FROM (
    VALUES
        ('dest-001', 'Lencana Geopark Lembah Harau', 1),
        ('dest-002', 'Lencana Penjaga Waktu Minang', 2),
        ('dest-003', 'Lencana Pusaka Pagaruyung', 3),
        ('dest-005', 'Lencana Raja Ampat Ranah Minang', 4),
        ('dest-006', 'Lencana Ikon Kelok Sembilan', 5),
        ('dest-007', 'Lencana Panorama Danau Maninjau', 6),
        ('dest-009', 'Lencana Legenda Pantai Air Manis', 7),
        ('dest-013', 'Lencana Nagari Tuo Pariangan', 8),
        ('dest-018', 'Lencana Danau Singkarak', 9),
        ('dest-019', 'Lencana Pesona Lembah Anai', 10)
) AS v(destination_id, badge_name, sort_order)
INNER JOIN destinations d ON d.id = v.destination_id
ON CONFLICT (destination_id) DO NOTHING;

CREATE TABLE IF NOT EXISTS governor_certificates (
    user_id VARCHAR(64) PRIMARY KEY REFERENCES users(id) ON DELETE CASCADE,
    certificate_id VARCHAR(64) NOT NULL UNIQUE,
    recipient_name VARCHAR(160) NOT NULL,
    total_spots_visited INT NOT NULL DEFAULT 10,
    signatory_title VARCHAR(200) NOT NULL,
    signatory_name VARCHAR(200) NOT NULL,
    verification_url TEXT NOT NULL,
    qr_code_url TEXT NOT NULL,
    pdf_download_url TEXT NOT NULL,
    issued_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

COMMIT;
