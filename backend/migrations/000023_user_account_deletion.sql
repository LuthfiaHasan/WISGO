-- ============================================================================
-- MIGRATION 000023: Soft-Delete + Grace Period 7 Hari & Anonimisasi Akun User
-- ============================================================================
-- Menambahkan kolom jadwal penghapusan (masa tenggang 7 hari) dan timestamp
-- finalisasi penghapusan (soft-delete + PII scrubbing) pada tabel `users`
-- agar selaras dengan UI Hapus Akun Flutter, aman terhadap FK ON DELETE RESTRICT
-- (`new_tour`, `challenges`), serta menjaga integritas ledger Escrow Open Trip.
-- ============================================================================

ALTER TABLE IF EXISTS users
    ADD COLUMN IF NOT EXISTS deletion_scheduled_at TIMESTAMPTZ NULL,
    ADD COLUMN IF NOT EXISTS deleted_at TIMESTAMPTZ NULL;

CREATE INDEX IF NOT EXISTS idx_users_deletion_scheduled
    ON users (deletion_scheduled_at)
    WHERE deletion_scheduled_at IS NOT NULL AND deleted_at IS NULL;
