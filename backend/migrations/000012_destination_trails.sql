-- ==============================================================================
-- MIGRATION 000012: JALUR TREKKING & JALAN KAKI WISATA TERPENCIL (destination_trails)
-- ==============================================================================
-- Menyimpan jalur setapak kurasi dari Posko / Parkiran Terakhir (Trailhead) menuju
-- titik destinasi wisata alam terpencil beserta daftar Pos/Checkpoint, elevasi,
-- estimasi waktu jalan kaki, & catatan keselamatan untuk navigasi 100% offline.

CREATE TABLE IF NOT EXISTS destination_trails (
    id                      VARCHAR(120) PRIMARY KEY,
    destination_id          VARCHAR(120) NOT NULL UNIQUE,
    trail_name              VARCHAR(255) NOT NULL,
    trailhead_name          VARCHAR(255) NOT NULL,
    trailhead_lat           DOUBLE PRECISION NOT NULL,
    trailhead_lng           DOUBLE PRECISION NOT NULL,
    distance_km             DOUBLE PRECISION NOT NULL DEFAULT 0,
    estimated_walk_minutes  INTEGER NOT NULL DEFAULT 30,
    elevation_gain_m        INTEGER NOT NULL DEFAULT 0,
    difficulty              VARCHAR(60) NOT NULL DEFAULT 'Sedang',
    guide_required          BOOLEAN NOT NULL DEFAULT FALSE,
    water_sources_note      TEXT NOT NULL DEFAULT '',
    safety_notes            TEXT NOT NULL DEFAULT '',
    waypoints_json          JSONB NOT NULL DEFAULT '[]'::jsonb,
    checkpoints_json        JSONB NOT NULL DEFAULT '[]'::jsonb,
    updated_at              TIMESTAMPTZ NOT NULL DEFAULT NOW()
);

CREATE INDEX IF NOT EXISTS idx_destination_trails_dest_id
    ON destination_trails(destination_id);

-- Seed 5 Jalur Trekking Unggulan Wisata Alam Sumatera Barat
INSERT INTO destination_trails (
    id, destination_id, trail_name, trailhead_name, trailhead_lat, trailhead_lng,
    distance_km, estimated_walk_minutes, elevation_gain_m, difficulty, guide_required,
    water_sources_note, safety_notes, waypoints_json, checkpoints_json
) VALUES
(
    'trail-nyarai',
    'dest_nyarai',
    'Jalur Trekking Hutan Gamaran — Air Terjun Nyarai',
    'Posko Pokdarwis Salibutan (Parkiran Terakhir)',
    -0.6845,
    100.3075,
    5.2,
    110,
    240,
    'Sedang - Curam',
    TRUE,
    'Aliran Sungai Gamaran di Pos 1 dan Pos 2 (bawa minimal 1,5L air minum).',
    'Wajib didampingi pemandu lokal Pokdarwis. Jalur menyeberangi anak sungai; hindari saat hujan deras di hulu (potensi air bah).',
    '[[-0.6845,100.3075],[-0.6805,100.3112],[-0.6762,100.3148],[-0.6718,100.3185],[-0.6672,100.3212],[-0.6630,100.3238],[-0.6590,100.3260]]'::jsonb,
    '[
      {"name":"Posko Pokdarwis Salibutan","type":"trailhead","lat":-0.6845,"lng":100.3075,"km_from_start":0.0,"note":"Registrasi wisatawan, parkir kendaraan, & titik kumpul pemandu resmi."},
      {"name":"Pos 1 — Jembatan Rimba Gamaran","type":"checkpoint","lat":-0.6762,"lng":100.3148,"km_from_start":1.7,"note":"Area teduh hutan tropis, jalur mulai tanah merah & akar pohon."},
      {"name":"Pos 2 — Penyeberangan Sungai","type":"water","lat":-0.6672,"lng":100.3212,"km_from_start":3.5,"note":"Cek arus sungai sebelum menyeberang. Sinyal seluler sudah blank spot."},
      {"name":"Air Terjun Nyarai","type":"destination","lat":-0.6590,"lng":100.3260,"km_from_start":5.2,"note":"Kolam zamrud alami di tengah Hutan Gamaran."}
    ]'::jsonb
),
(
    'trail-harau',
    'dest-001',
    'Jalur Setapak Lembah Harau — Sarasah Bunta & Aie Luluih',
    'Parkiran Utama Lembah Harau (Aka Barayun)',
    -0.1095,
    100.6685,
    2.4,
    45,
    115,
    'Mudah - Sedang',
    FALSE,
    'Warung warga tersedia di sekitar Aka Barayun & Sarasah Bunta.',
    'Batu setapak menuju Sarasah Aie Luluih bisa licin oleh embun pagi; gunakan sandal/sepatu outdoor anti-selip.',
    '[[-0.1095,100.6685],[-0.1072,100.6696],[-0.1048,100.6708],[-0.1025,100.6710],[-0.0998,100.6724],[-0.0972,100.6740]]'::jsonb,
    '[
      {"name":"Parkiran Utama Lembah Harau","type":"trailhead","lat":-0.1095,"lng":100.6685,"km_from_start":0.0,"note":"Akses mobil & bus pariwisata berhenti di kawasan Aka Barayun."},
      {"name":"Jembatan Lembah & Sawah Granit","type":"checkpoint","lat":-0.1048,"lng":100.6708,"km_from_start":0.8,"note":"Spot foto tebing granit Lembah Harau menjulang 100m."},
      {"name":"Air Terjun Sarasah Bunta","type":"water","lat":-0.1025,"lng":100.6710,"km_from_start":1.3,"note":"Kolam air terjun jernih ramah keluarga di Lembah Harau."},
      {"name":"Air Terjun Sarasah Aie Luluih","type":"destination","lat":-0.0972,"lng":100.6740,"km_from_start":2.4,"note":"Air terjun alami bertingkat di dalam kawasan Lembah Harau, Kab. Lima Puluh Kota."}
    ]'::jsonb
),
(
    'trail-ngarai',
    'dest-002',
    'Jalur Jalan Kaki Janjang Koto Gadang — Ngarai Sianok',
    'Gerbang Janjang Koto Gadang (Sisi Bukittinggi)',
    -0.3088,
    100.3652,
    1.8,
    40,
    130,
    'Sedang',
    FALSE,
    'Tersedia beberapa pos istirahat & kedai minuman di kedua gerbang.',
    'Anak tangga cukup curam dan bisa licin saat hujan/kabut sore; jaga jarak saat melewati jembatan gantung.',
    '[[-0.3088,100.3652],[-0.3074,100.3665],[-0.3061,100.3679],[-0.3052,100.3692],[-0.3038,100.3706]]'::jsonb,
    '[
      {"name":"Gerbang Janjang Koto Gadang","type":"trailhead","lat":-0.3088,"lng":100.3652,"km_from_start":0.0,"note":"Awal jalur anak tangga tembok Koto Gadang."},
      {"name":"Jembatan Gantung Ngarai Sianok","type":"checkpoint","lat":-0.3061,"lng":100.3679,"km_from_start":0.9,"note":"Menyeberangi sungai di dasar ngarai dengan panorama tebing."},
      {"name":"Puncak Panorama Ngarai Sianok","type":"destination","lat":-0.3052,"lng":100.3692,"km_from_start":1.8,"note":"Titik pandang utama Ngarai Sianok & Gunung Singgalang."}
    ]'::jsonb
),
(
    'trail-silokek',
    'dest_silokek',
    'Jalur Geopark Nasional Silokek — Pasir Putih & Gua Basurek',
    'Posko Geopark Silokek',
    -0.6425,
    100.9765,
    3.1,
    65,
    145,
    'Sedang',
    FALSE,
    'Bawa air minum dari Posko Silokek; jalur menyusuri tepi Sungai Batang Kuantan.',
    'Jalur karst berbatu dan sinyal sangat lemah di dalam ngarai; bawa senter bila masuk area mulut gua.',
    '[[-0.6425,100.9765],[-0.6392,100.9794],[-0.6360,100.9818],[-0.6336,100.9837],[-0.6315,100.9852]]'::jsonb,
    '[
      {"name":"Posko Geopark Silokek","type":"trailhead","lat":-0.6425,"lng":100.9765,"km_from_start":0.0,"note":"Pusat informasi geopark & parkir kendaraan."},
      {"name":"Jembatan Gantung Batang Kuantan","type":"checkpoint","lat":-0.6360,"lng":100.9818,"km_from_start":1.6,"note":"Jalur menyusuri tebing karst purba."},
      {"name":"Pasir Putih & Gua Basurek Silokek","type":"destination","lat":-0.6315,"lng":100.9852,"km_from_start":3.1,"note":"Area pasir putih tepi sungai & tebing geopark."}
    ]'::jsonb
),
(
    'trail-mandeh',
    'dest-005',
    'Jalur Trekking Bukit Puncak Mandeh',
    'Pos Parkir Carocok Tarusan',
    -1.2088,
    100.4128,
    1.6,
    35,
    120,
    'Mudah - Sedang',
    FALSE,
    'Warung tersedia di area dermaga dan puncak.',
    'Jalur menanjak terbuka terpapar matahari pesisir; gunakan topi & sunblock.',
    '[[-1.2088,100.4128],[-1.2064,100.4146],[-1.2040,100.4164],[-1.2015,100.4180]]'::jsonb,
    '[
      {"name":"Pos Parkir Carocok Tarusan","type":"trailhead","lat":-1.2088,"lng":100.4128,"km_from_start":0.0,"note":"Titik parkir sebelum jalur tanjakan bukit."},
      {"name":"Pos Pandang Teluk Mandeh","type":"checkpoint","lat":-1.2040,"lng":100.4164,"km_from_start":0.9,"note":"Panorama pulau-pulau gugusan Mandeh."},
      {"name":"Puncak Mandeh","type":"destination","lat":-1.2015,"lng":100.4180,"km_from_start":1.6,"note":"Titik pandang 360° Teluk Mandeh."}
    ]'::jsonb
)
ON CONFLICT (destination_id) DO UPDATE SET
    trail_name = EXCLUDED.trail_name,
    safety_notes = EXCLUDED.safety_notes,
    checkpoints_json = EXCLUDED.checkpoints_json,
    updated_at = NOW();
