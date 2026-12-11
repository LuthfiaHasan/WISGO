-- ============================================================================
-- MIGRATION 000025: Tabel Ulasan & Rating Penyelenggara Open Trip
-- ============================================================================
-- Menyimpan rating (1..5) & ulasan nyata peserta terhadap Host Open Trip
-- setelah trip selesai (pembayaran Escrow berstatus RELEASED).
-- 1 peserta hanya boleh mengulas 1 kali per trip (UNIQUE trip_id, reviewer_user_id).
-- ============================================================================

CREATE TABLE IF NOT EXISTS open_trip_organizer_reviews (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    organizer_user_id VARCHAR(100) NOT NULL,
    reviewer_user_id VARCHAR(100) NOT NULL,
    reviewer_name VARCHAR(150) NOT NULL DEFAULT '',
    rating INT NOT NULL CHECK (rating BETWEEN 1 AND 5),
    comment TEXT NOT NULL DEFAULT '',
    tags JSONB NOT NULL DEFAULT '[]'::jsonb,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    UNIQUE (trip_id, reviewer_user_id)
);

CREATE INDEX IF NOT EXISTS idx_open_trip_org_reviews_organizer
    ON open_trip_organizer_reviews (organizer_user_id, created_at DESC);

CREATE INDEX IF NOT EXISTS idx_open_trip_org_reviews_reviewer
    ON open_trip_organizer_reviews (reviewer_user_id);
