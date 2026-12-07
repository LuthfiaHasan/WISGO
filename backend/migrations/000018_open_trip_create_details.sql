-- ============================================================================
-- MIGRASI 000018: Detail Lengkap Create Open Trip + Tabel KYC Penyelenggara
-- Domain: BE-2 (Community / Open Trip)
-- ============================================================================

-- 1. Perluasan kolom detail perjalanan, titik kumpul Maps, fasilitas, SOP,
--    moderasi admin, dan profil publik penyelenggara pada tabel open_trips.
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_name VARCHAR(200) NOT NULL DEFAULT '';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_address TEXT NOT NULL DEFAULT '';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_lat DOUBLE PRECISION NOT NULL DEFAULT 0;
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS meeting_point_lng DOUBLE PRECISION NOT NULL DEFAULT 0;
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS google_maps_url TEXT NOT NULL DEFAULT '';

ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS duration VARCHAR(80) NOT NULL DEFAULT '1 Hari (Day Trip)';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS difficulty_level VARCHAR(20) NOT NULL DEFAULT 'Medium';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS cover_url TEXT NOT NULL DEFAULT '';

ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS includes JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS excludes JSONB NOT NULL DEFAULT '[]'::jsonb;
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS offline_rules JSONB NOT NULL DEFAULT '[]'::jsonb;

-- Default APPROVED untuk baris historis agar feed publik lama tetap tampil;
-- trip baru dari POST /api/v1/community/shared-trips diset eksplisit 'PENDING_ADMIN'.
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS verification_status VARCHAR(30) NOT NULL DEFAULT 'APPROVED';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS admin_rejection_reason TEXT NOT NULL DEFAULT '';

ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS host_name VARCHAR(150) NOT NULL DEFAULT '';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS host_social_media VARCHAR(120) NOT NULL DEFAULT '';
ALTER TABLE open_trips ADD COLUMN IF NOT EXISTS host_experience TEXT NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_open_trips_verification_status
    ON open_trips (verification_status, departure_date);

-- 2. Tabel terpisah khusus dokumen KYC Penyelenggara (PII sensitif: KTP & Lisensi).
--    Terisolasi dari query publik open_trips dan hanya diakses endpoint Admin RBAC.
CREATE TABLE IF NOT EXISTS open_trip_organizer_kyc (
    user_id VARCHAR(100) PRIMARY KEY,
    full_name VARCHAR(150) NOT NULL DEFAULT '',
    phone_wa VARCHAR(30) NOT NULL DEFAULT '',
    social_media VARCHAR(120) NOT NULL DEFAULT '',
    experience_years TEXT NOT NULL DEFAULT '',
    license_number VARCHAR(120) NOT NULL DEFAULT '',
    ktp_photo_url TEXT NOT NULL DEFAULT '',
    license_photo_url TEXT NOT NULL DEFAULT '',
    kyc_status VARCHAR(30) NOT NULL DEFAULT 'PENDING_ADMIN',
    rejection_reason TEXT NOT NULL DEFAULT '',
    verified_by VARCHAR(100) NOT NULL DEFAULT '',
    verified_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_open_trip_organizer_kyc_status
    ON open_trip_organizer_kyc (kyc_status, updated_at DESC);

-- 3. Penguncian RLS Supabase untuk tabel baru (konsisten dengan 000016_lockdown_supabase_rls.sql)
ALTER TABLE open_trip_organizer_kyc ENABLE ROW LEVEL SECURITY;
REVOKE ALL ON TABLE open_trip_organizer_kyc FROM anon, authenticated;
