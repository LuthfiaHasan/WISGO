-- ============================================================================
-- MIGRATION 000016: Persistensi Data Profil Wisatawan & Flag Kelengkapan Profil
-- Tujuan:
--   Menyimpan full_name, origin, email, emergency_contact_name,
--   emergency_contact_phone, avatar_url, dan is_profile_complete pada tabel users
--   agar pengguna yang sudah melengkapi profil tidak diminta mengisi ulang saat
--   logout dan login kembali.
-- ============================================================================

BEGIN;

ALTER TABLE users
    ADD COLUMN IF NOT EXISTS origin VARCHAR(255) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS email VARCHAR(255) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS emergency_contact_name VARCHAR(150) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS emergency_contact_phone VARCHAR(50) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS avatar_url TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS is_profile_complete BOOLEAN NOT NULL DEFAULT FALSE;

-- Backfill pengguna eksisting yang sudah memiliki nama non-placeholder
UPDATE users
SET is_profile_complete = TRUE
WHERE is_profile_complete = FALSE
  AND TRIM(COALESCE(full_name, '')) <> ''
  AND LOWER(TRIM(full_name)) NOT IN (
      'wisatawan',
      'wisatawan wisgo',
      'wisatawan ranah minang',
      'vendor event ranah minang'
  );

COMMIT;
