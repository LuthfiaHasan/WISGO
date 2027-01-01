-- ============================================================================
-- MIGRASI 000029: XP DINAMIS PER DESTINASI IKONIK & SNAPSHOT XP CHECK-IN
-- ============================================================================
-- 1. Tambah kolom xp_reward pada passport_iconic_spots (default 50, wajib > 0)
--    agar tiap titik ikonik dapat diberi bobot XP berbeda oleh Admin Dispar.
-- 2. Tambah kolom xp_earned pada stemp_visit sebagai snapshot XP saat check-in
--    pertama, sehingga perubahan xp_reward oleh admin tidak mengubah XP historis
--    pengguna. Baris lama tanpa xp_earned di-backfill ke 50 tanpa menghapus data.

BEGIN;

ALTER TABLE IF EXISTS passport_iconic_spots
    ADD COLUMN IF NOT EXISTS xp_reward INT NOT NULL DEFAULT 50;

DO $$
BEGIN
    IF to_regclass('public.passport_iconic_spots') IS NOT NULL THEN
        UPDATE passport_iconic_spots
        SET xp_reward = 50
        WHERE xp_reward IS NULL OR xp_reward <= 0;

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_passport_iconic_spots_xp_reward_positive'
              AND conrelid = 'passport_iconic_spots'::regclass
        ) THEN
            ALTER TABLE passport_iconic_spots
                ADD CONSTRAINT chk_passport_iconic_spots_xp_reward_positive
                CHECK (xp_reward > 0);
        END IF;
    END IF;
END $$;

ALTER TABLE IF EXISTS stemp_visit
    ADD COLUMN IF NOT EXISTS xp_earned INT NOT NULL DEFAULT 50;

DO $$
BEGIN
    IF to_regclass('public.stemp_visit') IS NOT NULL THEN
        UPDATE stemp_visit
        SET xp_earned = 50
        WHERE xp_earned IS NULL OR xp_earned <= 0;

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_stemp_visit_xp_earned_positive'
              AND conrelid = 'stemp_visit'::regclass
        ) THEN
            ALTER TABLE stemp_visit
                ADD CONSTRAINT chk_stemp_visit_xp_earned_positive
                CHECK (xp_earned > 0);
        END IF;
    END IF;
END $$;

COMMIT;
