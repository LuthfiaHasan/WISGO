-- ============================================================================
-- MIGRATION 000011: Penyelarasan Tabel destination_reviews & Vote Helpful
-- Domain: BE-2 Ulasan Destinasi & Kondisi Nyata Lapangan (Selaras Web Admin FS-1)
-- ============================================================================

-- 1. Tambah kolom pendukung kontrak Web Admin & Kondisi Lapangan (aman/idempoten)
ALTER TABLE destination_reviews
    ADD COLUMN IF NOT EXISTS author_badge VARCHAR(100) NOT NULL DEFAULT 'Wisatawan WISGO';

ALTER TABLE destination_reviews
    ADD COLUMN IF NOT EXISTS tags JSONB NOT NULL DEFAULT '[]'::jsonb;

ALTER TABLE destination_reviews
    ADD COLUMN IF NOT EXISTS helpful_count INT NOT NULL DEFAULT 0;

ALTER TABLE destination_reviews
    ADD COLUMN IF NOT EXISTS is_important BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE destination_reviews
    ADD COLUMN IF NOT EXISTS is_hidden BOOLEAN NOT NULL DEFAULT FALSE;

ALTER TABLE destination_reviews
    ADD COLUMN IF NOT EXISTS admin_moderation_reason TEXT NOT NULL DEFAULT '';

CREATE INDEX IF NOT EXISTS idx_destination_reviews_public
    ON destination_reviews (destination_id, is_hidden, is_important DESC, created_at DESC);

-- 2. Tabel Vote "Terbantu" Anti-Spam (1 user = 1 toggle vote per ulasan)
CREATE TABLE IF NOT EXISTS destination_review_helpfuls (
    review_id VARCHAR(64) NOT NULL REFERENCES destination_reviews(id) ON DELETE CASCADE,
    user_id VARCHAR(64) NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (review_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_review_helpfuls_user
    ON destination_review_helpfuls (user_id);
