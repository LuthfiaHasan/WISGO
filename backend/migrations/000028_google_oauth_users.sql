-- ============================================================================
-- MIGRASI 000028: DUKUNGAN LOGIN GOOGLE (OAUTH 2.0 / OIDC) PADA TABEL USERS
-- ============================================================================
-- 1. Tambah kolom permanen google_sub (Google OIDC Subject ID) untuk resolusi akun stabil.
-- 2. Ganti UNIQUE penuh pada phone_number menjadi partial unique index agar
--    multi-user Google yang belum mengisi nomor WhatsApp (phone_number = '') tidak bentrok.

ALTER TABLE IF EXISTS users
    ADD COLUMN IF NOT EXISTS google_sub VARCHAR(128) NOT NULL DEFAULT '';

ALTER TABLE IF EXISTS users
    DROP CONSTRAINT IF EXISTS users_phone_number_key;

DROP INDEX IF EXISTS users_phone_number_key;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_phone_unique_nonempty
    ON users (phone_number)
    WHERE TRIM(COALESCE(phone_number, '')) <> '' AND deleted_at IS NULL;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_google_sub_unique
    ON users (google_sub)
    WHERE TRIM(COALESCE(google_sub, '')) <> '' AND deleted_at IS NULL;
