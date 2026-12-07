-- Migrasi 000019: Hardening Autentikasi, Password Hash (Bcrypt), Sesi Server-Side (Revocation),
-- Reset Password Aman (Single-Use SHA-256 Token), dan Audit Log Error Terenkripsi AES-256-GCM.

-- 1. Kolom keamanan akun & proteksi brute-force pada tabel users
ALTER TABLE IF EXISTS users
    ADD COLUMN IF NOT EXISTS password_hash TEXT NOT NULL DEFAULT '',
    ADD COLUMN IF NOT EXISTS failed_login_attempts INT NOT NULL DEFAULT 0,
    ADD COLUMN IF NOT EXISTS locked_until TIMESTAMPTZ,
    ADD COLUMN IF NOT EXISTS password_updated_at TIMESTAMPTZ;

CREATE UNIQUE INDEX IF NOT EXISTS idx_users_email_unique_nonempty
    ON users (LOWER(email))
    WHERE TRIM(COALESCE(email, '')) <> '';

-- 2. Tabel sesi aktif & revokasi token server-side (Logout & Logout All Devices)
CREATE TABLE IF NOT EXISTS user_sessions (
    id VARCHAR(64) PRIMARY KEY,
    user_id VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_jti VARCHAR(96) NOT NULL UNIQUE,
    refresh_token_hash CHAR(64) NOT NULL UNIQUE,
    user_agent TEXT NOT NULL DEFAULT '',
    ip_address VARCHAR(64) NOT NULL DEFAULT '',
    expires_at TIMESTAMPTZ NOT NULL,
    revoked_at TIMESTAMPTZ,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_user_sessions_user_id ON user_sessions(user_id);
CREATE INDEX IF NOT EXISTS idx_user_sessions_jti ON user_sessions(token_jti);
CREATE INDEX IF NOT EXISTS idx_user_sessions_refresh_hash ON user_sessions(refresh_token_hash);

-- 3. Tabel token reset password satu kali pakai (hanya menyimpan SHA-256 hash, TTL 15 menit)
CREATE TABLE IF NOT EXISTS password_reset_tokens (
    id VARCHAR(64) PRIMARY KEY,
    user_id VARCHAR(64) NOT NULL REFERENCES users(id) ON DELETE CASCADE,
    token_hash CHAR(64) NOT NULL UNIQUE,
    expires_at TIMESTAMPTZ NOT NULL,
    used_at TIMESTAMPTZ,
    requested_ip VARCHAR(64) NOT NULL DEFAULT '',
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_password_reset_tokens_user ON password_reset_tokens(user_id);
CREATE INDEX IF NOT EXISTS idx_password_reset_tokens_hash ON password_reset_tokens(token_hash);

-- 4. Tabel audit log error terenkripsi (AES-256-GCM) agar error internal tidak bocor dalam teks polos
CREATE TABLE IF NOT EXISTS encrypted_error_logs (
    id VARCHAR(64) PRIMARY KEY,
    error_ref VARCHAR(64) NOT NULL UNIQUE,
    endpoint VARCHAR(255) NOT NULL DEFAULT '',
    http_method VARCHAR(16) NOT NULL DEFAULT '',
    encrypted_payload TEXT NOT NULL,
    created_at TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_encrypted_error_logs_created_at ON encrypted_error_logs(created_at DESC);
