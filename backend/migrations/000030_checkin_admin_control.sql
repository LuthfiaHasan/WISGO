-- ============================================================================
-- MIGRASI 000030: KONTROL PENUH ADMIN UNTUK CHECK-IN DESTINASI (OPT-IN, RADIUS, XP)
-- ============================================================================
-- 1. Tambah kolom checkin_enabled (default FALSE / opt-in oleh Admin),
--    checkin_radius_m (50..2000 meter, default 200), dan checkin_points (> 0, default 50)
--    pada tabel destinations agar pengaturan di Web Admin tersimpan dan terpakai
--    langsung oleh validasi Check-In GPS backend.
-- 2. Destinasi yang sudah aktif pada passport_iconic_spots otomatis diset
--    checkin_enabled = TRUE dan disinkronkan checkin_points-nya agar zero regresi.

BEGIN;

ALTER TABLE IF EXISTS destinations
    ADD COLUMN IF NOT EXISTS checkin_enabled BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE IF EXISTS destinations
    ADD COLUMN IF NOT EXISTS checkin_radius_m INT NOT NULL DEFAULT 200;

ALTER TABLE IF EXISTS destinations
    ADD COLUMN IF NOT EXISTS checkin_points INT NOT NULL DEFAULT 50;

DO $$
BEGIN
    IF to_regclass('public.destinations') IS NOT NULL THEN
        UPDATE destinations
        SET checkin_radius_m = 200
        WHERE checkin_radius_m IS NULL OR checkin_radius_m < 50 OR checkin_radius_m > 2000;

        UPDATE destinations
        SET checkin_points = 50
        WHERE checkin_points IS NULL OR checkin_points <= 0;

        IF to_regclass('public.passport_iconic_spots') IS NOT NULL THEN
            UPDATE destinations d
            SET checkin_enabled = TRUE,
                checkin_points = CASE
                    WHEN COALESCE(p.xp_reward, 0) > 0 THEN p.xp_reward
                    ELSE d.checkin_points
                END
            FROM passport_iconic_spots p
            WHERE p.destination_id = d.id
              AND p.is_active = TRUE;
        END IF;

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_destinations_checkin_radius_range'
              AND conrelid = 'destinations'::regclass
        ) THEN
            ALTER TABLE destinations
                ADD CONSTRAINT chk_destinations_checkin_radius_range
                CHECK (checkin_radius_m BETWEEN 50 AND 2000);
        END IF;

        IF NOT EXISTS (
            SELECT 1 FROM pg_constraint
            WHERE conname = 'chk_destinations_checkin_points_positive'
              AND conrelid = 'destinations'::regclass
        ) THEN
            ALTER TABLE destinations
                ADD CONSTRAINT chk_destinations_checkin_points_positive
                CHECK (checkin_points > 0);
        END IF;
    END IF;
END $$;

COMMIT;
