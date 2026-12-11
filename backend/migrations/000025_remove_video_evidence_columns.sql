-- 000021_remove_video_evidence_columns.sql
-- Menghapus fitur upload & penyimpanan bukti video pada laporan penutupan destinasi
-- maupun laporan pungli/kejahatan wisata (seluruh laporan kini khusus foto <= 5 MB).

ALTER TABLE IF EXISTS destination_closure_reports
    DROP COLUMN IF EXISTS video_evidence_url;

ALTER TABLE IF EXISTS pungli_reports
    DROP COLUMN IF EXISTS video_evidence;
