ALTER TABLE IF EXISTS destinations
    ADD COLUMN IF NOT EXISTS admin_notes TEXT NOT NULL DEFAULT '';
ALTER TABLE IF EXISTS destinations
    ADD COLUMN IF NOT EXISTS submitted_by_user_id VARCHAR(64) NULL;
ALTER TABLE IF EXISTS destinations
    ADD COLUMN IF NOT EXISTS contributor_name VARCHAR(255) NOT NULL DEFAULT '';
CREATE INDEX IF NOT EXISTS idx_destinations_submitted_by_user
    ON destinations (submitted_by_user_id, created_at DESC)
    WHERE submitted_by_user_id IS NOT NULL AND submitted_by_user_id <> '';
