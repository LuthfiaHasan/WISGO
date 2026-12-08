-- =============================================================================
-- Migration 000022: Kolom quota_max pada open_trips untuk Akurasi Kuota Peserta
-- Memisahkan kapasitas awal (quota_max) dari sisa kursi (available_seats)
-- agar UI selalu menampilkan "<terisi> / <kuota_awal>" secara akurat lintas refresh.
-- =============================================================================

ALTER TABLE IF EXISTS open_trips
    ADD COLUMN IF NOT EXISTS quota_max INTEGER NOT NULL DEFAULT 0;

-- Backfill baris lama: quota_max = sisa kursi + total kursi yang sudah terkunci/cair di open_trip_payments
UPDATE open_trips ot
SET quota_max = GREATEST(
    ot.available_seats + COALESCE((
        SELECT SUM(p.seats)
        FROM open_trip_payments p
        WHERE p.trip_id = ot.id
          AND p.status IN ('ESCROW_LOCKED', 'RELEASED')
    ), 0),
    ot.available_seats
)
WHERE ot.quota_max <= 0;
