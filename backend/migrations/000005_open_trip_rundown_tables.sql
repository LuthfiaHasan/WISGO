-- ============================================================================
-- MIGRATION 000005: Tabel Relasional Rundown Host-Only & Usulan Peserta Open Trip
-- Domain: BE-2 Komunitas (open_trip_participants, open_trip_rundowns, open_trip_rundown_proposals)
-- ============================================================================

-- 1. Tabel Peserta Terdaftar Open Trip
CREATE TABLE IF NOT EXISTS open_trip_participants (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    user_id VARCHAR(100) NOT NULL,
    full_name VARCHAR(150) DEFAULT '',
    phone_number VARCHAR(30) DEFAULT '',
    joined_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    UNIQUE(trip_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_open_trip_participants_trip_id
    ON open_trip_participants (trip_id);

-- 2. Tabel Rundown Resmi Open Trip (Hanya Host yang boleh mengubah)
CREATE TABLE IF NOT EXISTS open_trip_rundowns (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    sort_order INT NOT NULL DEFAULT 0,
    time_slot VARCHAR(50) NOT NULL,
    activity TEXT NOT NULL,
    location VARCHAR(255) DEFAULT '',
    notes TEXT DEFAULT '',
    status VARCHAR(50) DEFAULT 'Akan Datang',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_open_trip_rundowns_trip_order
    ON open_trip_rundowns (trip_id, sort_order);

-- 3. Tabel Usulan Rundown dari Peserta Terdaftar (Menunggu Review Host)
CREATE TABLE IF NOT EXISTS open_trip_rundown_proposals (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    proposer_id VARCHAR(100) NOT NULL,
    proposer_name VARCHAR(150) DEFAULT '',
    time_slot VARCHAR(50) NOT NULL,
    activity TEXT NOT NULL,
    location VARCHAR(255) DEFAULT '',
    notes TEXT DEFAULT '',
    status VARCHAR(30) DEFAULT 'PENDING',
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    reviewed_at TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_open_trip_rundown_proposals_trip_id
    ON open_trip_rundown_proposals (trip_id);
