-- ============================================================================
-- MIGRATION 000013: Tabel Berita & Pengumuman Resmi Input Admin WISGO (sos_news)
-- ============================================================================
-- Sengaja TANPA data dummy/seed agar daftar Info Admin WISGO benar-benar kosong
-- sampai Admin WISGO menginput pengumuman atau info jalur/wisata secara resmi.

CREATE TABLE IF NOT EXISTS sos_news (
    id VARCHAR(100) PRIMARY KEY,
    category VARCHAR(100) NOT NULL DEFAULT 'Info Jalur & Bencana',
    severity VARCHAR(40) NOT NULL DEFAULT 'INFO WISATA',
    title VARCHAR(255) NOT NULL,
    region VARCHAR(150) NOT NULL DEFAULT 'Sumatera Barat',
    summary TEXT NOT NULL DEFAULT '',
    advice TEXT NOT NULL DEFAULT '',
    source VARCHAR(150) NOT NULL DEFAULT 'Admin WISGO',
    portal_domain VARCHAR(150) NOT NULL DEFAULT 'admin.wisgo.id',
    source_url TEXT NOT NULL DEFAULT '',
    image_url TEXT NOT NULL DEFAULT '',
    author VARCHAR(150) NOT NULL DEFAULT 'Admin WISGO',
    tags JSONB NOT NULL DEFAULT '[]'::jsonb,
    is_published BOOLEAN NOT NULL DEFAULT TRUE,
    published_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    created_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW(),
    updated_at TIMESTAMP WITH TIME ZONE NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_sos_news_published_at
    ON sos_news (is_published, published_at DESC);

CREATE INDEX IF NOT EXISTS idx_sos_news_portal_domain
    ON sos_news (portal_domain);
