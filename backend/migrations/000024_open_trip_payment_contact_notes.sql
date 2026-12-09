-- ============================================================================
-- MIGRATION 000024: Open Trip Payment & Participant Contact / Special Notes
-- Domain: BE-2 Komunitas (open_trip_payments, open_trip_participants)
-- ============================================================================

ALTER TABLE open_trip_payments
    ADD COLUMN IF NOT EXISTS emergency_contact VARCHAR(120) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS special_notes TEXT NOT NULL DEFAULT '';

ALTER TABLE open_trip_payments
    ALTER COLUMN emergency_contact TYPE VARCHAR(120);

ALTER TABLE open_trip_participants
    ADD COLUMN IF NOT EXISTS emergency_contact VARCHAR(120) NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS special_notes TEXT NOT NULL DEFAULT '';

ALTER TABLE open_trip_participants
    ALTER COLUMN emergency_contact TYPE VARCHAR(120);
