-- ============================================================================
-- MIGRATION 000007: Tabel Laporan Kedatangan Host & Pencairan Escrow 100%
-- Domain: BE-2 Komunitas (open_trip_arrival_reports)
-- ============================================================================

CREATE TABLE IF NOT EXISTS open_trip_arrival_reports (
    trip_id VARCHAR(100) PRIMARY KEY REFERENCES open_trips(id) ON DELETE CASCADE,
    host_user_id VARCHAR(100) NOT NULL,
    latitude DOUBLE PRECISION NOT NULL,
    longitude DOUBLE PRECISION NOT NULL,
    distance_meters DOUBLE PRECISION NOT NULL DEFAULT 0,
    notes TEXT NOT NULL DEFAULT '',
    photo_url TEXT DEFAULT '',
    status VARCHAR(40) NOT NULL DEFAULT 'PENDING_PARTICIPANT_CONFIRM',
    confirmed_by_user_id VARCHAR(100) DEFAULT '',
    confirmed_by_name VARCHAR(150) DEFAULT '',
    released_amount DOUBLE PRECISION NOT NULL DEFAULT 0,
    released_count INT NOT NULL DEFAULT 0,
    reported_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    confirmed_at TIMESTAMP
);
