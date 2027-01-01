-- ============================================================================
-- MIGRASI 000031: HAPUS PERMANEN DATA SEEDER DESTINASI BAWAAN (dest-001..dest-022)
-- ============================================================================
-- Menghapus 22 destinasi seeder bawaan dari Seed20DestinationsSumbar() beserta
-- relasi turunannya (ON DELETE CASCADE) agar katalog dan daftar Check-In hanya
-- menampilkan destinasi nyata dari input Admin atau kurasi usulan wisatawan.
-- Sekaligus menonaktifkan tantangan seeder lama yang seluruh targetnya ikut
-- terhapus agar tidak menyisakan challenge aktif tanpa destinasi target.

BEGIN;

DO $$
BEGIN
    IF to_regclass('public.destinations') IS NOT NULL THEN
        DELETE FROM destinations
        WHERE id IN (
            'dest-001', 'dest-002', 'dest-003', 'dest-004', 'dest-005',
            'dest-006', 'dest-007', 'dest-008', 'dest-009', 'dest-010',
            'dest-011', 'dest-012', 'dest-013', 'dest-014', 'dest-015',
            'dest-016', 'dest-017', 'dest-018', 'dest-019', 'dest-020',
            'dest-021', 'dest-022'
        );
    END IF;

    IF to_regclass('public.challenges') IS NOT NULL
       AND to_regclass('public.challenge_destinations') IS NOT NULL THEN
        UPDATE challenges c
        SET is_active = FALSE
        WHERE c.id IN ('chl-10-destinasi', 'chl-rute-geotourist', 'chl-luhak-nan-tuo')
          AND NOT EXISTS (
              SELECT 1 FROM challenge_destinations cd WHERE cd.challenge_id = c.id
          );
    END IF;
END $$;

COMMIT;
