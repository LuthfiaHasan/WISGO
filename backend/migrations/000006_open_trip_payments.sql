-- ============================================================================
-- MIGRATION 000006: Tabel Pembayaran & Ledger Escrow Open Trip
-- Domain: BE-2 Komunitas (open_trip_payments)
-- ============================================================================

CREATE TABLE IF NOT EXISTS open_trip_payments (
    id VARCHAR(100) PRIMARY KEY,
    booking_code VARCHAR(50) UNIQUE NOT NULL,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    user_id VARCHAR(100) NOT NULL,
    full_name VARCHAR(150) DEFAULT '',
    phone_number VARCHAR(30) DEFAULT '',
    seats INT NOT NULL DEFAULT 1,
    amount DOUBLE PRECISION NOT NULL,
    payment_method VARCHAR(30) NOT NULL DEFAULT 'QRIS',
    status VARCHAR(30) NOT NULL DEFAULT 'PENDING_PAYMENT',
    qr_ticket_code VARCHAR(120) DEFAULT '',
    paid_at TIMESTAMP,
    redeemed_at TIMESTAMP,
    refunded_at TIMESTAMP,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_open_trip_payments_trip_id ON open_trip_payments(trip_id);
CREATE INDEX IF NOT EXISTS idx_open_trip_payments_user_id ON open_trip_payments(user_id);
