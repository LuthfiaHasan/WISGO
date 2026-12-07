-- ============================================================================
-- MIGRATION 000010: Master Categories (trip_packing) & 3 Tabel Barang Bawaan
-- Domain: BE-2 Komunitas (Daftar Host + Bukti Konfirmasi Peserta + Rekap Host)
-- ============================================================================

-- 1. Seed Kategori Awal Barang Bawaan di Tabel Master categories (Siap dikelola Admin)
INSERT INTO categories (id, slug, name, module_type, description, color_hex, sort_order) VALUES
    ('cat_pck_pakaian', 'pakaian-alas-kaki', 'Pakaian & Alas Kaki', 'trip_packing', 'Jaket, pakaian ganti, sepatu trekking, dan sandal gunung', '#1565C0', 1),
    ('cat_pck_kesehatan', 'kesehatan-p3k', 'Kesehatan & P3K', 'trip_packing', 'Obat pribadi, sunscreen, minyak kayu putih, dan P3K pribadi', '#C62828', 2),
    ('cat_pck_elektronik', 'elektronik-gadget', 'Elektronik & Gadget', 'trip_packing', 'Powerbank, kabel charger, senter/headlamp, dan kamera', '#6A1B9A', 3),
    ('cat_pck_dokumen', 'dokumen-ibadah', 'Dokumen & Ibadah', 'trip_packing', 'e-KTP, perlengkapan ibadah, tumbler, dan kantong sampah pribadi', '#2E7D32', 4),
    ('cat_pck_lainnya', 'lainnya', 'Lainnya', 'trip_packing', 'Perlengkapan tambahan lain yang direkomendasikan Host', '#546E7A', 5)
ON CONFLICT (id) DO NOTHING;

-- 2. Tabel Daftar Barang Bawaan Resmi dari Host (Wajib / Opsional)
CREATE TABLE IF NOT EXISTS open_trip_packing_items (
    id VARCHAR(100) PRIMARY KEY,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    sort_order INT NOT NULL DEFAULT 0,
    item_name VARCHAR(200) NOT NULL,
    category_id VARCHAR(64) REFERENCES categories(id) ON DELETE SET NULL,
    category VARCHAR(100) NOT NULL DEFAULT 'Lainnya',
    notes TEXT DEFAULT '',
    is_required BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP
);

CREATE INDEX IF NOT EXISTS idx_open_trip_packing_items_trip_order
    ON open_trip_packing_items (trip_id, sort_order);

-- 3. Tabel Bukti Centang Barang Bawaan Per Item Per Peserta
CREATE TABLE IF NOT EXISTS open_trip_packing_checks (
    item_id VARCHAR(100) NOT NULL REFERENCES open_trip_packing_items(id) ON DELETE CASCADE,
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    user_id VARCHAR(100) NOT NULL,
    is_packed BOOLEAN NOT NULL DEFAULT FALSE,
    checked_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (item_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_open_trip_packing_checks_trip_user
    ON open_trip_packing_checks (trip_id, user_id);

-- 4. Tabel Bukti Konfirmasi Pernyataan Kelengkapan Barang Bawaan Peserta
CREATE TABLE IF NOT EXISTS open_trip_packing_confirmations (
    trip_id VARCHAR(100) NOT NULL REFERENCES open_trips(id) ON DELETE CASCADE,
    user_id VARCHAR(100) NOT NULL,
    full_name VARCHAR(150) DEFAULT '',
    status VARCHAR(30) NOT NULL DEFAULT 'CONFIRMED',
    disclaimer_text TEXT NOT NULL DEFAULT '',
    confirmed_at TIMESTAMP,
    updated_at TIMESTAMP DEFAULT CURRENT_TIMESTAMP,
    PRIMARY KEY (trip_id, user_id)
);

CREATE INDEX IF NOT EXISTS idx_open_trip_packing_confirmations_trip
    ON open_trip_packing_confirmations (trip_id);
