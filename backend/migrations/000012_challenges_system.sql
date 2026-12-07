-- ============================================================================
-- MIGRASI BE-2: SISTEM CHALLENGES 4-TAB, LEVEL PETUALANG, XP & TEMPLATE SHARE
-- File: backend/migrations/000012_challenges_system.sql
-- Catatan:
--   1. Idempoten penuh (aman dijalankan ulang pada schema fresh maupun legacy).
--   2. Menjamin seed admin sistem tersedia agar FK challenges.created_by_admin_id
--      tidak pernah gagal saat inisialisasi tantangan awal.
--   3. Memulihkan tabel junction challenge_destinations dan menyelaraskan
--      status user_challenge_rewards ke kontrak Bahasa Indonesia 4-tab.
-- ============================================================================

BEGIN;

-- 1. Seed akun admin sistem agar FK challenges.created_by_admin_id selalu valid
INSERT INTO users (id, phone_number, full_name, role)
VALUES
    ('usr-admin-01', '628110000001', 'Admin Dispar Sumbar', 'admin_dispar'),
    ('user-admin-dispar-01', '628110000002', 'Operator Dispar Sumbar', 'admin_dispar'),
    ('usr-admin-komando-01', '628110000003', 'Komando Pusat WISGO', 'admin_dispar')
ON CONFLICT DO NOTHING;

-- 2. Tabel challenges + evolusi kolom 4-tab
CREATE TABLE IF NOT EXISTS challenges (
    id VARCHAR(64) PRIMARY KEY,
    created_by_admin_id VARCHAR(64) NOT NULL REFERENCES users(id),
    title VARCHAR(255) NOT NULL,
    description TEXT NOT NULL,
    target_destination_count INT NOT NULL,
    reward_title VARCHAR(255) NOT NULL,
    reward_type VARCHAR(100) NOT NULL,
    reward_points INT NOT NULL DEFAULT 0,
    is_active BOOLEAN NOT NULL DEFAULT TRUE,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW(),
    checkin_tagline VARCHAR(255) NOT NULL DEFAULT '',
    category VARCHAR(100) NOT NULL DEFAULT 'Alam & Geopark',
    duration_days INT NOT NULL DEFAULT 60,
    expires_at TIMESTAMPTZ
);

ALTER TABLE challenges
    ADD COLUMN IF NOT EXISTS checkin_tagline VARCHAR(255) NOT NULL DEFAULT '';

ALTER TABLE challenges
    ADD COLUMN IF NOT EXISTS category VARCHAR(100) NOT NULL DEFAULT 'Alam & Geopark';

ALTER TABLE challenges
    ADD COLUMN IF NOT EXISTS duration_days INT NOT NULL DEFAULT 60;

ALTER TABLE challenges
    ADD COLUMN IF NOT EXISTS expires_at TIMESTAMPTZ;

-- 3. Pulihkan tabel junction challenge_destinations
CREATE TABLE IF NOT EXISTS challenge_destinations (
    challenge_id VARCHAR(64) NOT NULL REFERENCES challenges(id) ON DELETE CASCADE,
    destination_id VARCHAR(64) NOT NULL REFERENCES destinations(id) ON DELETE CASCADE,
    sort_order INT NOT NULL DEFAULT 0,
    PRIMARY KEY (challenge_id, destination_id)
);

ALTER TABLE challenge_destinations
    ADD COLUMN IF NOT EXISTS sort_order INT NOT NULL DEFAULT 0;

CREATE INDEX IF NOT EXISTS idx_challenge_destinations_order
    ON challenge_destinations (challenge_id, sort_order);

-- 4. Evolusi user_challenge_rewards (selaras status DALAM_PROGRES / SIAP_KLAIM / HADIAH_TERKIRIM)
CREATE TABLE IF NOT EXISTS user_challenge_rewards (
    id VARCHAR(64) PRIMARY KEY,
    challenge_id VARCHAR(64) NOT NULL REFERENCES challenges(id) ON DELETE CASCADE,
    user_id VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    progress_count INT NOT NULL DEFAULT 0,
    status VARCHAR(50) NOT NULL DEFAULT 'DALAM_PROGRES',
    jenis_reward VARCHAR(100) NOT NULL DEFAULT '',
    reward VARCHAR(255) NOT NULL DEFAULT '',
    certificate_code VARCHAR(100) UNIQUE,
    certificate_url TEXT,
    reward_notes TEXT NOT NULL DEFAULT '',
    claimed_at TIMESTAMPTZ,
    approved_at TIMESTAMPTZ,
    completed_at TIMESTAMPTZ
);

ALTER TABLE user_challenge_rewards
    ADD COLUMN IF NOT EXISTS reward_notes TEXT NOT NULL DEFAULT '';

ALTER TABLE user_challenge_rewards
    ADD COLUMN IF NOT EXISTS claimed_at TIMESTAMPTZ;

ALTER TABLE user_challenge_rewards
    ADD COLUMN IF NOT EXISTS approved_at TIMESTAMPTZ;

ALTER TABLE user_challenge_rewards
    ADD COLUMN IF NOT EXISTS completed_at TIMESTAMPTZ;

ALTER TABLE user_challenge_rewards
    ALTER COLUMN status SET DEFAULT 'DALAM_PROGRES';

ALTER TABLE user_challenge_rewards
    DROP CONSTRAINT IF EXISTS user_challenge_rewards_status_check;

UPDATE user_challenge_rewards SET status = 'DALAM_PROGRES' WHERE status = 'IN_PROGRESS';
UPDATE user_challenge_rewards SET status = 'SIAP_KLAIM' WHERE status = 'COMPLETED';
UPDATE user_challenge_rewards SET status = 'HADIAH_TERKIRIM' WHERE status = 'CLAIMED';

ALTER TABLE user_challenge_rewards
    ADD CONSTRAINT user_challenge_rewards_status_check
    CHECK (status IN ('DALAM_PROGRES', 'SIAP_KLAIM', 'HADIAH_TERKIRIM'));

DO $$
BEGIN
    IF NOT EXISTS (
        SELECT 1
        FROM pg_constraint
        WHERE conname = 'uq_user_challenge'
          AND conrelid = 'user_challenge_rewards'::regclass
    ) THEN
        ALTER TABLE user_challenge_rewards
            ADD CONSTRAINT uq_user_challenge UNIQUE (challenge_id, user_id);
    END IF;
END $$;

CREATE INDEX IF NOT EXISTS idx_rewards_challenge
    ON user_challenge_rewards (challenge_id);

CREATE INDEX IF NOT EXISTS idx_rewards_status
    ON user_challenge_rewards (status);

-- 5. Tabel adventurer_levels + seed 5 level resmi
CREATE TABLE IF NOT EXISTS adventurer_levels (
    level INT PRIMARY KEY CHECK (level BETWEEN 1 AND 5),
    name VARCHAR(60) NOT NULL,
    title VARCHAR(120) NOT NULL,
    min_trips INT NOT NULL DEFAULT 0,
    min_checkpoints INT NOT NULL DEFAULT 0,
    min_xp INT NOT NULL DEFAULT 0,
    max_xp INT NOT NULL DEFAULT 300,
    badge_icon VARCHAR(80) NOT NULL DEFAULT 'hiking',
    badge_color VARCHAR(20) NOT NULL DEFAULT '#767676',
    perk_description TEXT NOT NULL DEFAULT '',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

INSERT INTO adventurer_levels (
    level, name, title, min_trips, min_checkpoints, min_xp, max_xp,
    badge_icon, badge_color, perk_description
)
VALUES
    (1, 'Beginner', 'Level 1 – Beginner', 1, 1, 0, 300, 'Compass', '#64748B', 'Akses Peta Wisata & Check-in GPS Pertama'),
    (2, 'Explorer', 'Level 2 – Explorer', 3, 5, 300, 700, 'MapPin', '#2563EB', 'Stempel Paspor Digital & Diskon Tiket Nagari 5%'),
    (3, 'Adventurer', 'Level 3 – Adventurer', 6, 12, 700, 1200, 'Mountain', '#16A34A', 'Kamus Budaya Audio & Lencana Khusus Geotourist'),
    (4, 'Trailblazer', 'Level 4 – Trailblazer', 12, 25, 1200, 2000, 'Flame', '#D97706', 'Tier Platinum Gaode Ranking & Rekomendasi Khusus Dispar'),
    (5, 'Wanderer', 'Level 5 – Wanderer', 20, 40, 2000, 3000, 'Award', '#8B5CF6', 'Apresiasi Pemprov Sumbar, Paspor Emas & Peringkat Elit')
ON CONFLICT (level) DO NOTHING;

-- 6. Tabel user_xp_adjustments (riwayat verifikasi/penyesuaian XP oleh admin)
CREATE TABLE IF NOT EXISTS user_xp_adjustments (
    id VARCHAR(64) PRIMARY KEY,
    user_id VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    destination_id VARCHAR(64) DEFAULT '',
    destination_name VARCHAR(200) NOT NULL,
    xp_delta INT NOT NULL,
    source VARCHAR(40) NOT NULL DEFAULT 'ADMIN_VERIFY',
    badge_title VARCHAR(160) DEFAULT '',
    notes TEXT DEFAULT '',
    verified_by VARCHAR(64) NOT NULL DEFAULT 'admin',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_xp_adjustments_user
    ON user_xp_adjustments (user_id, created_at DESC);

-- 7. Tabel posting_share_templates + seed 2 template resmi Jejak WISGO
CREATE TABLE IF NOT EXISTS posting_share_templates (
    id VARCHAR(64) PRIMARY KEY,
    template_name VARCHAR(160) NOT NULL DEFAULT '',
    watermark_text VARCHAR(200) NOT NULL DEFAULT '',
    qr_download_url TEXT NOT NULL DEFAULT '',
    background_banner_url TEXT NOT NULL DEFAULT '',
    badge_placeholder_text VARCHAR(160) NOT NULL DEFAULT '',
    preview_mode VARCHAR(40) NOT NULL DEFAULT 'transparent_sticker',
    updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

-- Pastikan kolom BE-2 tersedia bila tabel posting_share_templates sudah dibuat lebih dulu oleh 000009
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS template_name VARCHAR(160) NOT NULL DEFAULT '';
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS watermark_text VARCHAR(200) NOT NULL DEFAULT '';
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS qr_download_url TEXT NOT NULL DEFAULT '';
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS background_banner_url TEXT NOT NULL DEFAULT '';
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS badge_placeholder_text VARCHAR(160) NOT NULL DEFAULT '';
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS preview_mode VARCHAR(40) NOT NULL DEFAULT 'transparent_sticker';
ALTER TABLE posting_share_templates
    ADD COLUMN IF NOT EXISTS updated_at TIMESTAMPTZ NOT NULL DEFAULT NOW();

INSERT INTO posting_share_templates (
    id, template_name, watermark_text, qr_download_url,
    background_banner_url, badge_placeholder_text, preview_mode
)
VALUES
    (
        'tpl-transparent',
        'Jejak WISGO — Stiker Transparan PNG (IG Story / TikTok)',
        'Dijelajahi bersama WISGO',
        'https://wisgo.sumbarprov.go.id/download',
        'https://images.unsplash.com/photo-1596401057633-54a8fe8ef647?auto=format&fit=crop&w=1000&q=80',
        'Stiker Tipografi 3-Blok Transparan + QR Unduh WISGO',
        'transparent_sticker'
    ),
    (
        'tpl-fullcard',
        'Jejak WISGO — Kartu Penuh (Full Card Feed Komunitas)',
        'Dijelajahi bersama WISGO',
        'https://wisgo.sumbarprov.go.id/download',
        'https://images.unsplash.com/photo-1548013146-72479768bada?auto=format&fit=crop&w=1000&q=80',
        'Kartu Foto Destinasi + Lencana Paspor Digital Sumbar',
        'full_card'
    )
ON CONFLICT (id) DO NOTHING;

-- 8. Seed 3 starter challenges & challenge_destinations (strictly valid iconic spots)
INSERT INTO challenges (
    id, created_by_admin_id, title, checkin_tagline, category, description,
    target_destination_count, reward_title, reward_type, reward_points,
    duration_days, is_active
)
VALUES
    (
        'chl-10-destinasi',
        'usr-admin-01',
        'Tantangan 10 Destinasi Nagari',
        'Kumpulkan 10 Stempel Paspor Digital Sumbar',
        'Alam & Geopark',
        'Lakukan check-in GPS (<500m) atau scan Plang Smart QR pada 10 destinasi resmi pilihan Dispar Sumbar untuk membuka E-Sertifikat Gubernur.',
        10,
        '500 XP + E-Sertifikat Gubernur & Lencana Wanderer',
        'Sertifikat & XP',
        500,
        90,
        TRUE
    ),
    (
        'chl-rute-geotourist',
        'usr-admin-01',
        'Rute Geotourist Lembah & Danau',
        'Taklukkan 5 Ikon Geopark & Danau Vulkanik',
        'Alam & Geopark',
        'Selesaikan kunjungan terverifikasi di Lembah Harau, Kelok Sembilan, Danau Maninjau, Danau Singkarak, dan Lembah Anai.',
        5,
        '350 XP + Lencana Khusus Geotourist Sumbar',
        'Badge Khusus',
        350,
        60,
        TRUE
    ),
    (
        'chl-luhak-nan-tuo',
        'usr-admin-01',
        'Jejak Adat Luhak Nan Tuo',
        'Jelajahi 3 Warisan Sejarah & Nagari Adat',
        'Budaya & Nagari',
        'Kunjungi Jam Gadang Bukittinggi, Istano Basa Pagaruyung, dan Nagari Tuo Pariangan.',
        3,
        '300 XP + Voucher Tenun Nagari & Lencana Pariangan',
        'Voucher',
        300,
        45,
        TRUE
    )
ON CONFLICT (id) DO NOTHING;

INSERT INTO challenge_destinations (challenge_id, destination_id, sort_order)
SELECT c.id, d.id, v.sort_order
FROM (
    VALUES
        ('chl-10-destinasi', 'dest-001', 1),
        ('chl-10-destinasi', 'dest-002', 2),
        ('chl-10-destinasi', 'dest-003', 3),
        ('chl-10-destinasi', 'dest-005', 4),
        ('chl-10-destinasi', 'dest-006', 5),
        ('chl-10-destinasi', 'dest-007', 6),
        ('chl-10-destinasi', 'dest-009', 7),
        ('chl-10-destinasi', 'dest-013', 8),
        ('chl-10-destinasi', 'dest-018', 9),
        ('chl-10-destinasi', 'dest-019', 10),
        ('chl-rute-geotourist', 'dest-001', 1),
        ('chl-rute-geotourist', 'dest-006', 2),
        ('chl-rute-geotourist', 'dest-007', 3),
        ('chl-rute-geotourist', 'dest-018', 4),
        ('chl-rute-geotourist', 'dest-019', 5),
        ('chl-luhak-nan-tuo', 'dest-002', 1),
        ('chl-luhak-nan-tuo', 'dest-003', 2),
        ('chl-luhak-nan-tuo', 'dest-013', 3)
) AS v(challenge_id, destination_id, sort_order)
INNER JOIN challenges c ON c.id = v.challenge_id
INNER JOIN destinations d ON d.id = v.destination_id
ON CONFLICT (challenge_id, destination_id) DO NOTHING;

COMMIT;
