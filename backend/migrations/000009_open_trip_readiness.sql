CREATE TABLE IF NOT EXISTS open_trip_readiness_items (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    sort_order INT NOT NULL DEFAULT 0,
    title VARCHAR(200) NOT NULL,
    description TEXT DEFAULT '',
    category VARCHAR(60) NOT NULL DEFAULT 'Logistik',
    is_done BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_open_trip_readiness_trip_order
    ON open_trip_readiness_items (trip_id, sort_order);
