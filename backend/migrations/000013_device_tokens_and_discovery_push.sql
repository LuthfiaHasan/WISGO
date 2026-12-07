-- ============================================================================
-- MIGRASI BE-2: DEVICE TOKENS (ANDROID FCM), DISCOVERY TIMESTAMP & RADIUS PUSH
-- File: backend/migrations/000013_device_tokens_and_discovery_push.sql
-- Catatan:
--   1. Idempoten penuh (aman dijalankan ulang pada schema fresh maupun existing).
--   2. Perangkat dengan GPS kosong atau (0,0) menyimpan last_lat/last_lng/geog = NULL
--      agar kueri PostGIS ST_DWithin tidak pernah mencocokkan Null Island (0,0).
-- ============================================================================

BEGIN;

CREATE EXTENSION IF NOT EXISTS postgis;

-- 1. Tabel device_tokens untuk registrasi token FCM Android (guest & user login)
CREATE TABLE IF NOT EXISTS device_tokens (
    id VARCHAR(64) PRIMARY KEY,
    device_id VARCHAR(128) NOT NULL UNIQUE,
    user_id VARCHAR(64) NULL REFERENCES users(id) ON DELETE SET NULL,
    fcm_token TEXT NOT NULL,
    platform VARCHAR(20) NOT NULL DEFAULT 'android',
    last_lat DOUBLE PRECISION NULL,
    last_lng DOUBLE PRECISION NULL,
    geog GEOGRAPHY(Point, 4326) NULL,
    notifications_enabled BOOLEAN NOT NULL DEFAULT TRUE,
    last_seen_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMPTZ NOT NULL DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_device_tokens_geog
    ON device_tokens USING GIST (geog);

CREATE INDEX IF NOT EXISTS idx_device_tokens_active_platform
    ON device_tokens (platform, notifications_enabled)
    WHERE notifications_enabled = TRUE;

-- 2. Tambah kolom audit verifikasi & pengiriman notifikasi pada tabel destinations
ALTER TABLE destinations
    ADD COLUMN IF NOT EXISTS verified_at TIMESTAMPTZ;

ALTER TABLE destinations
    ADD COLUMN IF NOT EXISTS notification_sent_at TIMESTAMPTZ;

UPDATE destinations
SET verified_at = LEAST(COALESCE(updated_at, created_at, NOW()), NOW() - INTERVAL '30 days'),
    notification_sent_at = COALESCE(notification_sent_at, NOW() - INTERVAL '30 days')
WHERE verification_status = 'verified'
  AND verified_at IS NULL;

-- 3. Perluas tabel notifikasi agar mendukung broadcast berbasis radius (user_id nullable)
ALTER TABLE notifikasi
    ALTER COLUMN user_id DROP NOT NULL;

ALTER TABLE notifikasi
    ADD COLUMN IF NOT EXISTS target_scope VARCHAR(30) NOT NULL DEFAULT 'user';

ALTER TABLE notifikasi
    ADD COLUMN IF NOT EXISTS target_lat DOUBLE PRECISION NULL;

ALTER TABLE notifikasi
    ADD COLUMN IF NOT EXISTS target_lng DOUBLE PRECISION NULL;

ALTER TABLE notifikasi
    ADD COLUMN IF NOT EXISTS radius_km DOUBLE PRECISION NULL;

COMMIT;
