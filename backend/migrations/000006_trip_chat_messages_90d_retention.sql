-- ============================================================================
-- MIGRASI 000006: TABEL trip_chat_messages DENGAN AUTO-DELETE 90 HARI (TTL)
-- Relasi: open_trips.id < trip_chat_messages.trip_id
--         users.id < trip_chat_messages.user_id
--         trip_chat_messages.id < notifikasi.reference_id
-- ============================================================================

CREATE TABLE IF NOT EXISTS trip_chat_messages (
    id VARCHAR(100) PRIMARY KEY NOT NULL,
    trip_id VARCHAR(100) NOT NULL,
    user_id VARCHAR(100) NOT NULL,
    sender_name VARCHAR(150) NOT NULL,
    sender_role VARCHAR(50) NOT NULL DEFAULT 'Peserta',
    message TEXT NOT NULL,
    is_pinned_notice BOOLEAN NOT NULL DEFAULT FALSE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    expires_at TIMESTAMPTZ NOT NULL DEFAULT (NOW() + INTERVAL '90 days')
);

CREATE INDEX IF NOT EXISTS idx_trip_chat_messages_trip_created
    ON trip_chat_messages (trip_id, created_at ASC);

CREATE INDEX IF NOT EXISTS idx_trip_chat_messages_expires_at
    ON trip_chat_messages (expires_at);

-- ============================================================================
-- TABEL PENDUKUNG VALIDASI AKSES CHAT: open_trip_participants & open_trip_payments
-- Hanya peserta yang sudah Terdaftar & Lunas (PAID) atau Host yang bisa akses Chat
-- ============================================================================
CREATE TABLE IF NOT EXISTS open_trip_participants (
    id VARCHAR(100) PRIMARY KEY NOT NULL,
    trip_id VARCHAR(100) NOT NULL,
    user_id VARCHAR(100) NOT NULL,
    full_name VARCHAR(150) NOT NULL DEFAULT 'Peserta Trip Go',
    phone_number VARCHAR(50) NOT NULL DEFAULT '',
    payment_status VARCHAR(30) NOT NULL DEFAULT 'PAID',
    joined_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE TABLE IF NOT EXISTS open_trip_payments (
    id VARCHAR(100) PRIMARY KEY NOT NULL,
    booking_code VARCHAR(100) NOT NULL,
    trip_id VARCHAR(100) NOT NULL,
    user_id VARCHAR(100) NOT NULL,
    full_name VARCHAR(150) NOT NULL DEFAULT 'Peserta Trip Go',
    participant_count INT NOT NULL DEFAULT 1,
    payment_method VARCHAR(50) NOT NULL DEFAULT 'QRIS',
    total_amount NUMERIC(14, 2) NOT NULL DEFAULT 0,
    payment_status VARCHAR(30) NOT NULL DEFAULT 'PAID',
    paid_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO open_trip_payments (
    id, booking_code, trip_id, user_id, full_name, participant_count, payment_method, total_amount, payment_status, paid_at
) VALUES
    ('pay-st1-01', 'TRIP-HARAU-001', 'st1', 'usr-tourist-01', 'Doni Pratama', 1, 'QRIS', 135000, 'PAID', NOW() - INTERVAL '4 hours'),
    ('pay-st1-02', 'TRIP-HARAU-002', 'st1', 'usr-tourist-02', 'Siti Rahma', 1, 'WISGO_PAY', 135000, 'PAID', NOW() - INTERVAL '3 hours')
ON CONFLICT (id) DO NOTHING;

-- ============================================================================
-- FUNGSI & TRIGGER POSTGRESQL: AUTO-DELETE PESAN CHAT > 90 HARI
-- Otomatis menghapus seluruh baris trip_chat_messages yang berumur > 90 hari
-- (created_at < NOW() - INTERVAL '90 days' ATAU expires_at <= NOW())
-- ============================================================================
CREATE OR REPLACE FUNCTION fn_auto_delete_expired_trip_chats_90d()
RETURNS TRIGGER AS $$
BEGIN
    DELETE FROM trip_chat_messages
    WHERE created_at < (NOW() - INTERVAL '90 days')
       OR expires_at <= NOW();

    DELETE FROM notifikasi
    WHERE notification_type IN ('trip_chat', 'trip_chat_pinned')
      AND created_at < (NOW() - INTERVAL '90 days');
    RETURN NEW;
END;
$$ LANGUAGE plpgsql;

DROP TRIGGER IF EXISTS trg_auto_delete_trip_chats_90d ON trip_chat_messages;

CREATE TRIGGER trg_auto_delete_trip_chats_90d
    AFTER INSERT OR UPDATE ON trip_chat_messages
    FOR EACH STATEMENT
    EXECUTE FUNCTION fn_auto_delete_expired_trip_chats_90d();

-- ============================================================================
-- SEEDER AWAL GRUP CHAT TRIP GO (Sinkron Layar Mobile & Web Admin)
-- ============================================================================
INSERT INTO trip_chat_messages (
    id, trip_id, user_id, sender_name, sender_role, message, is_pinned_notice, created_at, expires_at
) VALUES
    (
        'chat-trp001-01',
        'trp-001',
        'usr-partner-02',
        'Rahmat Hidayat (Host)',
        'Host',
        'PENGUMUMAN PENTING: Mohon seluruh peserta tiba di Rest Area Simpang Harau maksimal pukul 06.15 WIB. Pastikan baterai ponsel terisi penuh untuk scan tiket masuk!',
        TRUE,
        NOW() - INTERVAL '12 hours',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-trp001-02',
        'trp-001',
        'usr-partner-02',
        'Rahmat Hidayat (Host)',
        'Host',
        'Selamat datang teman-teman di grup trip Harau! Cuaca diprakirakan cerah berawan.',
        FALSE,
        NOW() - INTERVAL '3 hours',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-trp001-03',
        'trp-001',
        'usr-tourist-02',
        'Siti Rahma',
        'Peserta',
        'Halo Pak Rahmat dan semuanya! Katering nasi kapau untuk siang besok sudah aman dikonfirmasi.',
        FALSE,
        NOW() - INTERVAL '2 hours',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-trp001-04',
        'trp-001',
        'usr-tourist-01',
        'Doni Pratama',
        'Peserta',
        'Kamera dan drone sudah selesai dites, memori 128GB siap mengabadikan tebing Harau!',
        FALSE,
        NOW() - INTERVAL '1 hour',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-st1-01',
        'st1',
        'usr-partner-02',
        'Rahmat Hidayat (Host)',
        'Host',
        'PENGUMUMAN PENTING: Mohon seluruh peserta tiba di Rest Area Simpang Harau maksimal pukul 06.15 WIB. Pastikan baterai ponsel terisi penuh untuk scan tiket masuk!',
        TRUE,
        NOW() - INTERVAL '12 hours',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-st1-02',
        'st1',
        'usr-partner-02',
        'Rahmat Hidayat (Host)',
        'Host',
        'Selamat datang teman-teman di grup trip Harau! Cuaca diprakirakan cerah berawan.',
        FALSE,
        NOW() - INTERVAL '3 hours',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-st1-03',
        'st1',
        'usr-tourist-02',
        'Siti Rahma',
        'Peserta',
        'Halo Pak Rahmat dan semuanya! Katering nasi kapau untuk siang besok sudah aman dikonfirmasi.',
        FALSE,
        NOW() - INTERVAL '2 hours',
        NOW() + INTERVAL '90 days'
    ),
    (
        'chat-st1-04',
        'st1',
        'usr-tourist-01',
        'Doni Pratama',
        'Peserta',
        'Kamera dan drone sudah selesai dites, memori 128GB siap mengabadikan tebing Harau!',
        FALSE,
        NOW() - INTERVAL '1 hour',
        NOW() + INTERVAL '90 days'
    )
ON CONFLICT (id) DO NOTHING;
