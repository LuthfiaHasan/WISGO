-- ============================================================================
-- MIGRATION 000032: Tabel Komentar Balasan Ulasan Destinasi (review_comments)
-- Domain: BE-2 Modul Reviews
-- ============================================================================

CREATE TABLE IF NOT EXISTS review_comments (
    id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
    review_id VARCHAR(64) NOT NULL REFERENCES destination_reviews(id) ON DELETE CASCADE,
    user_id VARCHAR(64) NOT NULL,
    user_name VARCHAR(120) NOT NULL,
    user_role VARCHAR(32) NOT NULL DEFAULT 'tourist',
    content TEXT NOT NULL,
    status VARCHAR(20) NOT NULL DEFAULT 'published',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_review_comments_review_created
    ON review_comments (review_id, created_at DESC);
